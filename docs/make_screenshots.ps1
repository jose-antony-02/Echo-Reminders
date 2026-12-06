# Makes the screenshots used in README.md (docs/images/*.png) from example reminders.
# Uses a temporary data folder - your own reminders are never touched.
#   powershell -STA -ExecutionPolicy Bypass -File docs\make_screenshots.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$src = Join-Path $PSScriptRoot '..\Reminders\EchoReminders.ps1'
$out = Join-Path $PSScriptRoot 'images'
New-Item -ItemType Directory -Force $out | Out-Null

$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $src), [ref]$null, [ref]$null)
foreach ($fn in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}
foreach ($st in $ast.EndBlock.Statements) {
    if ($st -is [System.Management.Automation.Language.AssignmentStatementAst] -and $st.Left.Extent.Text -like '$script:*') {
        . ([scriptblock]::Create($st.Extent.Text))
    }
}

$dataDir = Join-Path $env:TEMP ('echo_shots_' + [guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory $dataDir | Out-Null
$listPath = Join-Path $dataDir 'reminders.json'; $statePath = Join-Path $dataDir 'state.json'; $logPath = Join-Path $dataDir 'log.txt'
$next = (Get-Date).Date.AddMonths(4).ToString('yyyy-MM-dd')
@"
{ "timeZone": "India Standard Time", "reminders": [
 { "id": "s1", "name": "Zoho check-in",  "message": "Good morning! Check in to Zoho People.", "schedule": "weekly", "days": ["Sun","Mon","Tue","Wed","Thu"], "time": "09:00", "until": "11:00", "repeatMinutes": 30, "open": "https://people.zoho.in", "remindIfMissed": false, "enabled": true },
 { "id": "s2", "name": "Zoho check-out", "message": "Before you finish for the day, check out of Zoho People.", "schedule": "weekly", "days": ["Sun","Mon","Tue","Wed","Thu"], "time": "21:00", "until": "23:00", "repeatMinutes": 30, "open": "https://people.zoho.in", "remindIfMissed": true, "enabled": true },
 { "id": "s3", "name": "Weekly update",  "message": "Send the weekly update to the team.", "schedule": "weekly", "days": ["Thu"], "time": "16:00", "repeatMinutes": 60, "open": "", "remindIfMissed": false, "enabled": true },
 { "id": "s4", "name": "Submit expenses", "message": "Submit this month's expense claims.", "schedule": "monthly", "date": "2027-01-25", "everyMonths": 1, "time": "10:00", "until": "18:00", "repeatMinutes": 60, "open": "", "remindIfMissed": false, "enabled": true },
 { "id": "s5", "name": "Licence renewal", "message": "The software licence expires next month. Start the renewal.", "schedule": "once", "date": "$next", "time": "10:00", "repeatMinutes": 60, "open": "", "remindIfMissed": false, "enabled": true },
 { "id": "s6", "name": "Car insurance",   "message": "Renew the car insurance.", "schedule": "yearly", "date": "2027-03-14", "time": "09:30", "repeatMinutes": 0, "open": "", "remindIfMissed": false, "enabled": false } ] }
"@ | Set-Content -Path $listPath -Encoding UTF8

function Show-Message { 'OK' }
function Start-Process { }
function Test-Locked { $false }
function Pump([int]$ms = 300) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
}
Add-Type -Namespace Shot -Name Win -MemberDefinition '[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hwnd, IntPtr hdc, uint flags);'
# Windows' own capture (draws drop-downs, dates and the title bar exactly as on screen)
function Save-Shot($form, [string]$name) {
    $bmp = $null
    foreach ($flag in 2, 2, 0, 0) {
        $form.Refresh(); Pump 400
        $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $hdc = $g.GetHdc()
        [void][Shot.Win]::PrintWindow($form.Handle, $hdc, $flag)
        $g.ReleaseHdc($hdc); $g.Dispose()
        # a window Windows would not draw comes back black - try again
        $mid = $bmp.GetPixel([int]($bmp.Width / 2), [int]($bmp.Height / 2))
        if ($mid.R + $mid.G + $mid.B -gt 30) { break }
        $bmp.Dispose(); $bmp = $null
    }
    if (-not $bmp) {
        # Fallback: .NET drawing, which leaves drop-down lists blank - draw their text in
        $bmp = New-Object System.Drawing.Bitmap($form.Width, $form.Height)
        $form.DrawToBitmap($bmp, (New-Object System.Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
        $border = [int](($form.Width - $form.ClientSize.Width) / 2)
        $title = $form.Height - $form.ClientSize.Height - $border
        foreach ($cb in @($form.Controls | Where-Object { $_ -is [System.Windows.Forms.ComboBox] -and $_.SelectedIndex -ge 0 })) {
            $r = New-Object System.Drawing.RectangleF(($cb.Left + $border + 4), ($cb.Top + $title + 4), ($cb.Width - 26), ($cb.Height - 6))
            $g.DrawString([string]$cb.SelectedItem, $cb.Font, [System.Drawing.Brushes]::Black, $r)
        }
        $g.Dispose()
    }
    $file = Join-Path $out $name
    $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    "saved $file"
}
function Park($form) { $form.Location = New-Object System.Drawing.Point(-4000, -4000) }

# Drive the modal Add/Edit window from a timer
$script:drive = $null
$timer = New-Object System.Windows.Forms.Timer; $timer.Interval = 200
$timer.Add_Tick({
    $dlg = @([System.Windows.Forms.Application]::OpenForms) | Where-Object { $_.Text -in 'Add reminder', 'Edit reminder' -and $_.Visible } | Select-Object -First 1
    if ($dlg -and $script:drive) {
        $timer.Stop(); $d = $script:drive; $script:drive = $null
        Park $dlg; Pump 300
        & $d $dlg
        $dlg.DialogResult = 'Cancel'
    }
})
function Select-Row($name) { foreach ($it in $script:settingsForm.Controls['lv'].Items) { $it.Selected = ($it.SubItems[1].Text -eq $name) }; Pump 150 }

try {
    Read-State; Update-List
    Show-Settings; Park $script:settingsForm; Pump 600
    Save-Shot $script:settingsForm 'main-window.png'

    Select-Row 'Submit expenses'
    $script:drive = { param($dlg) Save-Shot $dlg 'edit-monthly.png' }
    $timer.Start(); Edit-SelectedReminder

    Select-Row 'Zoho check-in'
    $script:drive = { param($dlg) Save-Shot $dlg 'edit-weekly.png' }
    $timer.Start(); Edit-SelectedReminder

    Show-Popup (Get-Reminder 's1'); $p = $script:popups['s1']; Park $p; Pump 400
    Save-Shot $p 'popup.png'
}
finally {
    foreach ($p in @($script:popups.Values)) { try { $p.Close() } catch {} }
    if ($script:settingsForm) { $script:settingsForm.Close() }
    Pump 200
    Remove-Item $dataDir -Recurse -Force -ErrorAction SilentlyContinue
}
