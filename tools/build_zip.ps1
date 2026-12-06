# Builds download\EchoReminders.zip - the file people download to install Echo Reminders.
# Run it after every change to the app, then commit the new zip:
#   powershell -ExecutionPolicy Bypass -File tools\build_zip.ps1
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root   = Resolve-Path (Join-Path $PSScriptRoot '..')
$app    = Join-Path $root 'Reminders'
$outDir = Join-Path $root 'download'
$zip    = Join-Path $outDir 'EchoReminders.zip'
$folder = 'Echo Reminders'   # the folder people get when they unzip

$howTo = @'
Echo Reminders - how to install
===============================

1. Double-click Install.cmd.
   If Windows asks whether to run it, choose Run (or "More info" then "Run anyway").

2. The Echo Reminders window opens. Click "Add reminder" to create your first reminder.

3. That's it. The program is copied into your own app folder, so you can delete this folder and the zip.

Later
-----
- Open the window: double-click the orange bell icon near the clock, or search "Echo Reminders" in the Start menu.
  If you can't see it, click the small arrow (^) next to the clock; you can drag the bell out next to the clock.
- Update to a newer version: download the new zip, unzip it and double-click Install.cmd. Your reminders are kept.
- Remove it: Start menu > "Uninstall Echo Reminders" (or double-click Uninstall.cmd here).

Your reminders are kept on your own laptop, in %LOCALAPPDATA%\EchoReminders. Nothing is sent anywhere.
'@

$files = [ordered]@{
    'Install.cmd'         = Join-Path $app 'Install.cmd'
    'Uninstall.cmd'       = Join-Path $app 'Uninstall.cmd'
    'EchoReminders.ps1'   = Join-Path $app 'EchoReminders.ps1'
    'install.ps1'         = Join-Path $app 'install.ps1'
}

New-Item -ItemType Directory -Force $outDir | Out-Null
if (Test-Path $zip) { Remove-Item $zip -Force }

$fs = [System.IO.File]::Open($zip, 'CreateNew')
$archive = New-Object System.IO.Compression.ZipArchive($fs, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($name in $files.Keys) {
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $files[$name], "$folder/$name")
    }
    $entry = $archive.CreateEntry("$folder/How to install.txt")
    $w = New-Object System.IO.StreamWriter($entry.Open(), (New-Object System.Text.UTF8Encoding($false)))
    $w.Write(($howTo -replace "`r?`n", "`r`n")); $w.Dispose()
} finally {
    $archive.Dispose(); $fs.Dispose()
}

# Check what was built
$check = [System.IO.Compression.ZipFile]::OpenRead($zip)
try {
    $names = @($check.Entries | ForEach-Object { $_.FullName })
    $expected = @($files.Keys | ForEach-Object { "$folder/$_" }) + "$folder/How to install.txt"
    $missing = @($expected | Where-Object { $names -notcontains $_ })
    if ($missing.Count) { throw "Zip is missing: $($missing -join ', ')" }
    foreach ($e in $check.Entries) { "  {0,-40} {1,7} bytes" -f $e.FullName, $e.Length }
} finally { $check.Dispose() }
"Built $zip ($([math]::Round((Get-Item $zip).Length / 1KB, 1)) KB)"
