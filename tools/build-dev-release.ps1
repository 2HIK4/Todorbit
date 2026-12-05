param(
  [Parameter(Mandatory)][ValidateSet('Windows','Android')][string]$Platform,
  [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+-dev\.\d+$')][string]$Version,
  [Parameter(Mandatory)][ValidateRange(1,65535)][int]$Build,
  [Parameter(Mandatory)][string]$UpdateFeed,
  [Parameter(Mandatory)][string]$UpdatePublicKey,
  [Parameter(Mandatory)][string]$OutputDirectory,
  [string]$Compiler = '',
  [string]$AndroidSigningProperties = '',
  [string]$AndroidSdk = $env:ANDROID_HOME,
  [string]$JavaHome = $env:JAVA_HOME,
  [switch]$SmartImport
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $PSScriptRoot 'dev/native-command.ps1')
if ([Convert]::FromBase64String($UpdatePublicKey).Length -ne 32) {
  throw 'Use the raw 32-byte Ed25519 public key, encoded as Base64.'
}
$feed = [Uri]$UpdateFeed
if (-not $feed.IsAbsoluteUri -or $feed.UserInfo -or $feed.Fragment -or (
    $feed.Scheme -ne 'https' -and ($feed.Scheme -ne 'http' -or $feed.Host -ne '127.0.0.1'))) {
  throw 'Use an HTTPS feed or a local feed on numeric loopback.'
}
$destination = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $destination) { throw 'Choose a fresh artifact directory.' }
$previousDev = $env:TODORBIT_DEV_BUILD
$previousKeys = $env:TODORBIT_DEV_SIGNING_PROPERTIES
$arguments = @('--release', "--build-name=$Version", "--build-number=$Build",
  "--dart-define=TODORBIT_UPDATE_FEED=$UpdateFeed",
  "--dart-define=TODORBIT_UPDATE_PUBLIC_KEY=$UpdatePublicKey")
if ($SmartImport) { $arguments += '--dart-define=TODORBIT_SMART_IMPORT_ENABLED=true' }

Push-Location $repo
try {
  $commit = (& git rev-parse HEAD).Trim()
  if ($LASTEXITCODE -ne 0) { throw 'Could not identify source commit.' }
  $dirty = @(git status --short).Count -gt 0
  if ($Platform -eq 'Windows') {
    . (Join-Path $PSScriptRoot 'windows-crt.ps1')
    if (-not $Compiler) {
      $Compiler = (Get-Command ISCC.exe -ErrorAction Stop).Source
    }
    if ((& $Compiler --version | Select-Object -First 1) -notmatch '^7\.') {
      throw 'Use an Inno Setup 7 compiler.'
    }
    $env:TODORBIT_DEV_BUILD = '1'
    Invoke-TodorbitNative -Command flutter -ArgumentList (
      @('build', 'windows', '--dart-define=TODORBIT_DEV_BUILD=true') + $arguments
    ) -FailureMessage 'Todorbit Dev Windows Release build failed'
    $bundle = Join-Path $repo 'build/windows/x64/runner/Release'
    $exe = Get-Item -LiteralPath (Join-Path $bundle 'TodorbitDev.exe')
    if ($exe.VersionInfo.ProductName -cne 'Todorbit Dev' -or
        $exe.VersionInfo.ProductVersion -notin @($Version, "$Version+$Build") -or
        $exe.VersionInfo.FilePrivatePart -ne $Build) {
      throw 'Dev Windows executable identity or version differs from the requested build.'
    }
    foreach ($forbidden in @('Todorbit.exe', 'TodorbitWidget.exe')) {
      if (Test-Path -LiteralPath (Join-Path $bundle $forbidden)) {
        throw 'The build tree contains public binaries. Build Dev from a dedicated worktree.'
      }
    }
    Copy-TodorbitWindowsCrt $bundle
    Assert-TodorbitWindowsCrtBundle $bundle
    $files = Get-ChildItem -LiteralPath $bundle -Recurse -File
    if ($files | Where-Object { $_.Name -match '(?i)\.(sqlite|db)(-(wal|shm))?$|\.log$|\.(pfx|p12|pem|key)$' }) {
      throw 'The Dev bundle contains a database, log, or signing material.'
    }
    $null = New-Item -ItemType Directory -Path $destination
    $base = ($Version -split '-', 2)[0]
    $compilerArgs = @('/DDevDistribution', "/DAppVersion=$Version", "/DAppNumericVersion=$base.$Build",
       "/DBundleDir=$bundle", "/O$destination", (Join-Path $repo 'installer/life_manager.iss'))
    & $Compiler @compilerArgs
    if ($LASTEXITCODE -ne 0) { throw 'Dev installer compilation failed.' }
    $stageRoot = Join-Path $destination 'portable-stage'
    $stage = Join-Path $stageRoot 'Todorbit Dev'
    try {
      $null = New-Item -ItemType Directory -Path $stage
      Get-ChildItem -LiteralPath $bundle | Where-Object { $_.Extension -notin '.pdb', '.ilk' } |
          Copy-Item -Destination $stage -Recurse
      foreach ($name in @('LICENSE', 'THIRD_PARTY_NOTICES.md', 'third_party')) {
        Copy-Item -LiteralPath (Join-Path $repo $name) -Destination $stage -Recurse
      }
      Set-Content -LiteralPath (Join-Path $stage 'PORTABLE-MODE') -Encoding ascii -Value 'Todorbit Dev portable profile'
      Compress-Archive -LiteralPath $stage -DestinationPath (Join-Path $destination "TodorbitDev-$Version-win-x64-portable.zip") -CompressionLevel Optimal
    } finally {
      $resolved = Resolve-Path -LiteralPath $stageRoot -ErrorAction SilentlyContinue
      if ($resolved -and $resolved.Path -eq (Join-Path $destination 'portable-stage')) {
        Remove-Item -LiteralPath $resolved.Path -Recurse -Force
      }
    }
  } else {
    if (-not $AndroidSigningProperties) { throw 'Provide separate Android Dev signing properties.' }
    $env:TODORBIT_DEV_SIGNING_PROPERTIES =
      (Resolve-Path -LiteralPath $AndroidSigningProperties).Path
    if ($AndroidSdk) {
      $env:ANDROID_HOME = (Resolve-Path -LiteralPath $AndroidSdk).Path
      $env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
    }
    if ($JavaHome) {
      $env:JAVA_HOME = (Resolve-Path -LiteralPath $JavaHome).Path
      $env:PATH = "$(Join-Path $env:JAVA_HOME 'bin');$env:PATH"
    }
    Invoke-TodorbitNative -Command flutter -ArgumentList (
      @('build', 'apk', '--flavor', 'dev', '--target-platform', 'android-arm64,android-x64') + $arguments
    ) -FailureMessage 'Todorbit Dev Android Release build failed'
    $apk = Join-Path $repo 'build/app/outputs/flutter-apk/app-dev-release.apk'
    & python (Join-Path $PSScriptRoot 'verify-android-artifact.py') $apk
    if ($LASTEXITCODE -ne 0) { throw 'Dev APK alignment checks failed.' }
    $tools = Get-ChildItem -LiteralPath (Join-Path $env:ANDROID_HOME 'build-tools') -Directory |
      Where-Object { (Test-Path (Join-Path $_.FullName 'apksigner.bat')) -and (Test-Path (Join-Path $_.FullName 'aapt.exe')) } |
      Sort-Object Name -Descending | Select-Object -First 1
    if (-not $tools) { throw 'Android aapt and apksigner are required.' }
    $identity = & (Join-Path $tools.FullName 'aapt.exe') dump badging $apk | Select-Object -First 1
    if ($identity -notmatch "^package: name='io\.github\.hik4\.todorbit\.dev' versionCode='$Build' versionName='$([regex]::Escape($Version))'") {
      throw 'Dev APK package identity or version differs from the requested build.'
    }
    $certificate = & (Join-Path $tools.FullName 'apksigner.bat') verify --print-certs $apk
    if ($LASTEXITCODE -ne 0 -or $certificate -match '00226dad75ac907ac51c86df2c5011f0b6e2ce8291994103975f11a8eb574a99') {
      throw 'Dev APK signing failed or used the public production certificate.'
    }
    $null = New-Item -ItemType Directory -Path $destination
    Copy-Item -LiteralPath $apk -Destination (Join-Path $destination "TodorbitDev-$Version-android-universal.apk")
  }
  @{
    track = 'dev'
    platform = $Platform
    version = $Version
    build = $Build
    commit = $commit
    dirtySource = $dirty
    artifacts = @(Get-ChildItem -LiteralPath $destination -File | ForEach-Object {
      @{ name = $_.Name; bytes = $_.Length; sha256 = (Get-FileHash -LiteralPath $_.FullName).Hash.ToLowerInvariant() }
    })
  } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $destination 'build-receipt.json') -Encoding UTF8
} finally {
  $env:TODORBIT_DEV_BUILD = $previousDev
  $env:TODORBIT_DEV_SIGNING_PROPERTIES = $previousKeys
  Pop-Location
}
