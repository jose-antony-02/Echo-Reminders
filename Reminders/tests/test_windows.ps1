# Echo Reminders - automated window test. Uses its own temp data folder; never touches the real list.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -Namespace W -Name U -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);'
[System.Windows.Forms.Application]::EnableVisualStyles()

$src = (Join-Path $PSScriptRoot '..\EchoReminders.ps1')
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
foreach ($fn in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}
foreach ($st in $ast.EndBlock.Statements) {
    if ($st -is [System.Management.Automation.Language.AssignmentStatementAst] -and $st.Left.Extent.Text -like '$script:*') {
        . ([scriptblock]::Create($st.Extent.Text))
    }
}

# --- test data folder ---
$dataDir = Join-Path $env:TEMP ('echo_ui_test_' + [guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory $dataDir | Out-Null
$listPath = Join-Path $dataDir 'reminders.json'; $statePath = Join-Path $dataDir 'state.json'; $logPath = Join-Path $dataDir 'log.txt'
'{ "timeZone": "India Standard Time", "reminders": [' +
 '{ "id": "a1", "name": "Alpha",   "message": "A", "schedule": "weekly",  "days": ["Sun","Mon","Tue","Wed","Thu"], "time": "09:00", "until": "11:00", "repeatMinutes": 30, "open": "https://example.com/alpha", "remindIfMissed": false, "enabled": true },' +
 '{ "id": "b2", "name": "Bravo",   "message": "B", "schedule": "once",    "date": "2027-01-15", "time": "10:00", "repeatMinutes": 60, "open": "", "remindIfMissed": false, "enabled": false },' +
 '{ "id": "c3", "name": "Charlie", "message": "C", "schedule": "monthly", "date": "2027-01-31", "everyMonths": 6, "time": "08:30", "until": "12:00", "repeatMinutes": 15, "open": "", "remindIfMissed": true, "enabled": true },' +
 '{ "id": "d4", "name": "Delta",   "message": "D", "schedule": "yearly",  "date": "2027-05-03", "time": "09:00", "repeatMinutes": 0, "open": "", "remindIfMissed": false, "enabled": true } ] }' |
    Set-Content -Path $listPath -Encoding UTF8

# --- stand-ins for things a test must not really do ---
$script:messages = @(); $script:nextAnswer = 'Yes'; $script:opened = @()
function Show-Message([string]$text, [string]$title = '', [string]$buttons = 'OK', [string]$icon = 'None') {
    $script:messages += $text
    if ($buttons -eq 'YesNo') { return $script:nextAnswer }
    'OK'
}
function Start-Process { param([Parameter(Position = 0)]$FilePath) $script:opened += [string]$FilePath }
function Test-Locked { $false }

# --- helpers ---
$script:pass = 0; $script:fail = 0
function Check($label, $actual, $expected) {
    if ("$actual" -eq "$expected") { $script:pass++; "PASS  $label" }
    else { $script:fail++; "FAIL  $label  (got '$actual', expected '$expected')" }
}
function Pump([int]$ms = 200) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 10 }
}
function Get-Saved { @((Get-Content $listPath -Raw -Encoding UTF8 | ConvertFrom-Json).reminders) }
function Get-SavedR($name) { Get-Saved | Where-Object { $_.name -eq $name } }
function Get-Hash { (Get-FileHash $listPath).Hash }
function Form { $script:settingsForm }
function LV { (Form).Controls['lv'] }
function Btn($n) { (Form).Controls[$n] }
function Row($name) { foreach ($it in (LV).Items) { if ($it.SubItems[1].Text -eq $name) { return $it } } }
function Select-Row($name) { foreach ($it in (LV).Items) { $it.Selected = ($it.SubItems[1].Text -eq $name) }; Pump 100 }
function Selected-Name { if ((LV).SelectedItems.Count) { (LV).SelectedItems[0].SubItems[1].Text } else { '(none)' } }
# Screen must always match the saved file
function Check-ScreenMatchesFile($label) {
    $saved = Get-Saved
    $ok = ((LV).Items.Count -eq $saved.Count)
    foreach ($s in $saved) {
        $it = Row $s.name
        if (-not $it) { $ok = $false; continue }
        $want = if ($s.enabled -ne $false) { 'On' } else { 'Off' }
        if ($it.Text -ne $want) { $ok = $false }
    }
    Check "$label - screen matches saved file" $ok $true
}
function Open-Window {
    Show-Settings
    (Form).Location = New-Object System.Drawing.Point(-4000, -4000)
    Pump 300
}
function Send-DoubleClick($item) {
    $b = $item.Bounds; $x = $b.X + 80; $y = $b.Y + [int]($b.Height / 2)
    $lp = [IntPtr](($y -shl 16) -bor $x)
    foreach ($m in 0x201, 0x202, 0x203, 0x202) { [void][W.U]::PostMessage((LV).Handle, [uint32]$m, [IntPtr]$(if ($m -eq 0x202) { 0 } else { 1 }), $lp) }
}
function Send-Key([int]$vk) {
    (LV).Focus() | Out-Null
    [void][W.U]::PostMessage((LV).Handle, 0x100, [IntPtr]$vk, [IntPtr]0)
    [void][W.U]::PostMessage((LV).Handle, 0x101, [IntPtr]$vk, [IntPtr]0)
}

# Drives the Add/Edit dialog while it is open (it blocks the caller)
$script:dlgDrive = $null
$script:dlgTimer = New-Object System.Windows.Forms.Timer
$script:dlgTimer.Interval = 150
$script:dlgTimer.Add_Tick({
    $dlg = @([System.Windows.Forms.Application]::OpenForms) | Where-Object { $_.Text -in 'Add reminder', 'Edit reminder' -and $_.Visible } | Select-Object -First 1
    if ($dlg -and $script:dlgDrive) {
        $script:dlgTimer.Stop()
        $drive = $script:dlgDrive; $script:dlgDrive = $null
        $script:dlgSeen = $dlg.Text
        try { $script:dlgOut = & $drive $dlg } catch { $script:dlgError = $_.Exception.Message }
        if ($dlg.DialogResult -eq 'None') { $script:dlgLeftOpen = $true; $dlg.DialogResult = 'Cancel' }
    }
})
function Invoke-Dialog([scriptblock]$open, [scriptblock]$drive) {
    $script:dlgDrive = $drive; $script:dlgSeen = $null; $script:dlgError = $null; $script:dlgLeftOpen = $false; $script:dlgOut = $null
    $script:dlgTimer.Start()
    & $open
    Pump 300
    $script:dlgTimer.Stop()
}
function DlgButton($dlg, $text) { $dlg.Controls | Where-Object { $_ -is [System.Windows.Forms.Button] -and $_.Text -eq $text } | Select-Object -First 1 }
function Still-Open($dlg) { $dlg.DialogResult -eq 'None' }

$todayIst = [System.TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([datetime]::Now, 'India Standard Time').Date
$wd = $null

try {
# =====================================================================
"== T1 open the window =="
$script:state = @{}; $script:list = @(); $script:listStamp = $null
Read-State; Update-List
$h0 = Get-Hash
Open-Window
Check 'T1 4 rows shown'                          (LV).Items.Count 4
Check 'T1 On column Alpha/Bravo/Charlie/Delta'   (((LV).Items | ForEach-Object { $_.Text }) -join ',') 'On,Off,On,On'
Check-ScreenMatchesFile 'T1'
Check 'T1 first row selected on open'            (Selected-Name) 'Alpha'
Check 'T1 Edit enabled'                          (Btn 'btnEdit').Enabled $true
Check 'T1 Switch button says Switch off'         (Btn 'btnToggle').Text 'Switch off'
Check 'T1 opening did not change the file'       (Get-Hash) $h0
Check 'T1 Delta When text'                       (Row 'Delta').SubItems[2].Text 'Yearly: 3 May'
Check 'T1 Charlie When text'                     (Row 'Charlie').SubItems[2].Text 'Every 6 months: 31st'
Check 'T1 Bravo Today = Off'                     (Row 'Bravo').SubItems[6].Text 'Off'

"== T2 close and reopen 3 times =="
for ($i = 1; $i -le 3; $i++) { (Btn 'btnClose').PerformClick(); Pump 200; Open-Window }
Check-ScreenMatchesFile 'T2'
Check 'T2 reopening did not change the file'     (Get-Hash) $h0
Check 'T2 no switch entries in log'              @(Get-Content $logPath -ErrorAction SilentlyContinue | Where-Object { $_ -match 'switched' }).Count 0

"== T3 Switch button =="
Select-Row 'Bravo'
Check 'T3 Bravo selected'                        (Selected-Name) 'Bravo'
Check 'T3 button says Switch on'                 (Btn 'btnToggle').Text 'Switch on'
(Btn 'btnToggle').PerformClick(); Pump
Check 'T3 Bravo saved as on'                     (Get-SavedR 'Bravo').enabled $true
Check 'T3 Bravo shows On'                        (Row 'Bravo').Text 'On'
Check 'T3 Bravo still selected'                  (Selected-Name) 'Bravo'
Check 'T3 button now says Switch off'            (Btn 'btnToggle').Text 'Switch off'
Check 'T3 Alpha untouched'                       (Get-SavedR 'Alpha').enabled $true
Check-ScreenMatchesFile 'T3'

"== T4 Space key (real key press) =="
Send-Key 0x20; Pump 400
Check 'T4 Space switched Bravo off'              (Get-SavedR 'Bravo').enabled $false
Check 'T4 Bravo shows Off'                       (Row 'Bravo').Text 'Off'
Check-ScreenMatchesFile 'T4'

"== T5 nothing selected =="
foreach ($it in (LV).Items) { $it.Selected = $false }; Pump
Check 'T5 Edit greyed out'                       (Btn 'btnEdit').Enabled $false
Check 'T5 Switch greyed out'                     (Btn 'btnToggle').Enabled $false
Check 'T5 Delete greyed out'                     (Btn 'btnDelete').Enabled $false
Check 'T5 Preview greyed out'                    (Btn 'btnPreview').Enabled $false
Check 'T5 Add still available'                   (Btn 'btnAdd').Enabled $true
$script:messages = @(); (Btn 'btnEdit').PerformClick(); Pump
Check 'T5 clicking greyed Edit does nothing'     $script:messages.Count 0

"== T6 real double-click opens Edit, Cancel changes nothing =="
$h6 = Get-Hash
Select-Row 'Charlie'
$fireDoubleClick = { (LV).GetType().GetMethod('OnDoubleClick', [Reflection.BindingFlags]'NonPublic,Instance').Invoke((LV), @([EventArgs]::Empty)) }
Invoke-Dialog $fireDoubleClick {
    param($dlg)
    $c = $dlg.Controls
    @{
        name  = $c['name'].Text; sched = $c['schedule'].SelectedIndex; every = $c['everyMonths'].SelectedIndex
        date  = $c['date'].Value.ToString('yyyy-MM-dd'); start = $c['start'].Value.ToString('HH:mm')
        until = $c['until'].Value.ToString('HH:mm'); hasUntil = $c['hasUntil'].Checked; repeat = $c['repeat'].SelectedIndex
        missed = $c['missed'].Checked; on = $c['enabled'].Checked
        dayVisible = $c['day0'].Visible; dateVisible = $c['date'].Visible; hint = $c['schedHint'].Text
    }
    (DlgButton $dlg 'Cancel').PerformClick()
}
$o = $script:dlgOut
Check 'T6 double-click opened Edit window'       $script:dlgSeen 'Edit reminder'
Check 'T6 name filled'                           $o.name 'Charlie'
Check 'T6 Repeats = Monthly'                     $o.sched 2
Check 'T6 every 6 months'                        $o.every 3
Check 'T6 date'                                  $o.date '2027-01-31'
Check 'T6 start time'                            $o.start '08:30'
Check 'T6 stop time ticked + value'              "$($o.hasUntil) $($o.until)" 'True 12:00'
Check 'T6 remind again 15 min'                   $o.repeat 3
Check 'T6 missed option ticked'                  $o.missed $true
Check 'T6 switched on ticked'                    $o.on $true
Check 'T6 day boxes hidden for monthly'          $o.dayVisible $false
Check 'T6 date shown for monthly'                $o.dateVisible $true
Check 'T6 summary line'                          $o.hint 'On the 31st, every 6 months, starting Jan 2027 (last day in shorter months).'
Check 'T6 Cancel changed nothing'                (Get-Hash) $h6
Check 'T6 double-click did not switch it off'    (Row 'Charlie').Text 'On'
Check-ScreenMatchesFile 'T6'

"== T7 open + Save without changes keeps the reminder identical =="
foreach ($n in 'Alpha', 'Bravo', 'Charlie', 'Delta') {
    $before = (Get-SavedR $n) | ConvertTo-Json -Compress
    Select-Row $n
    Invoke-Dialog { (Btn 'btnEdit').PerformClick() } { param($dlg) (DlgButton $dlg 'Save').PerformClick() }
    $after = (Get-SavedR $n) | ConvertTo-Json -Compress
    Check "T7 $n unchanged after Save"           $after $before
}
Check-ScreenMatchesFile 'T7'

"== T8 Edit: change Delta to a one-off in 6 months with a stop time =="
Select-Row 'Delta'
Invoke-Dialog { Send-Key 0x0D; Pump 800 } {
    param($dlg); $c = $dlg.Controls
    $c['name'].Text = 'Delta 2'
    $c['schedule'].SelectedIndex = 1
    $c['quick6 months'].PerformClick()
    $c['hasUntil'].Checked = $true
    $c['until'].Value = [datetime]::Today.AddHours(12)
    (DlgButton $dlg 'Save').PerformClick()
}
$d2 = Get-SavedR 'Delta 2'
Check 'T8 Enter key opened Edit'                 $script:dlgSeen 'Edit reminder'
Check 'T8 renamed'                               ([bool]$d2) $true
Check 'T8 now once'                              $d2.schedule 'once'
Check 'T8 date = today + 6 months'               $d2.date $todayIst.AddMonths(6).ToString('yyyy-MM-dd')
Check 'T8 stop time'                             $d2.until '12:00'
Check 'T8 same id kept'                          $d2.id 'd4'
Check 'T8 list shows Once'                       (Row 'Delta 2').SubItems[2].Text ('Once: ' + $todayIst.AddMonths(6).ToString('dd MMM yyyy'))
Check 'T8 still selected'                        (Selected-Name) 'Delta 2'
Check-ScreenMatchesFile 'T8'

"== T9 Add: every validation message, then a good save =="
$script:messages = @()
Invoke-Dialog { (Btn 'btnAdd').PerformClick() } {
    param($dlg); $c = $dlg.Controls; $save = DlgButton $dlg 'Save'; $r = @{}
    $save.PerformClick(); $r.noName = (Still-Open $dlg)
    $c['name'].Text = 'Echo test'
    for ($i = 0; $i -lt 7; $i++) { $c["day$i"].Checked = $false }
    $save.PerformClick(); $r.noDays = (Still-Open $dlg)
    $c['day1'].Checked = $true
    $c['start'].Value = [datetime]::Today.AddHours(9)
    $c['hasUntil'].Checked = $true; $c['until'].Value = [datetime]::Today.AddHours(8)
    $save.PerformClick(); $r.badStop = (Still-Open $dlg)
    $c['until'].Value = [datetime]::Today.AddHours(10)
    $c['open'].Text = 'C:\no\such\file.txt'
    $save.PerformClick(); $r.badFile = (Still-Open $dlg)
    $c['open'].Text = 'https://example.com/test'
    $save.PerformClick(); $r.closed = -not (Still-Open $dlg)
    $r
}
$o = $script:dlgOut
Check 'T9 Add window opened'                     $script:dlgSeen 'Add reminder'
Check 'T9 no name -> stays open'                 $o.noName $true
Check 'T9 no days -> stays open'                 $o.noDays $true
Check 'T9 stop before start -> stays open'       $o.badStop $true
Check 'T9 missing file -> stays open'            $o.badFile $true
Check 'T9 good save closes'                      $o.closed $true
Check 'T9 message 1'                             $script:messages[0] 'Give the reminder a name.'
Check 'T9 message 2'                             $script:messages[1] 'Tick at least one day.'
Check 'T9 message 3'                             $script:messages[2] 'The stop time must be later than the start time.'
Check 'T9 message 4'                             ($script:messages[3] -like "Can't find*") $true
$t = Get-SavedR 'Echo test'
Check 'T9 saved'                                 ([bool]$t) $true
Check 'T9 weekly Mon only'                       "$($t.schedule) $($t.days -join ',')" 'weekly Mon'
Check 'T9 times'                                 "$($t.time)-$($t.until)" '09:00-10:00'
Check 'T9 new one selected'                      (Selected-Name) 'Echo test'
Check 'T9 5 rows'                                (LV).Items.Count 5
Check-ScreenMatchesFile 'T9'

"== T10 Add a one-off in the past is refused =="
$script:messages = @(); $n10 = (Get-Saved).Count
Invoke-Dialog { (Btn 'btnAdd').PerformClick() } {
    param($dlg); $c = $dlg.Controls
    $c['name'].Text = 'Past'; $c['schedule'].SelectedIndex = 1
    $c['date'].Value = [datetime]::Today.AddDays(-3)
    (DlgButton $dlg 'Save').PerformClick(); $open = Still-Open $dlg
    (DlgButton $dlg 'Cancel').PerformClick(); $open
}
Check 'T10 past date -> stays open'              $script:dlgOut $true
Check 'T10 message'                              $script:messages[0] 'Pick today or a later date.'
Check 'T10 nothing added'                        (Get-Saved).Count $n10

"== T11 Add monthly every 3 months from 1 month ahead =="
Invoke-Dialog { (Btn 'btnAdd').PerformClick() } {
    param($dlg); $c = $dlg.Controls
    $c['name'].Text = 'Quarterly'; $c['schedule'].SelectedIndex = 2
    $vis = @($c | Where-Object { $_.Name -like 'quick*' -and $_.Visible }).Count
    $c['quick1 month'].PerformClick(); $c['everyMonths'].SelectedIndex = 2
    $hint = $c['schedHint'].Text
    (DlgButton $dlg 'Save').PerformClick(); @{ vis = $vis; hint = $hint }
}
$q = Get-SavedR 'Quarterly'
Check 'T11 6 quick buttons visible'              $script:dlgOut.vis 6
Check 'T11 monthly every 3'                      "$($q.schedule) $($q.everyMonths)" 'monthly 3'
Check 'T11 date = today + 1 month'               $q.date $todayIst.AddMonths(1).ToString('yyyy-MM-dd')
Check 'T11 summary mentions every 3 months'      ($script:dlgOut.hint -like '*every 3 months*') $true
Check-ScreenMatchesFile 'T11'

"== T12 Preview from the Add window changes nothing =="
$hs = (Get-Content $statePath -Raw -ErrorAction SilentlyContinue); $n12 = (Get-Saved).Count
Invoke-Dialog { (Btn 'btnAdd').PerformClick() } {
    param($dlg); $dlg.Controls['name'].Text = 'Preview only'
    (DlgButton $dlg 'Preview pop-up').PerformClick(); Pump 200
    $p = $script:popups['preview:']
    if (-not $p) { $p = $script:popups.Values | Where-Object { $_.Tag.preview } | Select-Object -First 1 }
    $shown = [bool]$p
    if ($p) { ($p.Controls | Where-Object { $_.Text -eq 'Done' }).PerformClick(); Pump 100 }
    (DlgButton $dlg 'Cancel').PerformClick(); $shown
}
Check 'T12 preview pop-up appeared'              $script:dlgOut $true
Check 'T12 nothing added'                        (Get-Saved).Count $n12
Check 'T12 Done on preview saved nothing'        (Get-Content $statePath -Raw -ErrorAction SilentlyContinue) $hs

"== T13 Delete: No keeps it, Yes removes it =="
Select-Row 'Echo test'
$script:nextAnswer = 'No';  (Btn 'btnDelete').PerformClick(); Pump
Check 'T13 No keeps it'                          ([bool](Get-SavedR 'Echo test')) $true
$script:nextAnswer = 'Yes'; (Btn 'btnDelete').PerformClick(); Pump
Check 'T13 Yes removes it'                       ([bool](Get-SavedR 'Echo test')) $false
Check 'T13 a row is still selected'              ((LV).SelectedItems.Count) 1
Check 'T13 buttons still usable'                 (Btn 'btnEdit').Enabled $true
Select-Row 'Quarterly'; Send-Key 0x2E; Pump 400
Check 'T13 Delete key removes it'                ([bool](Get-SavedR 'Quarterly')) $false
Check-ScreenMatchesFile 'T13'

"== T14 Pause for today =="
(Form).Controls['pause'].Checked = $true; Pump
Check 'T14 pause saved'                          (Get-S '_global')['pausedDate'] (Get-Today)
Check 'T14 Alpha shows Paused'                   (Row 'Alpha').SubItems[6].Text 'Paused'
(Form).Controls['pause'].Checked = $false; Pump
Check 'T14 resume saved'                         ([bool](Get-S '_global')['pausedDate']) $false

"== T15 Time zone =="
$tzBox = (Form).Controls['tz']
$tzBox.SelectedIndex = [array]::IndexOf($script:tzIds, 'Arab Standard Time'); Pump
Check 'T15 time zone saved'                      ((Get-Content $listPath -Raw | ConvertFrom-Json).timeZone) 'Arab Standard Time'
$tzBox.SelectedIndex = [array]::IndexOf($script:tzIds, 'India Standard Time'); Pump
Check 'T15 time zone back'                       ((Get-Content $listPath -Raw | ConvertFrom-Json).timeZone) 'India Standard Time'

"== T16 list changed outside the window (e.g. by Echo) =="
Select-Row 'Charlie'
$doc = Get-Content $listPath -Raw | ConvertFrom-Json
($doc.reminders | Where-Object { $_.id -eq 'a1' }).name = 'Alpha X'
Start-Sleep -Milliseconds 1100
Set-Content -Path $listPath -Value (ConvertTo-Json $doc -Depth 5) -Encoding UTF8
Update-List; Pump
Check 'T16 new name shown'                       ([bool](Row 'Alpha X')) $true
Check 'T16 selection kept'                       (Selected-Name) 'Charlie'
Check-ScreenMatchesFile 'T16'

"== T17 pop-up buttons =="
$alpha = Get-Reminder 'a1'
Show-Popup $alpha; $p = $script:popups['a1']; $p.Location = New-Object System.Drawing.Point(-4000, -4000); Pump
($p.Controls | Where-Object { $_.Text -eq 'Open' }).PerformClick(); Pump
Check 'T17 Open opens the link'                  ($script:opened -join ',') 'https://example.com/alpha'
Check 'T17 message changes after Open'           ($p.Controls['msg'].Text -like 'Done it?*') $true
($p.Controls | Where-Object { $_.Text -eq 'Snooze 10 min' }).PerformClick(); Pump
Check 'T17 Snooze saved'                         ([bool](Get-S 'a1')['snoozeUntil']) $true
Check 'T17 pop-up closed'                        ($script:popups.ContainsKey('a1')) $false
Show-Popup $alpha; $script:popups['a1'].Location = New-Object System.Drawing.Point(-4000, -4000); Pump
($script:popups['a1'].Controls | Where-Object { $_.Text -eq 'Done' }).PerformClick(); Pump
Check 'T17 Done saved for today'                 (Get-S 'a1')['doneDate'] (Get-Today)
Check 'T17 list shows Done'                      (Row 'Alpha X').SubItems[6].Text 'Done'

"== T18 automatic pop-up (fake clock) =="
$script:state['c3'] = @{}
$script:fake = [datetime]'2027-07-31 08:31'
function Get-Now { $script:fake }
Invoke-Check; Pump
Check 'T18 due reminder pops up by itself'       ($script:popups.ContainsKey('c3')) $true
if ($script:popups['c3']) { $script:popups['c3'].Location = New-Object System.Drawing.Point(-4000, -4000) }
Check 'T18 lastShown saved'                      ([bool](Get-S 'c3')['lastShown']) $true
$script:popups['c3'].Close(); Pump
$script:fake = [datetime]'2027-07-31 08:40'; Invoke-Check; Pump
Check 'T18 no repeat before 15 min'              ($script:popups.ContainsKey('c3')) $false
$script:fake = [datetime]'2027-07-31 08:47'; Invoke-Check; Pump
Check 'T18 repeats after 15 min'                 ($script:popups.ContainsKey('c3')) $true
if ($script:popups['c3']) { $script:popups['c3'].Close(); Pump }
$script:fake = [datetime]'2027-07-31 12:01'; Invoke-Check; Pump
Check 'T18 quiet after stop time'                ($script:popups.ContainsKey('c3')) $false
$b = Get-Reminder 'b2'; $script:fake = [datetime]'2027-01-15 10:05'; Invoke-Check; Pump
Check 'T18 switched-off reminder stays quiet'    ($script:popups.ContainsKey('b2')) $false
Remove-Item Function:\Get-Now
. ([scriptblock]::Create(($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $args[0].Name -eq 'Get-Now' }, $false) | Select-Object -First 1).Extent.Text))

"== T19 empty list =="
$script:list = @(); Update-SettingsList; Pump
Check 'T19 empty message shown'                  (LV).Controls['empty'].Visible $true
Check 'T19 Edit greyed out'                      (Btn 'btnEdit').Enabled $false
Check 'T19 Add available'                        (Btn 'btnAdd').Enabled $true

"== T20 log =="
$sw = @(Get-Content $logPath | Where-Object { $_ -match 'switched' })
Check 'T20 only the 2 deliberate switches logged' $sw.Count 2
}
catch { $script:fail++; "FAIL  crashed: $($_.Exception.Message) (line $($_.InvocationInfo.ScriptLineNumber))" }
finally {
    if ($script:dlgError) { $script:fail++; "FAIL  dialog step error: $script:dlgError" }
    if (Form) { (Form).Close() }
    foreach ($p in @($script:popups.Values)) { try { $p.Close() } catch {} }
    Pump 200
    Remove-Item $dataDir -Recurse -Force -ErrorAction SilentlyContinue
}
""
"$script:pass passed, $script:fail failed"
