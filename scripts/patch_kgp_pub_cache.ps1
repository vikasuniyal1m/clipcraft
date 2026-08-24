# Soft-patch Flutter plugins in the PUB CACHE so they do not apply legacy KGP
# on AGP 9+. Does NOT copy plugins into this repo (keeps project size small).
#
# Run after every `flutter pub get` / `flutter pub upgrade` if builds fail with:
#   The 'org.jetbrains.kotlin.android' plugin is no longer required...
#
#   powershell -ExecutionPolicy Bypass -File scripts/patch_kgp_pub_cache.ps1

$ErrorActionPreference = "Stop"
$cache = Join-Path $env:LOCALAPPDATA "Pub\Cache\hosted\pub.dev"
if (-not (Test-Path $cache)) { Write-Error "Pub cache not found: $cache" }

$marker = "CLIPKIT_KGP_PATCHED"
$groovySnippet = @"
// $marker — skip legacy KGP on AGP 9+ (Built-in Kotlin)
def _clipkitAgpMajor = com.android.Version.ANDROID_GRADLE_PLUGIN_VERSION.tokenize('.')[0] as int
if (_clipkitAgpMajor < 9) {
    apply plugin: "kotlin-android"
}
"@.TrimEnd()

$ktsSnippet = @"
// $marker — skip legacy KGP on AGP 9+ (Built-in Kotlin)
val _clipkitAgpMajor = com.android.Version.ANDROID_GRADLE_PLUGIN_VERSION.substringBefore(".").toInt()
if (_clipkitAgpMajor < 9) {
    apply(plugin = "org.jetbrains.kotlin.android")
}
"@.TrimEnd()

function Patch-File([string]$path, [string]$snippet, [string]$pattern) {
  $text = Get-Content -Raw $path
  if ($text -match [regex]::Escape($marker)) {
    Write-Host "  ok  $(Split-Path (Split-Path $path -Parent) -Parent | Split-Path -Leaf)"
    return
  }
  if ($text -notmatch $pattern) { return }

  $patched = [regex]::Replace($text, $pattern, $snippet)
  if ($patched -eq $text) {
    Write-Host "  skip $path"
    return
  }
  Set-Content -Path $path -Value $patched -NoNewline
  Write-Host "  patched $(Split-Path (Split-Path $path -Parent) -Parent | Split-Path -Leaf)"
}

function Strip-KotlinOptions([string]$path) {
  $text = Get-Content -Raw $path
  if ($text -notmatch 'kotlinOptions\s*\{') { return }
  $patched = [regex]::Replace(
    $text,
    '(?ms)^\s*kotlinOptions\s*\{.*?^\s*\}\s*\r?\n',
    "    // CLIPKIT_KGP_PATCHED: kotlinOptions removed (AGP 9 Built-in Kotlin)`r`n"
  )
  if ($patched -eq $text) { return }
  Set-Content -Path $path -Value $patched -NoNewline
  Write-Host "  kotlinOptions stripped $(Split-Path (Split-Path $path -Parent) -Parent | Split-Path -Leaf)"
}

Write-Host "Scanning pub-cache (not project): $cache"
Get-ChildItem $cache -Directory | ForEach-Object {
  $gradle = Join-Path $_.FullName "android\build.gradle"
  $gradleKts = Join-Path $_.FullName "android\build.gradle.kts"
  if (Test-Path $gradle) {
    Patch-File $gradle $groovySnippet 'apply plugin:\s*["'']kotlin-android["'']'
    Strip-KotlinOptions $gradle
  }
  if (Test-Path $gradleKts) {
    Patch-File $gradleKts $ktsSnippet 'id\(["'']org\.jetbrains\.kotlin\.android["'']\)'
    $text = Get-Content -Raw $gradleKts
    if ($text -notmatch [regex]::Escape($marker)) {
      Patch-File $gradleKts $ktsSnippet 'apply\(plugin\s*=\s*["'']org\.jetbrains\.kotlin\.android["'']\)'
    }
  }
}
Write-Host "Done."
