# Zoho People check-in - one-time setup
# Asks for your Zoho API details, gets a long-lived token, and saves everything
# encrypted to your Windows account (C:\Users\<you>\.echo\zoho.json, outside OneDrive).

$ErrorActionPreference = 'Stop'
$accounts = 'https://accounts.zoho.in'
$people   = 'https://people.zoho.in'

$dir = Join-Path $env:USERPROFILE '.echo'
New-Item -ItemType Directory -Force $dir | Out-Null
$cfgPath = Join-Path $dir 'zoho.json'

function Read-Secret($prompt) {
    $s = Read-Host $prompt -AsSecureString
    [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
}
function Protect-Text($text) {
    ConvertTo-SecureString $text -AsPlainText -Force | ConvertFrom-SecureString
}

Write-Host ''
Write-Host 'Zoho People check-in setup' -ForegroundColor Cyan
Write-Host '--------------------------'
$clientId     = Read-Host 'Client ID'
$clientSecret = Read-Secret 'Client Secret (hidden)'
$email        = Read-Host 'Your Zoho work email'

Write-Host ''
Write-Host 'Now generate a code:' -ForegroundColor Yellow
Write-Host '  api-console.zoho.in > Self Client > Generate Code'
Write-Host '  Scope:       ZOHOPEOPLE.attendance.ALL'
Write-Host '  Time:        10 minutes'
Write-Host '  Description: checkin'
Write-Host ''
$code = Read-Secret 'Paste the generated code (hidden)'

$resp = Invoke-RestMethod -Method Post -Uri "$accounts/oauth/v2/token" -Body @{
    grant_type    = 'authorization_code'
    client_id     = $clientId
    client_secret = $clientSecret
    code          = $code
}
if (-not $resp.refresh_token) {
    Write-Host "Zoho did not return a token: $($resp.error)" -ForegroundColor Red
    Write-Host 'Common causes: code expired, wrong scope, or wrong Client ID/Secret. Run setup again.'
    exit 1
}

@{
    clientId     = $clientId
    email        = $email
    clientSecret = Protect-Text $clientSecret
    refreshToken = Protect-Text $resp.refresh_token
} | ConvertTo-Json | Set-Content -Encoding UTF8 $cfgPath

Write-Host ''
Write-Host "Saved (encrypted) to $cfgPath" -ForegroundColor Green

# Read-only test: today's attendance entries. Does NOT check you in.
try {
    $today = Get-Date -Format 'dd-MM-yyyy'
    $test = Invoke-RestMethod -Method Get `
        -Uri "$people/people/api/attendance/getAttendanceEntries?date=$today&emailId=$([uri]::EscapeDataString($email))" `
        -Headers @{ Authorization = "Zoho-oauthtoken $($resp.access_token)" }
    Write-Host 'Read-only test call worked. Zoho replied:' -ForegroundColor Green
    $test | ConvertTo-Json -Depth 6
} catch {
    Write-Host "Token saved, but the read-only test failed: $($_.Exception.Message)" -ForegroundColor Yellow
    Write-Host 'Copy this message to Echo (it contains no secrets).'
}
