param(
  [Parameter(Mandatory)][string]$InitialPortable,
  [Parameter(Mandatory)][string]$TargetVersion,
  [Parameter(Mandatory)][int]$TargetBuild,
  [Parameter(Mandatory)][string]$OutputDirectory,
  [ValidateSet('Restart', 'Exit')][string]$Mode = 'Restart'
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type -Path (Join-Path $PSScriptRoot 'dev/app_automation/WindowsAccessibility.cs') -ReferencedAssemblies Accessibility
$root = [IO.Path]::GetFullPath($OutputDirectory)
if (Test-Path -LiteralPath $root) { throw 'Choose a fresh test evidence folder.' }
$null = New-Item -ItemType Directory -Path $root
$roaming = (New-Item -ItemType Directory -Path (Join-Path $root 'Roaming')).FullName
$local = (New-Item -ItemType Directory -Path (Join-Path $root 'Local')).FullName
$temp = (New-Item -ItemType Directory -Path (Join-Path $root 'Temp')).FullName
$receipt = [ordered]@{ status = 'failed'; mode = $Mode; targetVersion = $TargetVersion; evidence = @() }
$testWatch = [Diagnostics.Stopwatch]::StartNew()
$app = $null

function Start-DevApp {
  $start = [Diagnostics.ProcessStartInfo]::new()
  $start.FileName = $binary
  $start.WorkingDirectory = Split-Path $binary
  $start.UseShellExecute = $false
  if ($Mode -eq 'Restart') { $start.Arguments = '--navigate software-updates' }
  $start.EnvironmentVariables['APPDATA'] = $roaming
  $start.EnvironmentVariables['LOCALAPPDATA'] = $local
  $start.EnvironmentVariables['TEMP'] = $temp
  $start.EnvironmentVariables['TMP'] = $temp
  [Diagnostics.Process]::Start($start)
}

function Wait-Until([scriptblock]$Action, [int]$Seconds = 45, [string]$Reason) {
  $deadline = [DateTime]::UtcNow.AddSeconds($Seconds)
  do {
    $value = & $Action
    if ($value) { return $value }
    Start-Sleep -Milliseconds 250
  } while ([DateTime]::UtcNow -lt $deadline)
  throw $Reason
}

function Find-Control($Window, [string]$Name) {
  [TodorbitWindowsAccessibility]::HasLabel(
    [IntPtr]$Window.Current.NativeWindowHandle, [uint32]$Window.Current.ProcessId, $Name)
}

function Find-AppWindow($Process) {
  $Process.Refresh()
  if ($Process.HasExited -or $Process.MainWindowHandle -eq [IntPtr]::Zero) { return $null }
  [System.Windows.Automation.AutomationElement]::FromHandle($Process.MainWindowHandle)
}

function Invoke-Control($Window, [string]$Name) {
  $handle = [IntPtr]$Window.Current.NativeWindowHandle
  $processId = [uint32]$Window.Current.ProcessId
  try {
    $null = Wait-Until {
      [TodorbitWindowsAccessibility]::InvokeButton($handle, $processId, $Name)
    } -Seconds 15 -Reason "Could not invoke '$Name'."
  } catch {
    [TodorbitWindowsAccessibility]::Describe($handle, $processId)
    throw
  }
}

function Save-Capture($Window, [string]$Name) {
  $file = Join-Path $root "$Name.png"
  @'
import sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
from windows_desktop import Desktop
Path(sys.argv[4]).write_bytes(Desktop(int(sys.argv[2]), int(sys.argv[3])).screenshot())
'@ | python - (Join-Path $PSScriptRoot 'dev/app_automation') $Window.Current.ProcessId $Window.Current.NativeWindowHandle $file
  if (!$LASTEXITCODE) { $receipt.evidence += $file }
}

try {
  $receipt.initialPackageSha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $InitialPortable).Hash
  Expand-Archive -LiteralPath $InitialPortable -DestinationPath $root
  $bundle = Join-Path $root 'Todorbit Dev'
  $binary = Join-Path $bundle 'TodorbitDev.exe'
  if (!(Test-Path -LiteralPath (Join-Path $bundle 'PORTABLE-MODE'))) { throw 'Expected a Dev portable archive.' }
  $file = Get-Item -LiteralPath $binary
  if ($file.VersionInfo.ProductName -cne 'Todorbit Dev') { throw 'Refusing to run a non-Dev bundle.' }
  $receipt.initialVersion = $file.VersionInfo.ProductVersion
  $normalized = [Text.Encoding]::UTF8.GetBytes($bundle.ToLowerInvariant())
  $hasher = [Security.Cryptography.SHA256]::Create()
  try { $suffix = ([BitConverter]::ToString($hasher.ComputeHash($normalized))).Replace('-', '').Substring(0, 16).ToLowerInvariant() }
  finally { $hasher.Dispose() }
  $profile = Join-Path $roaming "TodorbitDev\TodoPilot\portable-$suffix"
  $db = Join-Path $profile 'life_manager.sqlite'
  $startup = [Diagnostics.Stopwatch]::StartNew()
  $app = Start-DevApp
  $window = Wait-Until { Find-AppWindow $app } -Reason 'The Dev app did not open a window.'
  $null = Wait-Until { Test-Path -LiteralPath $db } -Reason 'The isolated Dev database did not open.'
  $receipt.firstLaunchMs = $startup.ElapsedMilliseconds
  if (Test-Path -LiteralPath (Join-Path $roaming 'TodoPilot')) { throw 'Dev wrote to the public profile root.' }
  $task = 'Retain the isolated update fixture'
  @'
import datetime, sqlite3, sys, uuid
with sqlite3.connect(sys.argv[1]) as db:
    now = datetime.datetime.now(datetime.timezone.utc).isoformat()
    db.execute("INSERT INTO tasks (id,title,status,created_at,updated_at) VALUES (?,?,?,?,?)",
               (str(uuid.uuid4()), sys.argv[2], "notStarted", now, now))
'@ | python - $db $task
  if ($LASTEXITCODE -ne 0) { throw 'Could not seed a disposable task.' }
  $readyPackage = Wait-Until {
    Get-ChildItem -LiteralPath (Join-Path $profile 'updates/packages') -Filter '*.zip' -File -Recurse -ErrorAction SilentlyContinue |
       Select-Object -First 1
  } -Seconds 70 -Reason 'The signed portable package was not staged.'
  $receipt.stageMs = $testWatch.ElapsedMilliseconds
  $receipt.downloadBytes = $readyPackage.Length
  $receipt.stagedSha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $readyPackage.FullName).Hash
  $receipt.appNameAtStage = $window.Current.Name
  $receipt.retainedProfile = $profile
  $receipt.packagePath = $readyPackage.FullName
  $installed = [Diagnostics.Stopwatch]::StartNew()
  if ($Mode -eq 'Restart') {
    $null = Wait-Until { Find-Control $window 'Restart and update' } -Reason 'No ready-to-install action was presented.'
    Save-Capture $window 'ready-to-install'
    Invoke-Control $window 'Restart and update'
  } else {
    if (!$app.CloseMainWindow()) { throw 'Could not request a normal app close.' }
  }

  $statusFile = Join-Path $readyPackage.DirectoryName 'last-install-result.txt'
  $result = Wait-Until {
    if (Test-Path -LiteralPath $statusFile) {
      Get-Content -Raw -LiteralPath $statusFile
    }
  } -Seconds 75 -Reason 'The update helper did not write an installation result.'
  if ($result -notmatch '^Update installed:') { throw $result.Trim() }
  $receipt.installAndCheckMs = $installed.ElapsedMilliseconds
  $receipt.helperResult = $result.Trim()
  $receipt.installedVersion = (Get-Item -LiteralPath $binary).VersionInfo.ProductVersion
  if ($receipt.installedVersion -notin @($TargetVersion, "$TargetVersion+$TargetBuild")) {
    throw 'Updated executable did not report the expected version.'
  }
  $processes = @(Get-Process -Name TodorbitDev -ErrorAction SilentlyContinue |
      Where-Object { $_.Path -eq $binary })
  if ($Mode -eq 'Restart') {
    if ($processes.Count -ne 1 -or $processes[0].Id -eq $app.Id) { throw 'No automatic relaunch was observed.' }
    $app = $processes[0]
  } else {
    if ($processes.Count -ne 0) { throw 'The app relaunched during install on exit.' }
    $app = Start-DevApp
  }
  $window = Wait-Until { Find-AppWindow $app } -Reason 'The updated app did not open.'
  $retention = @'
import sqlite3, sys
with sqlite3.connect(sys.argv[1]) as db:
    print(db.execute("pragma integrity_check").fetchone()[0],
          db.execute("select count(*) from tasks where title=?", (sys.argv[2],)).fetchone()[0])
'@ | python - $db $task
  if ($LASTEXITCODE -ne 0 -or $retention -ne 'ok 1') { throw 'The isolated data retention check failed.' }
  $receipt.sqliteIntegrity = $retention
  Save-Capture $window 'updated-app'
  $receipt.status = 'passed'
} catch {
  $receipt.error = $_.Exception.Message
  throw
} finally {
  if ($app -and !$app.HasExited -and $app.Path -eq $binary) { $null = $app.CloseMainWindow() }
  $receipt | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $root 'acceptance.json') -Encoding UTF8
}
