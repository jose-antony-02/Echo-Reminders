$src = (Join-Path $PSScriptRoot '..\EchoReminders.ps1')
$ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
foreach ($fn in $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    . ([scriptblock]::Create($fn.Extent.Text))
}
$tmp = Join-Path $env:TEMP ('echo_rem_test_' + [guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory $tmp | Out-Null
$logPath = Join-Path $tmp 'log.txt'; $statePath = Join-Path $tmp 'state.json'
$script:dayNames = @('Sun','Mon','Tue','Wed','Thu','Fri','Sat')
$script:schedules = @('weekly','once','monthly','yearly'); $script:monthSteps = @(1,2,3,6); $script:repeatValues = @(0,5,10,15,30,60)
$script:cliPreview = $true; $script:settingsForm = $null; $script:tray = $null
$pass = 0; $fail = 0
function Check($label, $actual, $expected) {
    if ($actual -eq $expected) { $script:pass++; "PASS  $label" } else { $script:fail++; "FAIL  $label (got '$actual', expected '$expected')" }
}

# 1. New person: no list file -> empty list in laptop time zone
$listPath = Join-Path $tmp 'new_person.json'
$script:list = @(); $script:listStamp = $null; $script:state = @{}
Update-List
Check 'New person starts with empty list'      $script:list.Count 0
Check 'Empty list file created'                (Test-Path $listPath) $true
Check 'Default time zone = laptop zone'        $script:tz ([System.TimeZoneInfo]::Local.Id)

# 2. Save + reload round trip (incl. single-day reminder)
$script:list = @(New-Reminder -name 'Weekly update' -message 'Send it' -days @('Thu') -time '16:00' -until $null -repeat 60 -open '' -remindIfMissed $false -enabled $true)
Save-List; $script:listStamp = $null; $script:list = @(); Update-List
Check 'Round trip keeps 1 reminder'            $script:list.Count 1
Check 'Single day stays a list'                (@($script:list[0].days) -join ',') 'Thu'
Check 'Repeat kept'                            $script:list[0].repeatMinutes 60

# 3. Your real list (copy)
$listPath = Join-Path $tmp 'jose.json'
$fixture = '{ "timeZone": "India Standard Time", "reminders": [' +
  '{ "id": "zoho-checkin", "name": "Zoho check-in", "message": "m", "days": ["Sun","Mon","Tue","Wed","Thu"], "time": "09:30", "until": "14:00", "repeatMinutes": 30, "open": "", "remindIfMissed": false, "enabled": true },' +
  '{ "id": "zoho-checkout", "name": "Zoho check-out", "message": "m", "days": ["Sun","Mon","Tue","Wed","Thu"], "time": "21:00", "until": "23:59", "repeatMinutes": 15, "open": "", "remindIfMissed": true, "enabled": true } ] }'
Set-Content -Path $listPath -Value $fixture -Encoding UTF8
$script:list = @(); $script:listStamp = $null; $script:state = @{}
Update-List
Check 'Your list loads 2 reminders'            $script:list.Count 2
Check 'Your time zone'                         $script:tz 'India Standard Time'

# Labels
Check 'Days label Sun-Thu'                     (Format-Days @('Sun','Mon','Tue','Wed','Thu')) 'Sun to Thu'
Check 'Days label every day'                   (Format-Days $script:dayNames) 'Every day'
Check 'Days label Mon, Wed'                    (Format-Days @('Wed','Mon')) 'Mon, Wed'

# 4. Scheduling with a fake clock
$script:fake = $null
function Get-Now { $script:fake }
$ci = Get-Reminder 'zoho-checkin'; $co = Get-Reminder 'zoho-checkout'

$script:fake = [datetime]'2026-12-06 09:00'; Check 'Sun 09:00 check-in not yet'      (Test-Due $ci) $false
Check 'Sun 09:00 status Later today'           (Get-TodayStatus $ci) 'Later today'
$script:fake = [datetime]'2026-12-06 09:30'; Check 'Sun 09:30 check-in due'          (Test-Due $ci) $true
(Get-S 'zoho-checkin')['lastShown'] = $script:fake.ToString('s')
Check 'Sun 09:30 status Pending'               (Get-TodayStatus $ci) 'Pending'
$script:fake = [datetime]'2026-12-06 09:45'; Check 'Sun 09:45 no repeat yet'         (Test-Due $ci) $false
$script:fake = [datetime]'2026-12-06 10:00'; Check 'Sun 10:00 repeats after 30 min'  (Test-Due $ci) $true
(Get-S 'zoho-checkin')['snoozeUntil'] = $script:fake.AddMinutes(10).ToString('s')
(Get-S 'zoho-checkin')['lastShown'] = $script:fake.ToString('s')
$script:fake = [datetime]'2026-12-06 10:05'; Check 'Sun 10:05 snoozed'               (Test-Due $ci) $false
Check 'Sun 10:05 status Snoozed'               (Get-TodayStatus $ci) 'Snoozed'
(Get-S 'zoho-checkin')['doneDate'] = '2026-12-06'
$script:fake = [datetime]'2026-12-06 11:00'; Check 'Sun 11:00 done -> quiet'         (Test-Due $ci) $false
Check 'Sun 11:00 status Done'                  (Get-TodayStatus $ci) 'Done'
$script:fake = [datetime]'2026-12-06 21:00'; Check 'Sun 21:00 check-out due'         (Test-Due $co) $true
(Get-S 'zoho-checkout')['lastShown'] = $script:fake.ToString('s')
$script:fake = [datetime]'2026-12-06 21:10'; Check 'Sun 21:10 no repeat yet'         (Test-Due $co) $false
$script:fake = [datetime]'2026-12-06 21:15'; Check 'Sun 21:15 repeats after 15 min' (Test-Due $co) $true
Check 'Same day: no missed note yet'           @(Get-MissedNotes).Count 0

# Mon: check-out never marked done on Sunday
$script:fake = [datetime]'2026-12-07 09:30'; Check 'Mon 09:30 check-in due again'    (Test-Due $ci) $true
$notes = @(Get-MissedNotes)
Check 'Mon: 1 missed note'                     $notes.Count 1
"      note: $($notes[0].text)"
(Get-S $notes[0].id)['missedNoted'] = $notes[0].day
Check 'Missed note shown only once'            @(Get-MissedNotes).Count 0
$script:fake = [datetime]'2026-12-07 14:30'; Check 'Mon 14:30 past stop time'        (Test-Due $ci) $false
Check 'Mon 14:30 status Missed'                (Get-TodayStatus $ci) 'Missed'

# Off days, switched off, paused
$script:fake = [datetime]'2026-12-11 10:00'; Check 'Fri 10:00 off'                   (Test-Due $ci) $false
Check 'Fri status shows next work day'         (Get-TodayStatus $ci) 'Next: Sun 13 Dec'
$script:fake = [datetime]'2026-12-08 10:00'
$ci.enabled = $false;                        Check 'Switched off -> not due'         (Test-Due $ci) $false
Check 'Switched off status'                    (Get-TodayStatus $ci) 'Off'
$ci.enabled = $true
(Get-S '_global')['pausedDate'] = '2026-12-08'; Check 'Paused status'                (Get-TodayStatus $ci) 'Paused'

(Get-S '_global')['pausedDate'] = $null

# 5. New schedule types
$script:dayNames = @('Sun','Mon','Tue','Wed','Thu','Fri','Sat')
Check 'Old reminder without schedule = weekly'   $ci.schedule 'weekly'
Check 'Weekly label unchanged'                   (Format-Schedule $ci) 'Sun to Thu'

# Once: 15 Jan 2027 at 10:00
$once = New-Reminder -name 'Renew passport' -schedule 'once' -date '2027-01-15' -days @('Sun') -time '10:00' -repeat 30 -enabled $true
$script:list += $once
Check 'Once ignores weekdays'                    @($once.days).Count 0
Check 'Once label'                               (Format-Schedule $once) 'Once: 15 Jan 2027'
$script:fake = [datetime]'2026-12-20 10:00'; Check 'Once: not before its date'      (Test-Due $once) $false
Check 'Once: status shows next date'             (Get-TodayStatus $once) 'Next: 15 Jan 2027'
$script:fake = [datetime]'2027-01-15 09:59'; Check 'Once: 09:59 on the day, not yet'  (Test-Due $once) $false
$script:fake = [datetime]'2027-01-15 10:00'; Check 'Once: due on the day'            (Test-Due $once) $true
# laptop was off on the 15th -> catches up next day
$script:fake = [datetime]'2027-01-16 10:30'; Check 'Once: missed -> catches up next day' (Test-Due $once) $true
(Get-S $once.id)['doneDate'] = '2027-01-16'
Check 'Once: completed after Done'               (Test-Completed $once) $true
Check 'Once: status Completed'                   (Get-TodayStatus $once) 'Completed'
$script:fake = [datetime]'2027-01-20 10:30'; Check 'Once: never again after Done'     (Test-Due $once) $false

# Monthly: from 31 Jan 2027, every month at 09:00
$mon = New-Reminder -name 'Expenses' -schedule 'monthly' -date '2027-01-31' -everyMonths 1 -time '09:00' -enabled $true
Check 'Monthly label'                            (Format-Schedule $mon) 'Monthly: 31st'
Check 'Monthly: 31 Jan'                          (Test-ScheduledOn $mon ([datetime]'2027-01-31')) $true
Check 'Monthly: 28 Feb (short month)'            (Test-ScheduledOn $mon ([datetime]'2027-02-28')) $true
Check 'Monthly: not 27 Feb'                      (Test-ScheduledOn $mon ([datetime]'2027-02-27')) $false
Check 'Monthly: 30 Apr (30-day month)'           (Test-ScheduledOn $mon ([datetime]'2027-04-30')) $true
Check 'Monthly: not before start (31 Dec 2026)'  (Test-ScheduledOn $mon ([datetime]'2026-12-31')) $false
$script:fake = [datetime]'2027-02-10 12:00'; Check 'Monthly: next date'               (Get-TodayStatus $mon) 'Next: Sun 28 Feb'

# Every 6 months from 5 Jun 2027
$six = New-Reminder -name 'Car service' -schedule 'monthly' -date '2027-06-05' -everyMonths 6 -time '09:00' -enabled $true
Check 'Every 6 months label'                     (Format-Schedule $six) 'Every 6 months: 5th'
Check '6-monthly: 5 Jun 2027'                    (Test-ScheduledOn $six ([datetime]'2027-06-05')) $true
Check '6-monthly: not 5 Jul 2027'                (Test-ScheduledOn $six ([datetime]'2027-07-05')) $false
Check '6-monthly: 5 Dec 2027'                    (Test-ScheduledOn $six ([datetime]'2027-12-05')) $true
Check '6-monthly: 5 Jun 2028'                    (Test-ScheduledOn $six ([datetime]'2028-06-05')) $true

# Yearly: 29 Feb 2028
$yr = New-Reminder -name 'Leap' -schedule 'yearly' -date '2028-02-29' -time '09:00' -enabled $true
Check 'Yearly label'                             (Format-Schedule $yr) 'Yearly: 29 Feb'
Check 'Yearly: 29 Feb 2028'                      (Test-ScheduledOn $yr ([datetime]'2028-02-29')) $true
Check 'Yearly: 28 Feb 2029 (no 29th)'            (Test-ScheduledOn $yr ([datetime]'2029-02-28')) $true
Check 'Yearly: not before start'                 (Test-ScheduledOn $yr ([datetime]'2027-02-28')) $false
$lic = New-Reminder -name 'IDQ licence' -schedule 'yearly' -date '2027-05-03' -time '09:00' -enabled $true
Check 'Yearly: 3 May 2028'                       (Test-ScheduledOn $lic ([datetime]'2028-05-03')) $true

# Save/load keeps the new fields
$script:list = @($once, $mon, $six, $yr)
Save-List; $script:listStamp = $null; $script:list = @(); Update-List
$m2 = $script:list | Where-Object { $_.name -eq 'Car service' }
Check 'Round trip: schedule'                     $m2.schedule 'monthly'
Check 'Round trip: every 6 months'               $m2.everyMonths 6
Check 'Round trip: date'                         $m2.date '2027-06-05'

Remove-Item $tmp -Recurse -Force
""
"$pass passed, $fail failed"
