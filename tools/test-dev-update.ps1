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
      $matching = [TodorbitWindowsAccessibility]::Query(
        $handle, $processId, $Name, 0, '', 'invoke', $false, 1)
      $matching.MatchCount -eq 1
    } -Seconds 15 -Reason "Could not invoke '$Name'."
  } catch {
    [TodorbitWindowsAccessibility]::Describe($handle, $processId)
    throw
  }
}

function Expand-LegacySection($Window) {
  $hwnd = [IntPtr]$Window.Current.NativeWindowHandle
  $owner = [uint32]$Window.Current.ProcessId
  $section = [TodorbitWindowsAccessibility]::Query(
    $hwnd, $owner, 'Ready to install', 0, '', 'inspect', $false, 1)
  if ($section.MatchCount -ne 1) {
    throw 'Expected one visible update status.'
  }
  $element = $section.Elements[0]
  $x = [int]($element.X + $element.Width / 2)
  $y = [int]($element.Y + $element.Height / 2)
  @'
import ctypes as C
from ctypes import wintypes as W
import sys
sys.path.insert(0, sys.argv[1])
from windows_desktop import Desktop, bind
desktop = Desktop(int(sys.argv[2]), int(sys.argv[3]))
child = desktop.flutter_child()
point = W.POINT(int(sys.argv[4]), int(sys.argv[5]))
convert = bind(desktop.user, "ScreenToClient", W.BOOL, W.HWND, C.POINTER(W.POINT))
with desktop.physical_pixels():
    left, top, width, height = desktop.client()
    if not (left <= point.x < left + width and top <= point.y < top + height):
        raise RuntimeError("The update status is outside the controlled app.")
    if not convert(child, C.byref(point)):
        raise RuntimeError("Unable to locate the Flutter update section.")
    position = (point.y << 16) | (point.x & 0xffff)
    if not desktop.message(child, 0x201, 1, position) or not desktop.message(child, 0x202, 0, position):
        raise RuntimeError("Unable to expand the controlled update section.")
'@ | python - (Join-Path $PSScriptRoot 'dev/app_automation') $owner $hwnd.ToInt64() $x $y
  if ($LASTEXITCODE) { throw 'TDAT could not expand the earlier update section.' }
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
    try {
      $null = Wait-Until { Find-Control $window 'Ready to install' } -Seconds 12 -Reason 'No ready-to-install state was presented.'
      # Early Dev fixtures collapsed the section by default.
      if (!(Find-Control $window 'Restart and update')) {
        Expand-LegacySection $window
      }
      $null = Wait-Until { Find-Control $window 'Restart and update' } -Seconds 12 -Reason 'No ready-to-install action was presented.'
    } catch {
      Save-Capture $window 'observed-update-page'
      [TodorbitWindowsAccessibility]::Describe(
        [IntPtr]$window.Current.NativeWindowHandle, [uint32]$window.Current.ProcessId)
      throw
    }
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
