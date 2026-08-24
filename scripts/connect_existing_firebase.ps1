# Connect Flutter app to EXISTING Firebase project (does NOT create a new project).
# Answers "n" when asked to create something new.

$ErrorActionPreference = 'Continue'
$env:Path = "$env:APPDATA\npm;$env:LOCALAPPDATA\Pub\Cache\bin;$env:Path"
Set-Location 'd:\projects\MASTER_PROJ\flutter_starter_kit'

Write-Host ''
Write-Host '========================================' -ForegroundColor Cyan
Write-Host ' 1) Firebase LOGIN (browser khulega)' -ForegroundColor Cyan
Write-Host '    Allow / Yes dabana browser mein' -ForegroundColor Yellow
Write-Host '========================================' -ForegroundColor Cyan
firebase login
if ($LASTEXITCODE -ne 0) {
  Write-Host 'Login fail hua. Is window ko band mat karo — dubara try: firebase login' -ForegroundColor Red
  exit 1
}

Write-Host ''
Write-Host 'Logged-in projects:' -ForegroundColor Green
firebase projects:list

Write-Host ''
Write-Host '========================================' -ForegroundColor Cyan
Write-Host ' 2) FlutterFire configure' -ForegroundColor Cyan
Write-Host '    Project: flutter_starter_kit (EXISTING)' -ForegroundColor Green
Write-Host '    Create new? -> n (auto)' -ForegroundColor Yellow
Write-Host '========================================' -ForegroundColor Cyan

# Pipe "n" for any "create new?" prompts so existing project/apps are preferred.
$nAnswers = ("n`n" * 20)
$nAnswers | flutterfire configure `
  --project=flutter_starter_kit `
  --platforms=android,ios,web `
  --android-package-name=com.example.flutter_starter_kit `
  --ios-bundle-id=com.example.flutterStarterKit `
  --overwrite-firebase-options

Write-Host ''
if (Test-Path 'lib\firebase_options.dart') {
  Write-Host 'Done. Check lib/firebase_options.dart (REPLACE_ME nahi hona chahiye).' -ForegroundColor Green
} else {
  Write-Host 'firebase_options.dart missing — configure fail hua ho sakta hai.' -ForegroundColor Red
}

Write-Host ''
Write-Host 'Window band karne se pehle output padh lo. Enter dabao to exit...' -ForegroundColor Yellow
Read-Host
