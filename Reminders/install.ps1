# Echo Reminders - install, update or uninstall.
#
# Install / update: copies the program into your own app folder (%LOCALAPPDATA%\EchoReminders\app)
# and runs it from there, so the downloaded folder can be moved, renamed or deleted afterwards.
# Adds it to startup and the Start menu (plus an "Uninstall Echo Reminders" entry).
#
# -Uninstall : stops it and removes the program and shortcuts. Your reminders are kept.
# -Wait      : waits for Enter before closing (used by the Start menu uninstall entry).
param([switch]$Uninstall, [switch]$Wait)

$here      = Split-Path -Parent $MyInvocation.MyCommand.Path
$dataDir   = Join-Path $env:LOCALAPPDATA 'EchoReminders'
$appDir    = Join-Path $dataDir 'app'
$app       = Join-Path $appDir 'EchoReminders.ps1'
$programs  = [Environment]::GetFolderPath('Programs')
$startup   = Join-Path ([Environment]::GetFolderPath('Startup')) 'Echo Reminders.lnk'
$startMenu = Join-Path $programs 'Echo Reminders.lnk'
$uninstLnk = Join-Path $programs 'Uninstall Echo Reminders.lnk'
$ps        = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$baseArgs  = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$app`""

function Wait-Close { if ($Wait) { Write-Host ''; Read-Host 'Press Enter to close' | Out-Null } }

# Stop any copy that is already running (from this or any older location)
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*EchoReminders.ps1*' -and $_.CommandLine -notlike '*-Preview*' -and $_.CommandLine -notlike '*-MakeIcon*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 500

if ($Uninstall) {
    foreach ($l in $startup, $startMenu, $uninstLnk) { if (Test-Path $l) { Remove-Item $l -Force } }
    Set-Location $env:LOCALAPPDATA   # never stand inside the folder being removed
    if (Test-Path $appDir) { Remove-Item $appDir -Recurse -Force -ErrorAction SilentlyContinue }
    $ico = Join-Path $dataDir 'EchoReminders.ico'
    if (Test-Path $ico) { Remove-Item $ico -Force -ErrorAction SilentlyContinue }
    Write-Host 'Echo Reminders is stopped and removed from your laptop.' -ForegroundColor Yellow
    Write-Host "Your reminders are kept in $dataDir (delete that folder to remove them too)."
    Wait-Close
    return
}

# Copy the program into the app folder (skipped if we are already running from it)
New-Item -ItemType Directory -Force $appDir | Out-Null
if ((Resolve-Path $here).Path -ne (Resolve-Path $appDir).Path) {
    foreach ($f in 'EchoReminders.ps1', 'install.ps1') {
        $src = Join-Path $here $f
        if (-not (Test-Path $src)) { Write-Host "Can't find $src" -ForegroundColor Red; Wait-Close; exit 1 }
        Copy-Item $src (Join-Path $appDir $f) -Force
    }
}
# Files from a downloaded zip carry Windows' "came from the internet" mark; clear it
Get-ChildItem -Path $appDir -File | Unblock-File -ErrorAction SilentlyContinue

# The bell icon for the shortcuts (drawn by the app itself)
$icon = Join-Path $dataDir 'EchoReminders.ico'
& $ps -NoProfile -ExecutionPolicy Bypass -File $app -MakeIcon
$iconLocation = if (Test-Path $icon) { "$icon,0" } else { "$env:WINDIR\System32\imageres.dll,76" }

function New-Shortcut($path, $arguments, $description, [int]$windowStyle = 7) {
    $ws = New-Object -ComObject WScript.Shell
    $s = $ws.CreateShortcut($path)
    $s.TargetPath       = $ps
    $s.Arguments        = $arguments
    $s.WorkingDirectory = $dataDir
    $s.WindowStyle      = $windowStyle
    $s.IconLocation     = $iconLocation
    $s.Description      = $description
    $s.Save()
}
New-Shortcut $startup   $baseArgs 'Echo Reminders'
New-Shortcut $startMenu "$baseArgs -Settings" 'Echo Reminders'
New-Shortcut $uninstLnk "-NoProfile -ExecutionPolicy Bypass -File `"$(Join-Path $appDir 'install.ps1')`" -Uninstall -Wait" 'Remove Echo Reminders' 1

Start-Process -FilePath $ps -ArgumentList "$baseArgs -Settings" -WindowStyle Hidden
Write-Host 'Echo Reminders is installed and running.' -ForegroundColor Green
Write-Host ' - The settings window opens now.'
Write-Host ' - Later: double-click the orange bell icon near the clock, or search "Echo Reminders" in the Start menu.'
Write-Host ' - It starts by itself every time you log in.'
Write-Host " - The program now runs from $appDir, so you can move or delete the downloaded folder."
Wait-Close
