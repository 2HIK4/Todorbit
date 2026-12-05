param(
  [Parameter(Mandatory = $true)][string]$PackagesDirectory,
  [switch]$VerificationOnly,
  [switch]$SmartImport,
  [string]$PreviousSetup,
  [ValidatePattern('^[0-9a-fA-F]{64}$')][string]$PreviousSetupSha256,
  [string]$PreviousPortable,
  [ValidatePattern('^[0-9a-fA-F]{64}$')][string]$PreviousPortableSha256,
  [switch]$CaptureSoftwareUpdates
)

if ([bool]$PreviousSetup -ne [bool]$PreviousSetupSha256 -or
    [bool]$PreviousPortable -ne [bool]$PreviousPortableSha256) {
  throw 'Provide both the path and digest for each previous Windows package.'
}

if ($CaptureSoftwareUpdates -and !$PreviousPortable) {
  throw 'Software Updates capture requires the previous portable for the bridge.'
}

$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$packages = (Resolve-Path -LiteralPath $PackagesDirectory).Path
$stage = Join-Path $repo ('.buildlog\sandbox-acceptance-' + [guid]::NewGuid().ToString('N'))
$payload = Join-Path $stage 'payload'
$results = Join-Path $stage 'results'
$null = New-Item -ItemType Directory -Path $payload,$results
$versionText = Get-Content -LiteralPath (Join-Path $repo 'pubspec.yaml') -Raw
if ($versionText -notmatch '(?m)^version:\s*(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)(?:\+\d+)?\s*$') { throw 'Missing version.' }
$version = $Matches[1]
# AppVersion/DisplayVersion retain the beta identifier; only PE version fields
# use AppNumericVersion. Match the actual installer registration contract.
$installerVersion = $version
$hashes = @{}
$artifactReceipt = $null
if ($VerificationOnly) {
  $artifactReceipt = Get-Content -Raw -LiteralPath (Join-Path $packages 'windows-artifacts.json') | ConvertFrom-Json
  if ($artifactReceipt.smartImport -ne $true -or $artifactReceipt.drive -ne $false -or
      $artifactReceipt.source -notmatch '^[0-9a-f]{40}$' -or ($artifactReceipt.build -split '\+')[0] -cne $version) {
    throw 'Invalid verification-only Windows artifact receipt.'
  }
}
foreach ($suffix in @('setup.exe','portable.zip')) {
  $name = "Todorbit-$version-win-x64-$suffix"
  $artifactName = if ($VerificationOnly) { "Todorbit-verification-only-$version-win-x64-$suffix" } else { $name }
  $file = Join-Path $packages $artifactName
  $hash = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($VerificationOnly) {
    $expected = if ($suffix -eq 'setup.exe') { $artifactReceipt.installerSha256 } else { $artifactReceipt.portableSha256 }
    if ($hash -ne $expected) { throw 'Verification-only package digest mismatch.' }
  } else {
    $sidecar = (Get-Content -LiteralPath "$file.sha256" -Raw).Trim()
    if ($sidecar -cne "$hash  $name") { throw 'Package sidecar mismatch.' }
  }
  Copy-Item -LiteralPath $file -Destination (Join-Path $payload $name)
  $hashes[$name] = $hash
}
$previousVersion = $null
foreach ($prior in @(
  @{ file = $PreviousSetup; digest = $PreviousSetupSha256; suffix = 'setup.exe' },
  @{ file = $PreviousPortable; digest = $PreviousPortableSha256; suffix = 'portable.zip' }
)) {
  if (!$prior.file) { continue }
  $previous = Get-Item -LiteralPath $prior.file
  $previousHash = (Get-FileHash -LiteralPath $previous.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($previousHash -ne $prior.digest) { throw "Prior $($prior.suffix) digest mismatch." }
  $versionPattern = '\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?'
  $escapedSuffix = [regex]::Escape($prior.suffix)
  if ($previous.Name -match "^Todorbit-($versionPattern)-win-x64-$escapedSuffix$") {
    $packageVersion = $Matches[1]
  } elseif ($prior.suffix -eq 'setup.exe' -and $previous.VersionInfo.ProductVersion -match "^$versionPattern$") {
    $packageVersion = $previous.VersionInfo.ProductVersion
  } else {
    throw "Cannot identify the release version of the prior $($prior.suffix)."
  }
  if ($packageVersion -eq $version -or ($previousVersion -and $previousVersion -ne $packageVersion)) {
    throw 'Previous Windows packages must identify one release distinct from the candidate.'
  }
  $previousVersion = $packageVersion
  $name = "previous-$($prior.suffix)"
  Copy-Item -LiteralPath $previous.FullName -Destination (Join-Path $payload $name)
  $hashes[$name] = $previousHash
}
if ($previousVersion) {
  $accessibility = Join-Path $PSScriptRoot 'dev/app_automation/WindowsAccessibility.cs'
  Copy-Item -LiteralPath $accessibility -Destination $payload
  $hashes['WindowsAccessibility.cs'] = (Get-FileHash -LiteralPath $accessibility -Algorithm SHA256).Hash.ToLowerInvariant()
}
if ($VerificationOnly -or $SmartImport) {
  foreach ($name in @('minimal.todorbit','unicode.todorbit')) {
    $fixture = Join-Path $repo "docs/import-protocol/examples/$name"
    Copy-Item -LiteralPath $fixture -Destination $payload
    $hashes[$name] = (Get-FileHash -LiteralPath $fixture -Algorithm SHA256).Hash.ToLowerInvariant()
  }
}
$schemaSource = Get-Content -LiteralPath (Join-Path $repo 'lib/data/app_database.dart') -Raw
if ($schemaSource -notmatch 'currentSchemaVersion\s*=\s*(\d+)') { throw 'Missing schema version.' }
$schemaVersion = [int]$Matches[1]
# Keep this explicit: an unreviewed schema must not produce a false VM failure
# or silently weaken the expected schema footprint.
$tableCount = switch ($schemaVersion) {
  26 { 52 }
  27 { 53 }
  28 { 54 }
  29 { 55 }
  30 { 56 }
  default { throw "Review the Sandbox table count for schema $schemaVersion." }
}
@{version=$version; installerVersion=$installerVersion; hashes=$hashes; schemaVersion=$schemaVersion; tableCount=$tableCount; verificationOnly=[bool]$VerificationOnly; smartImport=[bool]($VerificationOnly -or $SmartImport); artifactSource=$artifactReceipt.source; previousVersion=$previousVersion; captureSoftwareUpdates=[bool]$CaptureSoftwareUpdates} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $payload 'packages.json') -Encoding UTF8
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'windows-sandbox-acceptance.ps1') -Destination $payload
# Map only the two packages and this runner; never map the repository, Desktop
# OAuth JSON, profile roots, private build configuration or token storage.
$escapedPayload = [Security.SecurityElement]::Escape($payload)
$escapedResults = [Security.SecurityElement]::Escape($results)
$network = if ($VerificationOnly) { 'Disable' } else { 'Enable' }
$extra = if ($VerificationOnly) { '<ClipboardRedirection>Disable</ClipboardRedirection><AudioInput>Disable</AudioInput><PrinterRedirection>Disable</PrinterRedirection>' } else { '' }
$nonInteractive = if ($VerificationOnly -or $previousVersion) { ' -NonInteractive' } else { '' }
$configuration = @"
<Configuration>
  <Networking>$network</Networking>
  $extra
  <MappedFolders>
    <MappedFolder><HostFolder>$escapedPayload</HostFolder><SandboxFolder>C:\TodorbitPackages</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
    <MappedFolder><HostFolder>$escapedResults</HostFolder><SandboxFolder>C:\TodorbitResults</SandboxFolder><ReadOnly>false</ReadOnly></MappedFolder>
  </MappedFolders>
  <LogonCommand><Command>powershell.exe -NoProfile$nonInteractive -ExecutionPolicy Bypass -File C:\TodorbitPackages\windows-sandbox-acceptance.ps1</Command></LogonCommand>
</Configuration>
"@
$configuration | Set-Content -LiteralPath (Join-Path $stage 'Todorbit-Acceptance.wsb') -Encoding UTF8
Write-Output "Prepared (not executed): $(Join-Path $stage 'Todorbit-Acceptance.wsb')"
Write-Output "Bounded smoke result destination: $results"
