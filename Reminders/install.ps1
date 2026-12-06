# Echo Reminders - install (start at login + Start menu entry), or remove with -Uninstall
param([switch]$Uninstall)

$here      = Split-Path -Parent $MyInvocation.MyCommand.Path
$app       = Join-Path $here 'EchoReminders.ps1'
$startup   = Join-Path ([Environment]::GetFolderPath('Startup'))  'Echo Reminders.lnk'
$startMenu = Join-Path ([Environment]::GetFolderPath('Programs')) 'Echo Reminders.lnk'
$ps        = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$baseArgs  = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$app`""

# Stop any copy that is already running
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*EchoReminders.ps1*' -and $_.CommandLine -notlike '*-Preview*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

if ($Uninstall) {
    foreach ($l in $startup, $startMenu) { if (Test-Path $l) { Remove-Item $l -Force } }
    Write-Host 'Echo Reminders stopped and removed from startup and the Start menu.' -ForegroundColor Yellow
    Write-Host "Your reminders are kept in $env:LOCALAPPDATA\EchoReminders (delete that folder to remove them too)."
    return
}

# Files from a downloaded zip carry Windows' "came from the internet" mark; clear it
Get-ChildItem -Path $here -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

# The bell icon for the shortcuts (drawn by the app itself, saved next to your reminders)
$icon = Join-Path $env:LOCALAPPDATA 'EchoReminders\EchoReminders.ico'
& $ps -NoProfile -ExecutionPolicy Bypass -File $app -MakeIcon
$iconLocation = if (Test-Path $icon) { "$icon,0" } else { "$env:WINDIR\System32\imageres.dll,76" }

function New-Shortcut($path, $arguments) {
    $ws = New-Object -ComObject WScript.Shell
    $s = $ws.CreateShortcut($path)
    $s.TargetPath       = $ps
    $s.Arguments        = $arguments
    $s.WorkingDirectory = $here
    $s.WindowStyle      = 7
    $s.IconLocation     = $iconLocation
    $s.Description      = 'Echo Reminders'
    $s.Save()
}
New-Shortcut $startup   $baseArgs
New-Shortcut $startMenu "$baseArgs -Settings"

Start-Process -FilePath $ps -ArgumentList "$baseArgs -Settings" -WindowStyle Hidden
Write-Host 'Echo Reminders is installed and running.' -ForegroundColor Green
Write-Host ' - The settings window opens now.'
Write-Host ' - Later: double-click the orange bell icon near the clock, or search "Echo Reminders" in the Start menu.'
Write-Host ' - It starts by itself every time you log in.'
