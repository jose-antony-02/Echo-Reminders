<#
  Echo Reminders - a tray program with a settings window and reminder pop-ups.

  Start (install.ps1 sets this up to run at login):   EchoReminders.ps1
  Open the settings window:                          EchoReminders.ps1 -Settings
  Preview one reminder's pop-up (changes nothing):   EchoReminders.ps1 -Preview <id>

  Each person's reminders, done/snooze state and log are kept on their own laptop in
  %LOCALAPPDATA%\EchoReminders (reminders.json, state.json, log.txt).
#>
param([string]$Preview, [switch]$Settings, [switch]$MakeIcon)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$dataDir   = Join-Path $env:LOCALAPPDATA 'EchoReminders'
$listPath  = Join-Path $dataDir 'reminders.json'
$statePath = Join-Path $dataDir 'state.json'
$logPath   = Join-Path $dataDir 'log.txt'
New-Item -ItemType Directory -Force $dataDir | Out-Null

$script:list         = @()
$script:listStamp    = $null
$script:tz           = $null
$script:state        = @{}
$script:popups       = @{}
$script:cliPreview   = [bool]$Preview
$script:tray         = $null
$script:settingsForm = $null
$script:loadingUi    = $false
$script:dayNames     = @('Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat')
$script:repeatValues = @(0, 5, 10, 15, 30, 60)
$script:schedules    = @('weekly', 'once', 'monthly', 'yearly')
$script:monthSteps   = @(1, 2, 3, 6)
$script:uiFont       = New-Object System.Drawing.Font('Segoe UI', 9.5)

# =====================================================================
# Helpers
# =====================================================================
function Write-Log([string]$m) {
    try { Add-Content -Path $logPath -Encoding UTF8 -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $m" } catch {}
}

# Times in the list are read in the list's time zone, whatever the laptop clock is set to.
function Get-Now {
    if ($script:tz) {
        try { return [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([datetime]::Now, $script:tz) }
        catch { Write-Log "Unknown time zone '$($script:tz)', using laptop time"; $script:tz = $null }
    }
    Get-Date
}
function Get-Today { (Get-Now).ToString('yyyy-MM-dd') }
function Get-DayName([datetime]$d) { $d.DayOfWeek.ToString().Substring(0, 3) }
function Get-At([string]$hhmm) {
    $p = $hhmm.Split(':')
    (Get-Now).Date.AddHours([int]$p[0]).AddMinutes([int]$p[1])
}
function New-Point($x, $y) { New-Object System.Drawing.Point([int]$x, [int]$y) }
function New-Size($w, $h)  { New-Object System.Drawing.Size([int]$w, [int]$h) }
# ---------- the app icon: a white bell on an orange circle, drawn in code ----------
function New-BellBitmap([int]$size) {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
    $g.Clear([System.Drawing.Color]::Transparent)
    $s = [single]$size
    $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 240, 128, 32))
    $g.FillEllipse($bg, [single]0, [single]0, $s, $s)
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc([single](0.29 * $s), [single](0.22 * $s), [single](0.42 * $s), [single](0.40 * $s), [single]180, [single]180)
    $p.AddLine([single](0.71 * $s), [single](0.42 * $s), [single](0.75 * $s), [single](0.63 * $s))
    $p.AddLine([single](0.75 * $s), [single](0.63 * $s), [single](0.82 * $s), [single](0.71 * $s))
    $p.AddLine([single](0.82 * $s), [single](0.71 * $s), [single](0.18 * $s), [single](0.71 * $s))
    $p.AddLine([single](0.18 * $s), [single](0.71 * $s), [single](0.25 * $s), [single](0.63 * $s))
    $p.AddLine([single](0.25 * $s), [single](0.63 * $s), [single](0.29 * $s), [single](0.42 * $s))
    $p.CloseFigure()
    $g.FillPath([System.Drawing.Brushes]::White, $p)
    $g.FillEllipse([System.Drawing.Brushes]::White, [single](0.42 * $s), [single](0.70 * $s), [single](0.16 * $s), [single](0.13 * $s))
    $g.FillEllipse([System.Drawing.Brushes]::White, [single](0.45 * $s), [single](0.15 * $s), [single](0.10 * $s), [single](0.10 * $s))
    $p.Dispose(); $bg.Dispose(); $g.Dispose()
    $bmp
}
$script:icons = @{}
function Get-AppIcon([int]$size = 32) {
    if (-not $script:icons.ContainsKey($size)) {
        $b = New-BellBitmap $size
        $script:icons[$size] = [System.Drawing.Icon]::FromHandle($b.GetHicon())
    }
    $script:icons[$size]
}
# Writes a Windows .ico file (several sizes) for the Start menu and startup shortcuts
function Save-BellIcon([string]$path) {
    $sizes = @(16, 24, 32, 48, 256)
    $pngs = foreach ($z in $sizes) {
        $b = New-BellBitmap $z
        $ms = New-Object System.IO.MemoryStream
        $b.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
        , $ms.ToArray()
    }
    $out = New-Object System.IO.MemoryStream
    $w = New-Object System.IO.BinaryWriter($out)
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
    $offset = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $z = $sizes[$i]; $data = $pngs[$i]
        $w.Write([byte]($z % 256)); $w.Write([byte]($z % 256)); $w.Write([byte]0); $w.Write([byte]0)
        $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$data.Length); $w.Write([uint32]$offset)
        $offset += $data.Length
    }
    foreach ($data in $pngs) { $w.Write($data) }
    $w.Flush()
    [System.IO.File]::WriteAllBytes($path, $out.ToArray())
    $w.Dispose()
}

function Show-Balloon([string]$title, [string]$text) {
    if ($script:tray) { $script:tray.ShowBalloonTip(5000, $title, $text, [System.Windows.Forms.ToolTipIcon]::Info) }
}

# =====================================================================
# State (done / snoozed / last shown)
# =====================================================================
function Read-State {
    $script:state = @{}
    if (-not (Test-Path $statePath)) { return }
    try {
        $o = Get-Content $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($p in $o.PSObject.Properties) {
            $h = @{}
            foreach ($q in $p.Value.PSObject.Properties) { $h[$q.Name] = $q.Value }
            $script:state[$p.Name] = $h
        }
    } catch { Write-Log "State file unreadable, starting fresh: $($_.Exception.Message)" }
}
function Save-State {
    if ($script:cliPreview) { return }
    try { $script:state | ConvertTo-Json -Depth 4 | Set-Content -Path $statePath -Encoding UTF8 }
    catch { Write-Log "Could not save state: $($_.Exception.Message)" }
}
function Get-S([string]$id) {
    if (-not $script:state.ContainsKey($id)) { $script:state[$id] = @{} }
    $script:state[$id]
}

# =====================================================================
# Reminder list
# =====================================================================
function New-Reminder {
    param($id, $name, $message, $schedule, $date, $everyMonths, $days, $time, $until, $repeat, $open, $remindIfMissed, $enabled)
    if (-not $id) { $id = 'r' + [guid]::NewGuid().ToString('N').Substring(0, 8) }
    $schedule = if ($script:schedules -contains [string]$schedule) { [string]$schedule } else { 'weekly' }
    [pscustomobject][ordered]@{
        id             = [string]$id
        name           = [string]$name
        message        = [string]$message
        schedule       = $schedule
        date           = $(if ($schedule -ne 'weekly' -and $date) { [string]$date } else { $null })
        everyMonths    = $(if ($schedule -eq 'monthly' -and [int]$everyMonths -gt 0) { [int]$everyMonths } else { 1 })
        days           = $(if ($schedule -eq 'weekly') { @($days | Where-Object { $_ }) } else { @() })
        time           = [string]$time
        until          = $(if ($until) { [string]$until } else { $null })
        repeatMinutes  = [int]$repeat
        open           = [string]$open
        remindIfMissed = [bool]$remindIfMissed
        enabled        = [bool]$enabled
    }
}
function ConvertTo-Reminder($o) {
    New-Reminder -id $o.id -name $o.name -message $o.message -schedule $o.schedule -date $o.date `
        -everyMonths $o.everyMonths -days $o.days -time $o.time -until $o.until `
        -repeat $o.repeatMinutes -open $o.open -remindIfMissed $o.remindIfMissed -enabled ($o.enabled -ne $false)
}

function Save-List {
    $doc = [ordered]@{ timeZone = $script:tz; reminders = @($script:list) }
    try {
        Set-Content -Path $listPath -Value (ConvertTo-Json -InputObject $doc -Depth 5) -Encoding UTF8
        $script:listStamp = (Get-Item $listPath).LastWriteTimeUtc
    } catch {
        Write-Log "Could not save reminders: $($_.Exception.Message)"
        Show-Message "Could not save your reminders:`r`n$($_.Exception.Message)" | Out-Null
    }
}

function Update-List {
    if (-not (Test-Path $listPath)) {
        $script:tz = [System.TimeZoneInfo]::Local.Id
        $script:list = @()
        Save-List
        Write-Log 'Created an empty reminder list'
        return
    }
    $stamp = (Get-Item $listPath).LastWriteTimeUtc
    if ($stamp -eq $script:listStamp) { return }
    $script:listStamp = $stamp
    try {
        $doc = Get-Content $listPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:list = @($doc.reminders | Where-Object { $_ } | ForEach-Object { ConvertTo-Reminder $_ })
        $script:tz = if ($doc.timeZone) { [string]$doc.timeZone } else { [System.TimeZoneInfo]::Local.Id }
        Write-Log "Loaded $($script:list.Count) reminder(s), time zone: $($script:tz)"
        Update-SettingsList
    } catch {
        Write-Log "reminders.json has an error: $($_.Exception.Message)"
        Show-Balloon 'Echo Reminders' 'The reminder list has an error - keeping the previous list.'
    }
}
function Get-Reminder([string]$id) { $script:list | Where-Object { $_.id -eq $id } | Select-Object -First 1 }

# A one-time reminder is finished once it has been marked done on or after its date
function Test-Completed($r) {
    if ($r.schedule -ne 'once' -or -not $r.date) { return $false }
    $done = (Get-S ([string]$r.id))['doneDate']
    [bool]($done -and $done -ge $r.date)
}

# Does this reminder fall on day $d?
#   weekly : the ticked weekdays (none ticked = every day)
#   once   : its date; if missed (laptop off, never marked done) it keeps coming back until Done
#   monthly: the start date's day of month, every N months; 31st = last day in shorter months
#   yearly : the date's day and month every year; 29 Feb = 28 Feb in other years
function Test-ScheduledOn($r, [datetime]$d, [switch]$NoCatchUp) {
    $d = $d.Date
    switch ([string]$r.schedule) {
        'once' {
            if (-not $r.date) { return $false }
            $s = [datetime]$r.date
            if ($d -eq $s) { return $true }
            return (-not $NoCatchUp -and $d -gt $s -and -not (Test-Completed $r))
        }
        'monthly' {
            if (-not $r.date) { return $false }
            $s = [datetime]$r.date
            if ($d -lt $s) { return $false }
            $step = [Math]::Max(1, [int]$r.everyMonths)
            $months = ($d.Year - $s.Year) * 12 + ($d.Month - $s.Month)
            if ($months % $step -ne 0) { return $false }
            return $d.Day -eq [Math]::Min($s.Day, [datetime]::DaysInMonth($d.Year, $d.Month))
        }
        'yearly' {
            if (-not $r.date) { return $false }
            $s = [datetime]$r.date
            if ($d -lt $s -or $d.Month -ne $s.Month) { return $false }
            return $d.Day -eq [Math]::Min($s.Day, [datetime]::DaysInMonth($d.Year, $d.Month))
        }
        default {
            if (-not $r.days -or @($r.days).Count -eq 0) { return $true }
            return (@($r.days) -contains (Get-DayName $d))
        }
    }
}

# Next day (after today) this reminder falls on, or $null
function Get-NextDate($r) {
    $today = (Get-Now).Date
    if ($r.schedule -eq 'once') {
        if (-not $r.date) { return $null }
        $s = [datetime]$r.date
        if ($s -gt $today) { return $s } else { return $null }
    }
    for ($i = 1; $i -le 800; $i++) {
        $d = $today.AddDays($i)
        if (Test-ScheduledOn $r $d -NoCatchUp) { return $d }
    }
    $null
}
function Format-ShortDate([datetime]$d) {
    if ($d.Year -eq (Get-Now).Year) { $d.ToString('ddd dd MMM') } else { $d.ToString('dd MMM yyyy') }
}
function Get-Ordinal([int]$n) {
    $suffix = if ($n % 100 -ge 11 -and $n % 100 -le 13) { 'th' } else { switch ($n % 10) { 1 { 'st' } 2 { 'nd' } 3 { 'rd' } default { 'th' } } }
    "$n$suffix"
}

function Test-Due($r) {
    if ($r.enabled -eq $false -or -not $r.time) { return $false }
    $now = Get-Now
    if (-not (Test-ScheduledOn $r $now)) { return $false }
    if ($now -lt (Get-At $r.time)) { return $false }
    if ($r.until -and $now -gt (Get-At $r.until)) { return $false }
    $s = Get-S ([string]$r.id)
    if ($s['doneDate'] -eq (Get-Today)) { return $false }
    if ($s['snoozeUntil'] -and $now -lt [datetime]$s['snoozeUntil']) { return $false }
    if ($s['lastShown']) {
        $last = [datetime]$s['lastShown']
        if ($last.Date -eq $now.Date) {
            if (-not $r.repeatMinutes) { return $false }
            if ($now -lt $last.AddMinutes([int]$r.repeatMinutes)) { return $false }
        }
    }
    return $true
}

# Reminders marked "tell me if I missed it" that were shown on an earlier day but never marked done
function Get-MissedNotes {
    $today = Get-Today
    $notes = @()
    foreach ($o in $script:list) {
        if (-not $o.remindIfMissed) { continue }
        $s = Get-S ([string]$o.id)
        if (-not $s['lastShown']) { continue }
        $day = ([datetime]$s['lastShown']).ToString('yyyy-MM-dd')
        if ($day -ge $today) { continue }
        if ($s['doneDate'] -eq $day -or $s['missedNoted'] -eq $day) { continue }
        $notes += [pscustomobject]@{
            id   = [string]$o.id
            day  = $day
            text = "'$($o.name)' was not marked done on $(([datetime]$day).ToString('ddd dd-MMM'))."
        }
    }
    $notes
}

function Get-TodayStatus($r) {
    if ($r.enabled -eq $false) { return 'Off' }
    if (Test-Completed $r) { return 'Completed' }
    if ((Get-S '_global')['pausedDate'] -eq (Get-Today)) { return 'Paused' }
    $now = Get-Now
    if (-not (Test-ScheduledOn $r $now)) {
        $next = Get-NextDate $r
        if ($next) { return "Next: $(Format-ShortDate $next)" } else { return 'Not today' }
    }
    $s = Get-S ([string]$r.id)
    if ($s['doneDate'] -eq (Get-Today)) { return 'Done' }
    if (-not $r.time) { return '-' }
    if ($now -lt (Get-At $r.time)) { return 'Later today' }
    if ($r.until -and $now -gt (Get-At $r.until)) { return 'Missed' }
    if ($s['snoozeUntil'] -and $now -lt [datetime]$s['snoozeUntil']) { return 'Snoozed' }
    'Pending'
}
function Format-Days($days) {
    $idx = @(@($days) | ForEach-Object { [array]::IndexOf($script:dayNames, [string]$_) } | Where-Object { $_ -ge 0 } | Sort-Object -Unique)
    if ($idx.Count -eq 0) { return '-' }
    if ($idx.Count -eq 7) { return 'Every day' }
    if ($idx.Count -ge 3 -and ($idx[-1] - $idx[0] + 1) -eq $idx.Count) {
        return "$($script:dayNames[$idx[0]]) to $($script:dayNames[$idx[-1]])"
    }
    ($idx | ForEach-Object { $script:dayNames[$_] }) -join ', '
}
function Format-Schedule($r) {
    switch ([string]$r.schedule) {
        'once'    { if ($r.date) { return 'Once: ' + ([datetime]$r.date).ToString('dd MMM yyyy') } }
        'monthly' {
            if ($r.date) {
                $day = Get-Ordinal ([datetime]$r.date).Day
                if ([int]$r.everyMonths -gt 1) { return "Every $($r.everyMonths) months: $day" } else { return "Monthly: $day" }
            }
        }
        'yearly'  { if ($r.date) { return 'Yearly: ' + ([datetime]$r.date).ToString('d MMM') } }
        default   { return (Format-Days $r.days) }
    }
    '-'
}
function Format-Time($r)   { if ($r.until) { "$($r.time) - $($r.until)" } else { [string]$r.time } }
function Format-Repeat($m) { if ([int]$m -gt 0) { "Every $m min" } else { 'Once' } }

# =====================================================================
# Pop-up
# =====================================================================
function Show-Popup($r, [switch]$IsPreview) {
    $id  = [string]$r.id
    $key = if ($IsPreview) { "preview:$id" } else { $id }
    if ($script:popups.ContainsKey($key)) {
        $old = $script:popups[$key]; $script:popups.Remove($key)
        try { $old.Close() } catch {}
    }

    $text = if ($r.message) { [string]$r.message } else { [string]$r.name }
    if ($r.schedule -eq 'once' -and $r.date -and (Get-Now).Date -gt [datetime]$r.date) {
        $text += "`r`n(This was due on $(([datetime]$r.date).ToString('ddd dd MMM yyyy')).)"
    }
    $notes = @(Get-MissedNotes)
    if ($notes.Count) {
        $text += "`r`n`r`n" + (($notes | ForEach-Object { $_.text }) -join "`r`n")
        if (-not $IsPreview) {
            foreach ($n in $notes) { (Get-S $n.id)['missedNoted'] = $n.day }
            Save-State
        }
    }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = if ($IsPreview) { 'Echo Reminders (preview)' } else { 'Echo Reminders' }
    $f.FormBorderStyle = 'FixedToolWindow'
    $f.TopMost = $true
    $f.ShowInTaskbar = $false
    $f.StartPosition = 'Manual'
    $f.BackColor = [System.Drawing.Color]::White
    $f.Font = $script:uiFont
    $f.ClientSize = New-Size 380 180
    $f.Tag = @{ id = $id; key = $key; preview = [bool]$IsPreview }
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $f.Location = New-Point ($wa.Right - $f.Width - 12) ($wa.Bottom - $f.Height - 12)

    $title = New-Object System.Windows.Forms.Label
    $title.Text = [string]$r.name
    $title.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    $title.AutoSize = $true
    $title.Location = New-Point 14 10
    $f.Controls.Add($title)

    $msg = New-Object System.Windows.Forms.Label
    $msg.Name = 'msg'
    $msg.Text = $text
    $msg.Location = New-Point 14 42
    $msg.Size = New-Size 352 88
    $f.Controls.Add($msg)

    $x = 14
    if ($r.open) {
        $bOpen = New-Object System.Windows.Forms.Button
        $bOpen.Text = 'Open'; $bOpen.Tag = [string]$r.open
        $bOpen.Location = New-Point $x 138; $bOpen.Size = New-Size 110 30
        $bOpen.Add_Click({
            try { Start-Process ([string]$this.Tag) } catch { Write-Log "Open failed: $($_.Exception.Message)" }
            $this.FindForm().Controls['msg'].Text = 'Done it? Click Done so I stop reminding you today.'
        })
        $f.Controls.Add($bOpen)
        $x += 122
    }

    $bSnooze = New-Object System.Windows.Forms.Button
    $bSnooze.Text = 'Snooze 10 min'
    $bSnooze.Location = New-Point $x 138; $bSnooze.Size = New-Size 110 30
    $bSnooze.Add_Click({
        $info = $this.FindForm().Tag
        if (-not $info.preview -and -not $script:cliPreview) {
            (Get-S $info.id)['snoozeUntil'] = (Get-Now).AddMinutes(10).ToString('s')
            Save-State; Write-Log "$($info.id) snoozed 10 min"; Update-TodayColumn
        }
        $this.FindForm().Close()
    })
    $f.Controls.Add($bSnooze)
    $x += 122

    $bDone = New-Object System.Windows.Forms.Button
    $bDone.Text = 'Done'
    $bDone.Location = New-Point $x 138; $bDone.Size = New-Size 110 30
    $bDone.Add_Click({
        $info = $this.FindForm().Tag
        if (-not $info.preview -and -not $script:cliPreview) {
            (Get-S $info.id)['doneDate'] = Get-Today
            Save-State; Write-Log "$($info.id) marked done"; Update-TodayColumn
        }
        $this.FindForm().Close()
    })
    $f.Controls.Add($bDone)
    $f.AcceptButton = $bDone

    $f.Add_FormClosed({
        $k = $this.Tag.key
        if ($script:popups.ContainsKey($k) -and $script:popups[$k] -eq $this) { $script:popups.Remove($k) }
        if ($script:cliPreview) { [System.Windows.Forms.Application]::ExitThread() }
    })

    $script:popups[$key] = $f
    $f.Show()
    [System.Media.SystemSounds]::Asterisk.Play()
}

# =====================================================================
# Settings window
# =====================================================================
# All message boxes go through here (one place; the automated test answers them)
function Show-Message([string]$text, [string]$title = 'Echo Reminders', [string]$buttons = 'OK', [string]$icon = 'None') {
    [string][System.Windows.Forms.MessageBox]::Show($text, $title, $buttons, $icon)
}

# Column positions in the list
$script:colOn = 0; $script:colName = 1; $script:colWhen = 2; $script:colTime = 3
$script:colRepeat = 4; $script:colOpens = 5; $script:colToday = 6

function Update-SettingsList([string]$selectId) {
    $f = $script:settingsForm
    if (-not $f -or $f.IsDisposed) { return }
    $lv = $f.Controls['lv']
    if (-not $selectId -and $lv.SelectedItems.Count) { $selectId = [string]$lv.SelectedItems[0].Tag }
    $script:loadingUi = $true
    $lv.BeginUpdate()
    $lv.Items.Clear()
    foreach ($r in $script:list) {
        $on = ($r.enabled -ne $false)
        $it = New-Object System.Windows.Forms.ListViewItem($(if ($on) { 'On' } else { 'Off' }))
        $it.Tag = [string]$r.id
        [void]$it.SubItems.Add([string]$r.name)
        [void]$it.SubItems.Add((Format-Schedule $r))
        [void]$it.SubItems.Add((Format-Time $r))
        [void]$it.SubItems.Add((Format-Repeat $r.repeatMinutes))
        [void]$it.SubItems.Add($(if ($r.open) { [string]$r.open } else { '-' }))
        [void]$it.SubItems.Add((Get-TodayStatus $r))
        if (-not $on -or (Test-Completed $r)) { $it.ForeColor = [System.Drawing.Color]::Gray }
        [void]$lv.Items.Add($it)
    }
    # Keep the selected reminder selected; otherwise select the first one
    $target = $null
    foreach ($it in $lv.Items) { if ($selectId -and [string]$it.Tag -eq $selectId) { $target = $it } }
    if (-not $target -and $lv.Items.Count) { $target = $lv.Items[0] }
    if ($target) { $target.Selected = $true; $target.Focused = $true }
    $lv.EndUpdate()
    if ($target) { $target.EnsureVisible() }

    $lv.Controls['empty'].Visible = ($script:list.Count -eq 0)
    $f.Controls['pause'].Checked = ((Get-S '_global')['pausedDate'] -eq (Get-Today))
    $tzBox = $f.Controls['tz']
    $i = [array]::IndexOf($script:tzIds, [string]$script:tz)
    if ($i -ge 0 -and $tzBox.SelectedIndex -ne $i) { $tzBox.SelectedIndex = $i }
    $script:loadingUi = $false
    Update-SettingsButtons
}

# Edit / Switch / Delete / Preview only work with a reminder selected
function Update-SettingsButtons {
    $f = $script:settingsForm
    if (-not $f -or $f.IsDisposed) { return }
    $lv = $f.Controls['lv']
    $has = ($lv.SelectedItems.Count -gt 0)
    foreach ($n in 'btnEdit', 'btnToggle', 'btnDelete', 'btnPreview') { $f.Controls[$n].Enabled = $has }
    $r = if ($has) { Get-Reminder ([string]$lv.SelectedItems[0].Tag) } else { $null }
    $f.Controls['btnToggle'].Text = if (-not $r) { 'Switch on/off' } elseif ($r.enabled -ne $false) { 'Switch off' } else { 'Switch on' }
}

function Update-TodayColumn {
    $f = $script:settingsForm
    if (-not $f -or $f.IsDisposed) { return }
    foreach ($it in $f.Controls['lv'].Items) {
        $r = Get-Reminder ([string]$it.Tag)
        if ($r) { $it.SubItems[$script:colToday].Text = Get-TodayStatus $r }
    }
}

function Get-SelectedReminder {
    $f = $script:settingsForm
    if (-not $f -or $f.IsDisposed) { return $null }
    $lv = $f.Controls['lv']
    if ($lv.SelectedItems.Count -eq 0) {
        Show-Message 'Select a reminder in the list first.' | Out-Null
        return $null
    }
    Get-Reminder ([string]$lv.SelectedItems[0].Tag)
}

function Add-NewReminder {
    $new = Show-Editor $null
    if ($new) {
        $script:list = @($script:list) + $new
        Save-List; Write-Log "Added $($new.id) ($($new.name))"; Update-SettingsList $new.id
    }
}

function Edit-SelectedReminder {
    $r = Get-SelectedReminder
    if (-not $r) { return }
    $new = Show-Editor $r
    if ($new) {
        $script:list = @($script:list | ForEach-Object { if ($_.id -eq $new.id) { $new } else { $_ } })
        Save-List; Write-Log "Edited $($new.id) ($($new.name))"; Update-SettingsList $new.id
    }
}

function Switch-SelectedReminder {
    $r = Get-SelectedReminder
    if (-not $r) { return }
    $r.enabled = -not ($r.enabled -ne $false)
    Save-List
    Write-Log "$($r.id) $(if ($r.enabled) { 'switched on' } else { 'switched off' })"
    Update-SettingsList $r.id
}

function Remove-SelectedReminder {
    $r = Get-SelectedReminder
    if (-not $r) { return }
    $ok = Show-Message "Delete the reminder '$($r.name)'?" 'Echo Reminders' 'YesNo' 'Question'
    if ($ok -eq 'Yes') {
        $script:list = @($script:list | Where-Object { $_.id -ne $r.id })
        $script:state.Remove([string]$r.id); Save-State
        Save-List; Write-Log "Deleted $($r.id) ($($r.name))"; Update-SettingsList
    }
}

function Show-SelectedPreview {
    $r = Get-SelectedReminder
    if ($r) { Show-Popup $r -IsPreview }
}

function Show-Settings {
    if ($script:settingsForm -and -not $script:settingsForm.IsDisposed) {
        $script:settingsForm.WindowState = 'Normal'
        $script:settingsForm.Activate()
        return
    }
    $f = New-Object System.Windows.Forms.Form
    $f.Text = 'Echo Reminders'
    $f.Font = $script:uiFont
    $f.Icon = Get-AppIcon 32
    $f.ClientSize = New-Size 800 440
    $f.MinimumSize = New-Size 720 380
    $f.StartPosition = 'CenterScreen'

    $lv = New-Object System.Windows.Forms.ListView
    $lv.Name = 'lv'
    $lv.View = 'Details'
    $lv.FullRowSelect = $true
    $lv.MultiSelect = $false
    $lv.HideSelection = $false
    $lv.Location = New-Point 12 12
    $lv.Size = New-Size 776 310
    $lv.Anchor = 'Top, Bottom, Left, Right'
    foreach ($c in @(@('On', 45), @('Name', 170), @('When', 145), @('Time', 95), @('Repeat', 95), @('Opens', 95), @('Today', 125))) {
        [void]$lv.Columns.Add($c[0], $c[1])
    }
    $lv.Add_SelectedIndexChanged({ if (-not $script:loadingUi) { Update-SettingsButtons } })
    $lv.Add_DoubleClick({ Edit-SelectedReminder })
    $lv.Add_KeyDown({
        if ($_.KeyCode -eq [System.Windows.Forms.Keys]::Enter) { $_.Handled = $true; Edit-SelectedReminder }
        elseif ($_.KeyCode -eq [System.Windows.Forms.Keys]::Space) { $_.Handled = $true; Switch-SelectedReminder }
        elseif ($_.KeyCode -eq [System.Windows.Forms.Keys]::Delete) { $_.Handled = $true; Remove-SelectedReminder }
    })
    $f.Controls.Add($lv)

    $empty = New-Object System.Windows.Forms.Label
    $empty.Name = 'empty'
    $empty.Text = "No reminders yet.`r`nClick 'Add reminder' below to create your first one."
    $empty.TextAlign = 'MiddleCenter'
    $empty.ForeColor = [System.Drawing.Color]::Gray
    $empty.BackColor = [System.Drawing.SystemColors]::Window
    $empty.Location = New-Point 2 40
    $empty.Size = New-Size 770 120
    $empty.Anchor = 'Top, Left, Right'
    $lv.Controls.Add($empty)

    # Buttons under the list
    $buttons = @(
        @('btnAdd', 'Add reminder', { Add-NewReminder }),
        @('btnEdit', 'Edit', { Edit-SelectedReminder }),
        @('btnToggle', 'Switch off', { Switch-SelectedReminder }),
        @('btnDelete', 'Delete', { Remove-SelectedReminder }),
        @('btnPreview', 'Preview pop-up', { Show-SelectedPreview })
    )
    $x = 12
    foreach ($b in $buttons) {
        $btn = New-Object System.Windows.Forms.Button
        $btn.Name = $b[0]
        $btn.Text = $b[1]
        $btn.Location = New-Point $x 334
        $btn.Size = New-Size 130 32
        $btn.Anchor = 'Bottom, Left'
        $btn.Add_Click($b[2])
        $f.Controls.Add($btn)
        $x += 140
    }

    # Bottom row: time zone, pause, close
    $tzLabel = New-Object System.Windows.Forms.Label
    $tzLabel.Text = 'Times are in:'
    $tzLabel.AutoSize = $true
    $tzLabel.Location = New-Point 12 392
    $tzLabel.Anchor = 'Bottom, Left'
    $f.Controls.Add($tzLabel)

    $tzBox = New-Object System.Windows.Forms.ComboBox
    $tzBox.Name = 'tz'
    $tzBox.DropDownStyle = 'DropDownList'
    $tzBox.Location = New-Point 110 388
    $tzBox.Size = New-Size 360 28
    $tzBox.Anchor = 'Bottom, Left'
    $zones = [System.TimeZoneInfo]::GetSystemTimeZones()
    $script:tzIds = @($zones | ForEach-Object { $_.Id })
    foreach ($z in $zones) { [void]$tzBox.Items.Add($z.DisplayName) }
    $tzBox.Add_SelectedIndexChanged({
        if ($script:loadingUi -or $this.SelectedIndex -lt 0) { return }
        $script:tz = $script:tzIds[$this.SelectedIndex]
        Save-List; Write-Log "Time zone set to $($script:tz)"; Update-TodayColumn
    })
    $f.Controls.Add($tzBox)

    $pause = New-Object System.Windows.Forms.CheckBox
    $pause.Name = 'pause'
    $pause.Text = 'Pause for today'
    $pause.AutoSize = $true
    $pause.Location = New-Point 490 390
    $pause.Anchor = 'Bottom, Left'
    $pause.Add_CheckedChanged({
        if ($script:loadingUi) { return }
        (Get-S '_global')['pausedDate'] = if ($this.Checked) { Get-Today } else { $null }
        Save-State; Write-Log $(if ($this.Checked) { 'Paused for today' } else { 'Resumed' })
        Update-TodayColumn
    })
    $f.Controls.Add($pause)

    $close = New-Object System.Windows.Forms.Button
    $close.Name = 'btnClose'
    $close.Text = 'Close'
    $close.Location = New-Point 688 386
    $close.Size = New-Size 100 32
    $close.Anchor = 'Bottom, Right'
    $close.Add_Click({ $this.FindForm().Close() })
    $f.Controls.Add($close)
    $f.CancelButton = $close

    $f.Add_FormClosed({ $script:settingsForm = $null })

    $script:settingsForm = $f
    Update-SettingsList
    $f.Show()
    $f.Activate()
    $lv.Focus() | Out-Null
}

# =====================================================================
# Add / edit window
# =====================================================================
function Add-FieldLabel($form, [string]$text, [int]$y) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text
    $l.AutoSize = $true
    $l.Location = New-Point 14 ($y + 3)
    $form.Controls.Add($l)
}
function New-TimePicker([string]$name, [string]$hhmm, [int]$x, [int]$y) {
    $t = New-Object System.Windows.Forms.DateTimePicker
    $t.Name = $name
    $t.Format = 'Custom'
    $t.CustomFormat = 'HH:mm'
    $t.ShowUpDown = $true
    $t.Location = New-Point $x $y
    $t.Size = New-Size 80 28
    $t.Value = [datetime]::Today.Add([timespan]::Parse($hhmm))
    $t
}

function Read-EditorFields($d) {
    $c = $d.Controls
    $name     = $c['name'].Text.Trim()
    $schedule = $script:schedules[[Math]::Max(0, $c['schedule'].SelectedIndex)]
    $date     = $c['date'].Value.ToString('yyyy-MM-dd')
    $every    = $script:monthSteps[[Math]::Max(0, $c['everyMonths'].SelectedIndex)]
    $days     = @(for ($i = 0; $i -lt 7; $i++) { if ($c["day$i"].Checked) { $script:dayNames[$i] } })
    $start    = $c['start'].Value.ToString('HH:mm')
    $until    = if ($c['hasUntil'].Checked) { $c['until'].Value.ToString('HH:mm') } else { $null }
    $repeat   = $script:repeatValues[[Math]::Max(0, $c['repeat'].SelectedIndex)]
    $open     = $c['open'].Text.Trim().Trim('"')

    $errors = @()
    if (-not $name) { $errors += 'Give the reminder a name.' }
    if ($schedule -eq 'weekly' -and $days.Count -eq 0) { $errors += 'Tick at least one day.' }
    if ($schedule -eq 'once' -and $d.Tag.isNew -and $date -lt (Get-Today)) { $errors += 'Pick today or a later date.' }
    if ($until -and $until -le $start) { $errors += 'The stop time must be later than the start time.' }
    if ($open -and $open -notmatch '^(https?://|mailto:)' -and -not (Test-Path -LiteralPath $open)) {
        $errors += "Can't find '$open'. Use a website starting with https:// or a file that exists."
    }
    $r = New-Reminder -id $d.Tag.id -name $name -message $c['message'].Text.Trim() -schedule $schedule -date $date `
        -everyMonths $every -days $days -time $start -until $until -repeat $repeat -open $open `
        -remindIfMissed $c['missed'].Checked -enabled $c['enabled'].Checked
    [pscustomobject]@{ reminder = $r; errors = $errors }
}

# Show the controls that fit the chosen "Repeats" option, and the summary line
function Update-EditorSchedule($d) {
    $c = $d.Controls
    $schedule = $script:schedules[[Math]::Max(0, $c['schedule'].SelectedIndex)]
    $weekly = ($schedule -eq 'weekly')
    for ($i = 0; $i -lt 7; $i++) { $c["day$i"].Visible = $weekly }
    $c['date'].Visible = -not $weekly
    $c['everyMonths'].Visible = ($schedule -eq 'monthly')
    foreach ($q in $c | Where-Object { $_.Name -like 'quick*' }) { $q.Visible = -not $weekly }
    $c['schedLabel'].Text = if ($weekly) { 'Days' } elseif ($schedule -eq 'once') { 'Date' } else { 'Starting' }

    $dt = $c['date'].Value.Date
    $c['schedHint'].Text = switch ($schedule) {
        'once'    { "Just once, on $($dt.ToString('dddd d MMMM yyyy'))." }
        'monthly' {
            $step = $script:monthSteps[[Math]::Max(0, $c['everyMonths'].SelectedIndex)]
            $every = if ($step -eq 1) { 'every month' } else { "every $step months" }
            $tail = if ($dt.Day -gt 28) { ' (last day in shorter months)' } else { '' }
            "On the $(Get-Ordinal $dt.Day), $every, starting $($dt.ToString('MMM yyyy'))$tail."
        }
        'yearly'  { "Every year on $($dt.ToString('d MMMM')), starting $($dt.Year)." }
        default   { 'Every week on the ticked days.' }
    }
}

function Show-Editor($r) {
    $isNew = -not $r
    $d = New-Object System.Windows.Forms.Form
    $d.Text = if ($isNew) { 'Add reminder' } else { 'Edit reminder' }
    $d.Font = $script:uiFont
    $d.FormBorderStyle = 'FixedDialog'
    $d.Icon = Get-AppIcon 32
    $d.MaximizeBox = $false
    $d.MinimizeBox = $false
    $d.ShowInTaskbar = $false
    $d.StartPosition = 'CenterParent'
    $d.ClientSize = New-Size 580 560
    $d.Tag = @{ id = $(if ($isNew) { $null } else { [string]$r.id }); isNew = $isNew; result = $null }

    $fx = 150   # where the input fields start

    # Name
    Add-FieldLabel $d 'Name' 14
    $tName = New-Object System.Windows.Forms.TextBox
    $tName.Name = 'name'; $tName.Location = New-Point $fx 14; $tName.Size = New-Size 410 28
    $tName.Text = if ($isNew) { '' } else { [string]$r.name }
    $d.Controls.Add($tName)

    # Message
    Add-FieldLabel $d 'Message' 52
    $tMsg = New-Object System.Windows.Forms.TextBox
    $tMsg.Name = 'message'; $tMsg.Multiline = $true; $tMsg.ScrollBars = 'Vertical'
    $tMsg.Location = New-Point $fx 52; $tMsg.Size = New-Size 410 56
    $tMsg.Text = if ($isNew) { '' } else { [string]$r.message }
    $d.Controls.Add($tMsg)

    # Repeats
    Add-FieldLabel $d 'Repeats' 122
    $cSched = New-Object System.Windows.Forms.ComboBox
    $cSched.Name = 'schedule'
    $cSched.DropDownStyle = 'DropDownList'
    $cSched.Location = New-Point $fx 122
    $cSched.Size = New-Size 200 28
    foreach ($t in @('Weekly (on set days)', 'Once (on one date)', 'Monthly', 'Yearly')) { [void]$cSched.Items.Add($t) }
    $si = [array]::IndexOf($script:schedules, $(if ($isNew) { 'weekly' } else { [string]$r.schedule }))
    $cSched.SelectedIndex = if ($si -ge 0) { $si } else { 0 }
    $d.Controls.Add($cSched)

    $cEvery = New-Object System.Windows.Forms.ComboBox
    $cEvery.Name = 'everyMonths'
    $cEvery.DropDownStyle = 'DropDownList'
    $cEvery.Location = New-Point ($fx + 210) 122
    $cEvery.Size = New-Size 160 28
    foreach ($m in $script:monthSteps) { [void]$cEvery.Items.Add($(if ($m -eq 1) { 'every month' } else { "every $m months" })) }
    $ei = [array]::IndexOf($script:monthSteps, $(if ($isNew) { 1 } else { [int]$r.everyMonths }))
    $cEvery.SelectedIndex = if ($ei -ge 0) { $ei } else { 0 }
    $d.Controls.Add($cEvery)

    # Days (weekly) or date (once / monthly / yearly) - same row
    $lSched = New-Object System.Windows.Forms.Label
    $lSched.Name = 'schedLabel'
    $lSched.AutoSize = $true
    $lSched.Location = New-Point 14 163
    $d.Controls.Add($lSched)

    $selDays = if ($isNew) { @('Sun', 'Mon', 'Tue', 'Wed', 'Thu') } else { @($r.days) }
    for ($i = 0; $i -lt 7; $i++) {
        $cb = New-Object System.Windows.Forms.CheckBox
        $cb.Name = "day$i"
        $cb.Text = $script:dayNames[$i]
        $cb.AutoSize = $true
        $cb.Location = New-Point ($fx + $i * 58) 162
        $cb.Checked = ($selDays -contains $script:dayNames[$i])
        $d.Controls.Add($cb)
    }

    $dp = New-Object System.Windows.Forms.DateTimePicker
    $dp.Name = 'date'
    $dp.Format = 'Custom'
    $dp.CustomFormat = 'ddd dd MMM yyyy'
    $dp.Location = New-Point $fx 160
    $dp.Size = New-Size 170 28
    $dp.Value = if (-not $isNew -and $r.date) { [datetime]$r.date } else { (Get-Now).Date.AddDays(1) }
    $d.Controls.Add($dp)

    # Quick date buttons
    $quick = @(@('Tomorrow', 'd', 1), @('1 week', 'd', 7), @('1 month', 'm', 1), @('3 months', 'm', 3), @('6 months', 'm', 6), @('1 year', 'm', 12))
    $qx = $fx
    foreach ($q in $quick) {
        $b = New-Object System.Windows.Forms.Button
        $b.Name = 'quick' + $q[0]
        $b.Text = $q[0]
        $b.Tag = @{ unit = $q[1]; n = $q[2] }
        $b.Location = New-Point $qx 196
        $b.Size = New-Size 66 28
        $b.Font = New-Object System.Drawing.Font('Segoe UI', 8.5)
        $b.Add_Click({
            $base = (Get-Now).Date
            $this.FindForm().Controls['date'].Value = if ($this.Tag.unit -eq 'd') { $base.AddDays($this.Tag.n) } else { $base.AddMonths($this.Tag.n) }
        })
        $d.Controls.Add($b)
        $qx += 69
    }

    $hSched = New-Object System.Windows.Forms.Label
    $hSched.Name = 'schedHint'
    $hSched.ForeColor = [System.Drawing.Color]::DarkSlateBlue
    $hSched.Location = New-Point $fx 230
    $hSched.Size = New-Size 420 22
    $d.Controls.Add($hSched)

    $cSched.Add_SelectedIndexChanged({ Update-EditorSchedule $this.FindForm() })
    $cEvery.Add_SelectedIndexChanged({ Update-EditorSchedule $this.FindForm() })
    $dp.Add_ValueChanged({ Update-EditorSchedule $this.FindForm() })

    # Start time
    Add-FieldLabel $d 'Start at' 266
    $d.Controls.Add((New-TimePicker 'start' $(if ($isNew) { '09:00' } else { [string]$r.time }) $fx 266))

    # Stop time
    Add-FieldLabel $d 'Stop at' 304
    $cbUntil = New-Object System.Windows.Forms.CheckBox
    $cbUntil.Name = 'hasUntil'
    $cbUntil.AutoSize = $true
    $cbUntil.Location = New-Point $fx 306
    $cbUntil.Checked = (-not $isNew -and [bool]$r.until)
    $d.Controls.Add($cbUntil)
    $tUntil = New-TimePicker 'until' $(if (-not $isNew -and $r.until) { [string]$r.until } else { '23:59' }) ($fx + 24) 304
    $tUntil.Enabled = $cbUntil.Checked
    $d.Controls.Add($tUntil)
    $hUntil = New-Object System.Windows.Forms.Label
    $hUntil.Text = 'If not ticked, it keeps reminding until midnight.'
    $hUntil.ForeColor = [System.Drawing.Color]::Gray
    $hUntil.AutoSize = $true
    $hUntil.Location = New-Point ($fx + 115) 307
    $d.Controls.Add($hUntil)
    $cbUntil.Add_CheckedChanged({ $this.FindForm().Controls['until'].Enabled = $this.Checked })

    # Repeat during the day
    Add-FieldLabel $d 'Remind again' 342
    $cRep = New-Object System.Windows.Forms.ComboBox
    $cRep.Name = 'repeat'
    $cRep.DropDownStyle = 'DropDownList'
    $cRep.Location = New-Point $fx 342
    $cRep.Size = New-Size 200 28
    foreach ($v in $script:repeatValues) { [void]$cRep.Items.Add($(if ($v -eq 0) { "Don't repeat" } else { "Every $v min until Done" })) }
    $cur = if ($isNew) { 30 } else { [int]$r.repeatMinutes }
    $idx = [array]::IndexOf($script:repeatValues, $cur)
    $cRep.SelectedIndex = if ($idx -ge 0) { $idx } else { 0 }
    $d.Controls.Add($cRep)

    # Open
    Add-FieldLabel $d 'Open button' 380
    $tOpen = New-Object System.Windows.Forms.TextBox
    $tOpen.Name = 'open'
    $tOpen.Location = New-Point $fx 380
    $tOpen.Size = New-Size 320 28
    $tOpen.Text = if ($isNew) { '' } else { [string]$r.open }
    $d.Controls.Add($tOpen)
    $bBrowse = New-Object System.Windows.Forms.Button
    $bBrowse.Text = 'Browse...'
    $bBrowse.Location = New-Point ($fx + 326) 378
    $bBrowse.Size = New-Size 84 30
    $bBrowse.Add_Click({
        $dlg = New-Object System.Windows.Forms.OpenFileDialog
        $dlg.Title = 'Choose a file to open from the reminder'
        if ($dlg.ShowDialog() -eq 'OK') { $this.FindForm().Controls['open'].Text = $dlg.FileName }
    })
    $d.Controls.Add($bBrowse)
    $hOpen = New-Object System.Windows.Forms.Label
    $hOpen.Text = 'Optional. A website (https://...) or a file. Leave empty for no Open button.'
    $hOpen.ForeColor = [System.Drawing.Color]::Gray
    $hOpen.AutoSize = $true
    $hOpen.Location = New-Point $fx 412
    $d.Controls.Add($hOpen)

    # Options
    $cbMissed = New-Object System.Windows.Forms.CheckBox
    $cbMissed.Name = 'missed'
    $cbMissed.Text = "If I never click Done, mention it in the next day's first pop-up"
    $cbMissed.AutoSize = $true
    $cbMissed.Location = New-Point $fx 442
    $cbMissed.Checked = (-not $isNew -and [bool]$r.remindIfMissed)
    $d.Controls.Add($cbMissed)

    $cbOn = New-Object System.Windows.Forms.CheckBox
    $cbOn.Name = 'enabled'
    $cbOn.Text = 'Switched on'
    $cbOn.AutoSize = $true
    $cbOn.Location = New-Point $fx 472
    $cbOn.Checked = ($isNew -or $r.enabled -ne $false)
    $d.Controls.Add($cbOn)

    # Buttons
    $bPrev = New-Object System.Windows.Forms.Button
    $bPrev.Text = 'Preview pop-up'
    $bPrev.Location = New-Point 14 514
    $bPrev.Size = New-Size 130 32
    $bPrev.Add_Click({
        $res = Read-EditorFields $this.FindForm()
        $p = $res.reminder
        if (-not $p.name) { $p.name = '(no name yet)' }
        Show-Popup $p -IsPreview
    })
    $d.Controls.Add($bPrev)

    $bSave = New-Object System.Windows.Forms.Button
    $bSave.Text = 'Save'
    $bSave.Location = New-Point 360 514
    $bSave.Size = New-Size 96 32
    $bSave.Add_Click({
        $form = $this.FindForm()
        $res = Read-EditorFields $form
        if ($res.errors.Count) {
            Show-Message ($res.errors -join "`r`n") 'Please check' 'OK' 'Warning' | Out-Null
            return
        }
        $form.Tag.result = $res.reminder
        $form.DialogResult = 'OK'
    })
    $d.Controls.Add($bSave)
    $d.AcceptButton = $bSave

    $bCancel = New-Object System.Windows.Forms.Button
    $bCancel.Text = 'Cancel'
    $bCancel.Location = New-Point 464 514
    $bCancel.Size = New-Size 96 32
    $bCancel.DialogResult = 'Cancel'
    $d.Controls.Add($bCancel)
    $d.CancelButton = $bCancel

    Update-EditorSchedule $d

    $owner = $script:settingsForm
    $result = if ($owner -and -not $owner.IsDisposed) { $d.ShowDialog($owner) } else { $d.ShowDialog() }
    $out = if ($result -eq 'OK') { $d.Tag.result } else { $null }
    $d.Dispose()
    $out
}

# =====================================================================
# Main loop
# =====================================================================
function Test-Locked { [bool](Get-Process -Name LogonUI -ErrorAction SilentlyContinue) }

function Invoke-Check {
    try {
        Update-List
        Update-TodayColumn
        if (Test-Locked) { return }
        if ((Get-S '_global')['pausedDate'] -eq (Get-Today)) { return }
        foreach ($r in $script:list) {
            if (Test-Due $r) {
                (Get-S ([string]$r.id))['lastShown'] = (Get-Now).ToString('s')
                Save-State
                Write-Log "Showing $($r.id) ($($r.name))"
                Show-Popup $r
            }
        }
    } catch { Write-Log "Check error: $($_.Exception.Message)" }
}

if ($MakeIcon) {
    Save-BellIcon (Join-Path $dataDir 'EchoReminders.ico')
    exit 0
}

Read-State
Update-List

if ($Preview) {
    $r = Get-Reminder $Preview
    if (-not $r) {
        Show-Message "No reminder with id '$Preview'." | Out-Null
        exit 1
    }
    Show-Popup $r -IsPreview
    [System.Windows.Forms.Application]::Run()
    exit 0
}

# Only one copy runs. Starting it again with -Settings asks the running copy to open its window.
$showSignal = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, 'Local\EchoRemindersShowSettings')
$mutex = New-Object System.Threading.Mutex($false, 'Local\EchoReminders')
try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
if (-not $owned) {
    if ($Settings) { [void]$showSignal.Set() }
    exit 0
}

$script:tray = New-Object System.Windows.Forms.NotifyIcon
$script:tray.Icon = Get-AppIcon ([System.Windows.Forms.SystemInformation]::SmallIconSize.Width)
$script:tray.Text = 'Echo Reminders'
$menu = New-Object System.Windows.Forms.ContextMenuStrip
$miManage = $menu.Items.Add('Manage reminders', $null, { Show-Settings })
$miManage.Font = New-Object System.Drawing.Font($miManage.Font, [System.Drawing.FontStyle]::Bold)
[void]$menu.Items.Add('Pause for today', $null, {
    (Get-S '_global')['pausedDate'] = Get-Today; Save-State; Write-Log 'Paused for today'
    Update-SettingsList
    Show-Balloon 'Echo Reminders' 'Paused until tomorrow.'
})
[void]$menu.Items.Add('Resume', $null, {
    (Get-S '_global')['pausedDate'] = $null; Save-State; Write-Log 'Resumed'
    Update-SettingsList; Invoke-Check
})
[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
[void]$menu.Items.Add('Exit', $null, {
    $script:tray.Visible = $false
    [System.Windows.Forms.Application]::Exit()
})
$script:tray.ContextMenuStrip = $menu
$script:tray.Add_DoubleClick({ Show-Settings })
$script:tray.Visible = $true

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 30000
$timer.Add_Tick({ Invoke-Check })
$timer.Start()

$signalTimer = New-Object System.Windows.Forms.Timer
$signalTimer.Interval = 1000
$signalTimer.Add_Tick({ if ($showSignal.WaitOne(0)) { Show-Settings } })
$signalTimer.Start()

Write-Log 'Started'
Invoke-Check
if ($Settings) { Show-Settings }
[System.Windows.Forms.Application]::Run()

$timer.Stop(); $signalTimer.Stop()
$script:tray.Visible = $false
$script:tray.Dispose()
try { $mutex.ReleaseMutex() } catch {}
Write-Log 'Stopped'
