param(
  [string]$UpdateFeedUrl = '',
  [string]$UpdateFeedPublicKey = '',
  [string]$GoogleDriveConfigPath = '',
  [switch]$PrivateDriveTest,
  [switch]$SmartImport,
  [switch]$AllowDisabledDrive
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
if ($SmartImport -and !$hasUpdateFeed -and (Get-Content -Raw (Join-Path $repo 'pubspec.yaml')) -notmatch '(?m)^version:\s*\d+\.\d+\.\d+-[0-9A-Za-z]') {
  throw 'Smart Import on a normal version requires the signed public update configuration.'
}
. (Join-Path $PSScriptRoot 'google-drive-release-config.ps1')
. (Join-Path $PSScriptRoot 'dev/native-command.ps1')
. (Join-Path $PSScriptRoot 'windows-crt.ps1')
$configPath = Resolve-GoogleDriveReleaseConfigPath $GoogleDriveConfigPath $repo
$config = Read-GoogleDriveReleaseConfig $configPath
if (-not $PrivateDriveTest -and -not $AllowDisabledDrive -and -not $config.GOOGLE_DRIVE_ENABLED) {
  throw 'A production build requires enabled Drive configuration. Use -AllowDisabledDrive for verification-only artifacts.'
}
$previousPrivateBuildEnvironment = $env:TODORBIT_PRIVATE_DRIVE_TEST_BUILD
$env:TODORBIT_PRIVATE_DRIVE_TEST_BUILD = if ($PrivateDriveTest) { '1' } else { $null }
Push-Location $repo
try {
  $buildArguments = @('build','windows','--release','--no-pub',"--dart-define-from-file=$configPath")
  if ($PrivateDriveTest) { $buildArguments += '--dart-define=TODORBIT_PRIVATE_DRIVE_TEST=true' }
  if ($hasUpdateFeed) {
    $buildArguments += @("--dart-define=TODORBIT_UPDATE_FEED=$UpdateFeedUrl", "--dart-define=TODORBIT_UPDATE_PUBLIC_KEY=$UpdateFeedPublicKey")
  }
  if ($SmartImport) { $buildArguments += '--dart-define=TODORBIT_SMART_IMPORT_ENABLED=true' }
  Invoke-TodorbitNative -Command flutter -ArgumentList $buildArguments -FailureMessage 'Flutter Release build failed'
  $bundle = Join-Path $repo 'build\windows\x64\runner\Release'
  Copy-TodorbitWindowsCrt $bundle
  @{
    googleDriveEnabled = $config.GOOGLE_DRIVE_ENABLED
    privateDriveTest = [bool]$PrivateDriveTest
    smartImportEnabled = [bool]$SmartImport
    clientId = $config.GOOGLE_DRIVE_CLIENT_ID
    configSha256 = (Get-FileHash -LiteralPath $configPath -Algorithm SHA256).Hash
    aotSha256 = (Get-FileHash -LiteralPath (Join-Path $bundle 'data\app.so') -Algorithm SHA256).Hash
    mainSha256 = (Get-FileHash -LiteralPath (Join-Path $bundle 'Todorbit.exe') -Algorithm SHA256).Hash
  } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $bundle 'data\todorbit-build.json') -Encoding UTF8
  Assert-GoogleDriveReleaseBundle $bundle $repo $configPath -AllowDisabledDrive:$AllowDisabledDrive
} finally {
  Pop-Location
  $env:TODORBIT_PRIVATE_DRIVE_TEST_BUILD = $previousPrivateBuildEnvironment
}
