param(
  [string]$UpdateFeedUrl = '',
  [string]$UpdateFeedPublicKey = '',
  [ValidateSet('Debug','Profile','Release')][string]$Mode = 'Debug',
  [string]$JavaHome = $env:JAVA_HOME,
  [string]$AndroidSdk = $env:ANDROID_HOME,
  [string]$GradleUserHome = $env:GRADLE_USER_HOME,
  [switch]$Bundle,
  [switch]$SplitPerAbi,
  [switch]$GoogleDrive,
  [switch]$DisableGoogleDrive,
  [switch]$NoPub,
  [switch]$SmartImport,
  [ValidateSet('github','play')][string]$Distribution = 'github',
  [int]$BuildNumber = 0
)
$ErrorActionPreference = 'Stop'
$hasUpdateFeed = [bool]($UpdateFeedUrl -or $UpdateFeedPublicKey)
if ($hasUpdateFeed) {
  $uri = [Uri]$UpdateFeedUrl
  if (-not $uri.IsAbsoluteUri -or $uri.Scheme -ne 'https' -or $uri.UserInfo -or $uri.Fragment -or
      [Convert]::FromBase64String($UpdateFeedPublicKey).Length -ne 32) {
    throw 'A public feed requires HTTPS and a Base64 Ed25519 public key.'
  }
}
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $PSScriptRoot 'dev/native-command.ps1')
if ($SmartImport -and !($hasUpdateFeed -and $Distribution -eq 'github' -and $Mode -eq 'Release') -and (Get-Content -Raw (Join-Path $repo 'pubspec.yaml')) -notmatch '(?m)^version:\s*\d+\.\d+\.\d+-[0-9A-Za-z]') {
  throw 'Smart Import on a normal version requires the signed public update configuration.'
}
if ($Mode -eq 'Release' -and $NoPub) {
  throw 'Release builds must regenerate mode-specific Flutter plugin tooling. Omit -NoPub; stale debug registrants can include development-only plugins.'
}
if ($AndroidSdk) {
  if (!(Test-Path -LiteralPath (Join-Path $AndroidSdk 'platforms/android-36/android.jar'))) { throw 'AndroidSdk must contain API 36.' }
  $env:ANDROID_HOME = (Resolve-Path -LiteralPath $AndroidSdk).Path
  $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
}
if ($GradleUserHome) {
  New-Item -ItemType Directory -Force -Path $GradleUserHome | Out-Null
  $env:GRADLE_USER_HOME = (Resolve-Path -LiteralPath $GradleUserHome).Path
}
if ($JavaHome) {
  if (!(Test-Path -LiteralPath (Join-Path $JavaHome 'bin/java.exe'))) { throw 'JavaHome must contain JDK 17 or newer (JDK 21 recommended).' }
  $env:JAVA_HOME = $JavaHome
  $env:PATH = "$(Join-Path $JavaHome 'bin');$env:PATH"
}
if ($Mode -eq 'Release' -and !(Test-Path -LiteralPath (Join-Path $repo 'android/key.properties'))) {
  throw 'Release signing requires android/key.properties and a durable keystore outside Git. Debug builds are for development only.'
}
Push-Location $repo
try {
  $kind = if ($Bundle) { 'appbundle' } else { 'apk' }
  if ($Bundle -and $SplitPerAbi) { throw 'SplitPerAbi applies only to APK builds.' }
  $arguments = @('build',$kind,"--$($Mode.ToLowerInvariant())")
  if ($NoPub) { $arguments += '--no-pub' }
  if ($hasUpdateFeed) {
    $arguments += @("--dart-define=TODORBIT_UPDATE_FEED=$UpdateFeedUrl", "--dart-define=TODORBIT_UPDATE_PUBLIC_KEY=$UpdateFeedPublicKey")
  }
  if ($SmartImport) { $arguments += '--dart-define=TODORBIT_SMART_IMPORT_ENABLED=true' }
  $arguments += @('--flavor', $Distribution)
  $arguments += @('--target-platform','android-arm64,android-x64')
  if ($SplitPerAbi) { $arguments += '--split-per-abi' }
  if ($GoogleDrive) { $arguments += '--dart-define=GOOGLE_DRIVE_ANDROID_ENABLED=true' }
  if ($DisableGoogleDrive) { $arguments += '--dart-define=GOOGLE_DRIVE_ANDROID_ENABLED=false' }
  if ($BuildNumber -gt 0) { $arguments += @('--build-number', "$BuildNumber") }
  Invoke-TodorbitNative -Command flutter -ArgumentList $arguments -FailureMessage 'Android build failed'
  $artifact = if ($Bundle) { "build/app/outputs/bundle/$Distribution$Mode/app-$Distribution-$($Mode.ToLowerInvariant()).aab" }
    else { "build/app/outputs/flutter-apk/app-$Distribution-$($Mode.ToLowerInvariant()).apk" }
  & python (Join-Path $PSScriptRoot 'verify-android-artifact.py') $artifact
  if ($LASTEXITCODE -ne 0) { throw 'Android native alignment validation failed.' }
  if ($SplitPerAbi) {
    foreach ($abi in @('arm64-v8a','x86_64')) {
      $split = "build/app/outputs/flutter-apk/app-$abi-$Distribution-$($Mode.ToLowerInvariant()).apk"
      & python (Join-Path $PSScriptRoot 'verify-android-artifact.py') $split
      if ($LASTEXITCODE -ne 0) { throw "Android $abi native alignment validation failed." }
    }
  }
} finally { Pop-Location }
