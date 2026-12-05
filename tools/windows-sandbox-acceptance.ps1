# This runner intentionally refuses to install on the owner's normal account.
$ErrorActionPreference = 'Stop'
if ($env:USERNAME -cne 'WDAGUtilityAccount' -or $PSScriptRoot -cne 'C:\TodorbitPackages') {
  throw 'Run only through the prepared Windows Sandbox configuration.'
}
$work = 'C:\TodorbitAcceptance'
if (Test-Path -LiteralPath $work) { throw 'Acceptance requires a fresh Sandbox.' }
$null = New-Item -ItemType Directory -Path $work
$manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'packages.json') -Raw | ConvertFrom-Json
$checks = [Collections.Generic.List[string]]::new()
$openTimes = [Collections.Generic.List[object]]::new()
$status = 'FAIL'
$failure = $null
$captureFailure = $null
try {
  foreach ($entry in $manifest.hashes.PSObject.Properties) {
    if ((Get-FileHash -LiteralPath (Join-Path $PSScriptRoot $entry.Name) -Algorithm SHA256).Hash.ToLowerInvariant() -cne $entry.Value) { throw 'Package digest mismatch.' }
  }
  $checks.Add('All supplied package and fixture SHA-256 values match the prepared manifest')
  $installed = Join-Path $work 'Installed'
  $candidateSetup = Join-Path $PSScriptRoot "Todorbit-$($manifest.version)-win-x64-setup.exe"
  $candidatePortable = Join-Path $PSScriptRoot "Todorbit-$($manifest.version)-win-x64-portable.zip"
  $priorSetup = $manifest.hashes.PSObject.Properties.Name -contains 'previous-setup.exe'
  $priorPortable = $manifest.hashes.PSObject.Properties.Name -contains 'previous-portable.zip'
  $installerVersion = if ($manifest.installerVersion) { $manifest.installerVersion } else { $manifest.version }
  $key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\{8C3E7B4A-17A4-42D7-8C45-EBB4C79B6941}_is1'
  function Install-Setup([string]$setup, [string]$expectedVersion) {
    $process = Start-Process -FilePath $setup -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',"/DIR=$installed") -Wait -PassThru -WindowStyle Hidden
    if ($process.ExitCode -ne 0) { throw 'Sandbox installer failed.' }
    $registration = Get-ItemProperty -LiteralPath $key
    if ($registration.DisplayVersion -ne $expectedVersion -or $registration.InstallLocation.TrimEnd('\') -ne $installed) {
      throw 'Installer registration mismatch.'
    }
  }
  if ($priorSetup) {
    Install-Setup (Join-Path $PSScriptRoot 'previous-setup.exe') $manifest.previousVersion
    $checks.Add("Published $($manifest.previousVersion) per-user setup registered at the test path")
  } else {
    Install-Setup $candidateSetup $installerVersion
    $checks.Add('Fresh per-user installer succeeds with matching registered version/path')
  }
  $extensionKey = 'HKCU:\Software\Classes\.todorbit\OpenWithProgids'
  $progId = 'Todorbit.Import.1'
  $progIdKey = "HKCU:\Software\Classes\$progId"
  function Test-SmartImportAssociation {
    if (!(Test-Path -LiteralPath $extensionKey) -or !(Test-Path -LiteralPath "$progIdKey\shell\open\command")) { return $false }
    $registration = Get-Item -LiteralPath $extensionKey
    $command = (Get-Item -LiteralPath "$progIdKey\shell\open\command").GetValue('')
    return ($registration.GetValueNames() -ccontains $progId) -and
        ($command -ceq ('"{0}" --import-file "%1"' -f (Join-Path $installed 'Todorbit.exe')))
  }
  $portableParent = Join-Path $work 'Portable With Spaces'
  $initialZip = if ($priorPortable) { Join-Path $PSScriptRoot 'previous-portable.zip' } else { $candidatePortable }
  Expand-Archive -LiteralPath $initialZip -DestinationPath $portableParent
  $portable = Join-Path $portableParent 'Todorbit'
  if ($priorPortable) {
    # The executable commonly embeds +build. Compare the semver component.
    $versionName = ((Get-Item -LiteralPath (Join-Path $portable 'Todorbit.exe')).VersionInfo.ProductVersion -split '\+')[0]
    if ($versionName -ne $manifest.previousVersion) { throw 'Previous portable version mismatch.' }
  }
  Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;
public static class SandboxWindow {
  private delegate bool Callback(IntPtr window, IntPtr state);
  [DllImport("user32")] private static extern bool EnumWindows(Callback callback, IntPtr state);
  [DllImport("user32")] private static extern bool IsWindowVisible(IntPtr window);
  [DllImport("user32")] private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
  [DllImport("user32", CharSet=CharSet.Unicode)] private static extern int GetClassName(IntPtr window, StringBuilder name, int size);
  [StructLayout(LayoutKind.Sequential)] private struct ClientRect {
    public int Left, Top, Right, Bottom;
  }
  [DllImport("user32")] private static extern bool GetClientRect(IntPtr window, out ClientRect area);
  [DllImport("user32")] private static extern bool PrintWindow(IntPtr window, IntPtr dc, uint flags);
  public static void CaptureClient(IntPtr window, string filename) {
    ClientRect area;
    if (!GetClientRect(window, out area) || area.Right <= 0 || area.Bottom <= 0 ||
        area.Right > 4096 || area.Bottom > 4096) throw new InvalidOperationException("Invalid client area.");
    using (var bitmap = new Bitmap(area.Right, area.Bottom)) {
      using (var drawing = Graphics.FromImage(bitmap)) {
        var dc = drawing.GetHdc();
        try {
          if (!PrintWindow(window, dc, 3)) throw new InvalidOperationException("Client capture failed.");
        } finally {
          drawing.ReleaseHdc(dc);
        }
      }
      bitmap.Save(filename, ImageFormat.Png);
    }
  }
  public static IntPtr FindFlutterWindow(uint process) {
    IntPtr result = IntPtr.Zero;
    EnumWindows(delegate(IntPtr window, IntPtr state) {
      uint owner;
      GetWindowThreadProcessId(window, out owner);
      if(owner != process || !IsWindowVisible(window)) return true;
      var name = new StringBuilder(128);
      GetClassName(window, name, name.Capacity);
      if(name.ToString() != "FLUTTER_RUNNER_WIN32_WINDOW") return true;
      result = window;
      return false;
    }, IntPtr.Zero);
    return result;
  }
}
public static class SandboxSQLite {
  [DllImport("kernel32", CharSet=CharSet.Unicode)] public static extern bool SetDllDirectory(string value);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_open_v2([MarshalAs(UnmanagedType.LPUTF8Str)] string name, out IntPtr db, int flags, IntPtr vfs);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_close(IntPtr db);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_prepare_v2(IntPtr db, [MarshalAs(UnmanagedType.LPUTF8Str)] string sql, int bytes, out IntPtr statement, IntPtr tail);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_step(IntPtr statement);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern IntPtr sqlite3_column_text(IntPtr statement, int column);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_finalize(IntPtr statement);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern int sqlite3_exec(IntPtr db, [MarshalAs(UnmanagedType.LPUTF8Str)] string sql, IntPtr callback, IntPtr state, out IntPtr error);
  [DllImport("sqlite3", CallingConvention=CallingConvention.Cdecl)] static extern void sqlite3_free(IntPtr value);
  public static void Execute(string file, string sql) {
    IntPtr db=IntPtr.Zero, error=IntPtr.Zero;
    try {
      if(sqlite3_open_v2(file,out db,2,IntPtr.Zero)!=0 || sqlite3_exec(db,sql,IntPtr.Zero,IntPtr.Zero,out error)!=0) throw new Exception("Disposable SQLite write failed");
    } finally {if(error!=IntPtr.Zero) sqlite3_free(error); if(db!=IntPtr.Zero) sqlite3_close(db);}
  }
  public static string Scalar(string file, string sql) {
    IntPtr db = IntPtr.Zero, statement = IntPtr.Zero;
    try {
      if (sqlite3_open_v2(file, out db, 1, IntPtr.Zero) != 0 || sqlite3_prepare_v2(db, sql, -1, out statement, IntPtr.Zero) != 0 || sqlite3_step(statement) != 100) throw new Exception("SQLite read-only inspection failed");
      return Marshal.PtrToStringAnsi(sqlite3_column_text(statement, 0));
    } finally { if (statement != IntPtr.Zero) sqlite3_finalize(statement); if (db != IntPtr.Zero) sqlite3_close(db); }
  }
}
'@
  # The SQLite inspector must not hold a DLL handle in the directory being replaced.
  $sqliteTools = Join-Path $work 'SQLite Inspector'
  $null = New-Item -ItemType Directory -Path $sqliteTools
  Copy-Item -LiteralPath (Join-Path $portable 'sqlite3.dll') -Destination $sqliteTools
  if (-not [SandboxSQLite]::SetDllDirectory($sqliteTools)) { throw 'Cannot load packaged SQLite.' }
  $hasher = [Security.Cryptography.SHA256]::Create()
  try { $hash = $hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($portable.ToLowerInvariant())) }
  finally { $hasher.Dispose() }
  $suffix = [BitConverter]::ToString($hash).Replace('-','').Substring(0,16).ToLowerInvariant()
  $profiles = @(
    @{folder=$installed; profile=(Join-Path $env:APPDATA 'TodoPilot'); prior=$priorSetup},
    @{folder=$portable; profile=(Join-Path $env:APPDATA "TodoPilot\portable-$suffix"); prior=$priorPortable}
  )
  $draftFixture = Join-Path $PSScriptRoot 'minimal.todorbit'
  $isBridge = $priorSetup -or $priorPortable
  if ($isBridge) {
    Add-Type -Path (Join-Path $PSScriptRoot 'WindowsAccessibility.cs') -ReferencedAssemblies Accessibility
  }
  function Get-DraftSlots($item) {
    $slots = @{}
    foreach ($slot in @('draft-0.json','draft-1.json')) {
      $file = Join-Path $item.profile "smart_import/$slot"
      if (Test-Path -LiteralPath $file -PathType Leaf) {
        $slots[$slot] = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
      }
    }
    return $slots
  }
  function Invoke-UpdatePanel($window, $process) {
    foreach ($name in @('Settings','Software Updates')) {
      $deadline = [DateTime]::UtcNow.AddSeconds(8)
      $invoked = $false
      do {
        $match = [TodorbitWindowsAccessibility]::Query($window,$process.Id,$name,0,'','inspect',$false,16)
        $actions = @($match.Elements | Where-Object {
          ($_.Role -eq 43 -or $_.Action) -and (($_.State -band 0x18001) -eq 0)
        })
        if ($actions.Count -eq 1 -and $match.Complete) {
          try {
            $selected = [TodorbitWindowsAccessibility]::Query(
              $window,$process.Id,$name,$actions[0].Role,$actions[0].Path,'invoke',$false,1)
            $invoked = $selected.MatchCount -eq 1
          } catch [System.Management.Automation.MethodInvocationException] {
            # Flutter may rebuild the accessibility tree between reads.
          }
        }
        if ($invoked) { break }
        Start-Sleep -Milliseconds 200
      } while ([DateTime]::UtcNow -lt $deadline -and !$process.HasExited)
      if (!$invoked) { throw "Could not open '$name' in the candidate." }
    }
    $productVersion = (Get-Item -LiteralPath $process.MainModule.FileName).VersionInfo.ProductVersion
    $versionLabels = @("Installed version $($manifest.version)", "Installed version $productVersion") | Select-Object -Unique
    $deadline = [DateTime]::UtcNow.AddSeconds(8)
    $panelVisible = $false
    do {
      $tree = [TodorbitWindowsAccessibility]::Query($window,$process.Id,'',0,'','inspect',$false,4096)
      $labels = @($tree.Elements | Where-Object { $_.Label -and (($_.State -band 0x18000) -eq 0) } |
        ForEach-Object { $_.Label -split '\r?\n' } | ForEach-Object { $_.Trim() })
      $versionFound = @($versionLabels | Where-Object { $_ -in $labels }).Count -gt 0
      $splitVersionFound = 'Installed version' -in $labels -and ($manifest.version -in $labels -or $productVersion -in $labels)
      $panelVisible = $tree.Complete -and ($versionFound -or $splitVersionFound) -and
        'Automatic updates' -in $labels -and 'Updates are unavailable in this build.' -notin $labels -and
        'Update channel' -notin $labels -and 'Automatically check for updates' -notin $labels
      if ($panelVisible) { break }
      Start-Sleep -Milliseconds 250
    } while ([DateTime]::UtcNow -lt $deadline -and !$process.HasExited)
    if (!$panelVisible) {
      $file = 'C:\TodorbitResults\windows-software-updates-diagnostic.png'
      [SandboxWindow]::CaptureClient($window,$file)
      $updateLabels = ($labels | Where-Object { $_ -match 'version|update|Settings|checks' } | Select-Object -Unique -First 20) -join ' | '
      throw "The signed Software Updates panel was not confirmed. Visible update labels: $updateLabels"
    }
    $file = 'C:\TodorbitResults\windows-software-updates.png'
    [SandboxWindow]::CaptureClient($window,$file)
    $checks.Add('Opened the production Software Updates panel without the old automatic-check control')
  }

  function Test-Profile {
    param($item, [switch]$StageDraft, [switch]$CaptureUpdatePanel)
    $db = Join-Path $item.profile 'life_manager.sqlite'
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = Join-Path $item.folder 'Todorbit.exe'
    $info.WorkingDirectory = $item.folder
    $info.UseShellExecute = $false
    if ($StageDraft) { $info.Arguments = '--import-file "' + $draftFixture + '"' }
    $info.WindowStyle = if ($isBridge) { 'Normal' } else { 'Hidden' }
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardError = $true
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $process = [Diagnostics.Process]::Start($info)
    $output = $process.StandardOutput.ReadToEndAsync()
    $errors = $process.StandardError.ReadToEndAsync()
    try {
      $ready = $false
      $deadline = [DateTime]::UtcNow.AddSeconds(90)
      while ([DateTime]::UtcNow -lt $deadline -and -not $process.HasExited) {
        try {
          if ($isBridge) {
            $window = [SandboxWindow]::FindFlutterWindow($process.Id)
            if ($window -eq [IntPtr]::Zero -or
                (-not [TodorbitWindowsAccessibility]::HasLabel($window,$process.Id,'New task') -and
                 -not [TodorbitWindowsAccessibility]::HasLabel($window,$process.Id,'Close Smart Import'))) {
              Start-Sleep -Milliseconds 250
              continue
            }
          }
          if ((Test-Path -LiteralPath $db) -and [SandboxSQLite]::Scalar($db,'PRAGMA user_version') -eq [string]$manifest.schemaVersion -and [SandboxSQLite]::Scalar($db,"SELECT count(*) FROM sqlite_schema WHERE type='table' AND name NOT LIKE 'sqlite_%'") -eq [string]$manifest.tableCount) { $ready = $true; break }
        } catch { }
        Start-Sleep -Milliseconds 250
      }
      if (-not $ready -or [SandboxSQLite]::Scalar($db,'PRAGMA integrity_check') -ne 'ok') { throw 'Packaged workspace readiness or database integrity failed.' }
      $openTimes.Add(@{
        distribution = if ($item.folder -eq $installed) { 'setup' } else { 'portable' }
        executableVersion = (Get-Item -LiteralPath $info.FileName).VersionInfo.ProductVersion
        readyMs = $clock.ElapsedMilliseconds
      })
      if ($StageDraft) {
        $slot = Join-Path $item.profile 'smart_import/draft-1.json'
        while ([DateTime]::UtcNow -lt $deadline -and -not $process.HasExited -and !(Test-Path -LiteralPath $slot -PathType Leaf)) {
          Start-Sleep -Milliseconds 250
        }
        $draft = Get-Content -Raw -LiteralPath $slot | ConvertFrom-Json
        $document = (ConvertFrom-Json -InputObject $draft.payload).content.document
        $title = (Get-Content -Raw -LiteralPath $draftFixture | ConvertFrom-Json).title
        if ($draft.version -ne 1 -or $document.title -ne $title -or [SandboxSQLite]::Scalar($db,'SELECT count(*) FROM smart_import_receipts') -ne '0') {
          throw 'The previous public app did not retain the synthetic import draft without applying it.'
        }
        $item.draftSlots = Get-DraftSlots $item
      }
      if ($CaptureUpdatePanel) {
        try {
          Invoke-UpdatePanel $window $process
        } catch {
          $script:captureFailure = @{
            type=$_.Exception.GetType().Name; line=$_.InvocationInfo.ScriptLineNumber
            detail=$_.Exception.Message
          }
        }
      }
    } finally {
      if (-not $process.HasExited) { $process.Kill() }
      $process.WaitForExit()
      $null = $output.GetAwaiter().GetResult()
      $null = $errors.GetAwaiter().GetResult()
      $process.Dispose()
    }
  }
  function Stop-TestCompanions {
    Get-Process TodorbitWidget -ErrorAction SilentlyContinue | Where-Object {
      $_.Path -and $_.Path.StartsWith($work + '\',[StringComparison]::OrdinalIgnoreCase)
    } | ForEach-Object {
      Stop-Process -Id $_.Id
      if (-not $_.WaitForExit(10000)) { throw 'Disposable companion did not close.' }
    }
  }

  function Read-WidgetPreferences($item) {
    $file = Join-Path $item.profile 'widget-settings.json'
    Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
  }
  function Set-SyntheticWidgetPreferences($item) {
    Stop-TestCompanions
    $appExe = '"' + (Join-Path $item.folder 'Todorbit.exe') + '"'
    foreach ($command in @('startup-off', 'opacity-73')) {
      $child = Start-Process -FilePath (Join-Path $item.folder 'TodorbitWidget.exe') -WindowStyle Hidden -PassThru -ArgumentList @('--widget-command',$command,'--app-exe',$appExe)
      try {
        if (-not $child.WaitForExit(15000) -or $child.ExitCode -ne 0) { throw 'The packaged companion could not set a synthetic widget preference.' }
      } finally {
        if (!$child.HasExited) { $child.Kill() }
        $child.Dispose()
      }
    }
    $item.widgetBefore = Read-WidgetPreferences $item
    if ($item.widgetBefore.backgroundOpacity -ne 73 -or $item.widgetBefore.launchAtSignIn -ne $false) {
      throw 'The previous packaged companion did not persist its synthetic widget preference.'
    }
  }

  function Test-InterruptedSetupHandoff {
    $trial = Join-Path $work 'InterruptedSetup'
    $null = New-Item -ItemType Directory -Path $trial
    $package = Join-Path $trial 'candidate.exe'
    $helper = Join-Path $trial 'update-helper.ps1'
    $ready = Join-Path $trial 'ready.txt'
    $beforeExe = (Get-FileHash -LiteralPath (Join-Path $installed 'Todorbit.exe') -Algorithm SHA256).Hash
    Copy-Item -LiteralPath $candidateSetup -Destination $package
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($candidatePortable)
    try {
      $assets = @($archive.Entries | Where-Object {
        $_.FullName.Replace('\','/') -ceq 'Todorbit/data/flutter_assets/tools/update-helper.ps1'
      })
      if ($assets.Count -ne 1) { throw 'Expected one signed update helper in the candidate portable package.' }
      [IO.Compression.ZipFileExtensions]::ExtractToFile($assets[0],$helper)
    } finally {
      $archive.Dispose()
    }
    $digest = (Get-FileHash -LiteralPath $package -Algorithm SHA256).Hash
    $size = (Get-Item -LiteralPath $package).Length
    $candidateBuild = (Get-Item -LiteralPath $candidateSetup).VersionInfo.FilePrivatePart
    $app = Start-Process -FilePath (Join-Path $installed 'Todorbit.exe') -WorkingDirectory $installed -PassThru -WindowStyle Hidden
    $helperProcess = $null
    try {
      $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
      $helperProcess = Start-Process -FilePath $powershell -PassThru -WindowStyle Hidden -ArgumentList @(
        '-NoProfile','-NonInteractive','-ExecutionPolicy','RemoteSigned','-File',$helper,
        '-Mode','installed','-Package',$package,'-Target',$installed,'-Digest',$digest,
        '-Size',$size,'-ParentPid',$app.Id,'-ReadyFile',$ready,
        '-ExpectedVersion',$installerVersion,'-ExpectedBuild',$candidateBuild,'-SignedFeed','-NoRestart')
      $deadline = [DateTime]::UtcNow.AddSeconds(30)
      while ([DateTime]::UtcNow -lt $deadline -and -not $helperProcess.HasExited -and !(Test-Path -LiteralPath $ready -PathType Leaf)) {
        Start-Sleep -Milliseconds 100
      }
      if (!(Test-Path -LiteralPath $ready -PathType Leaf) -or $app.HasExited) { throw 'Interrupted handoff did not reach the helper readiness boundary.' }
      $app.Kill()
      if (-not $app.WaitForExit(10000) -or -not $helperProcess.WaitForExit(15000)) { throw 'Interrupted handoff did not settle.' }
      $receipt = Get-Content -Raw -LiteralPath (Join-Path $trial 'last-install-result.txt')
      if ($helperProcess.ExitCode -eq 0 -or $receipt -notmatch 'did not finish closing its local data' -or
          (Get-FileHash -LiteralPath (Join-Path $installed 'Todorbit.exe') -Algorithm SHA256).Hash -ne $beforeExe) {
        throw 'An unauthorized replay changed the current installation.'
      }
    } finally {
      if (!$app.HasExited) { $app.Kill() }
      if ($helperProcess -and !$helperProcess.HasExited) { $helperProcess.Kill() }
    }
    $checks.Add('The packaged helper refuses installation after the old app exits without authorization')
  }

  foreach ($item in $profiles) {
    $null = New-Item -ItemType Directory -Path $item.profile -Force
    '{"launchAtSignIn":false}' | Set-Content -LiteralPath (Join-Path $item.profile 'widget-settings.json') -Encoding UTF8
    if ($manifest.captureSoftwareUpdates -and $item.folder -eq $portable) {
      $settingsPath = Join-Path $item.profile 'update-settings.json'
      $settingsFixture = '{"version":1,"automaticChecks":false,"channel":"prerelease"}'
      [IO.File]::WriteAllText($settingsPath,$settingsFixture)
    }
    Test-Profile $item -StageDraft:($item.prior -and $manifest.smartImport)
    if ($isBridge) { Set-SyntheticWidgetPreferences $item }
    if (!$isBridge) { Test-Profile $item }
  }
  $installedDb = Join-Path $profiles[0].profile 'life_manager.sqlite'
  $portableDb = Join-Path $profiles[1].profile 'life_manager.sqlite'
  $sentinelSql = "INSERT INTO tasks(id,title,notes,status,priority,created_at,updated_at) VALUES('01ad804e-2bf0-4433-a450-367ac3559ea6','Synthetic upgrade sentinel','','notStarted',0,'2026-11-01T00:00:00Z','2026-11-01T00:00:00Z'); PRAGMA wal_checkpoint(TRUNCATE);"
  $sentinelQuery = "SELECT title FROM tasks WHERE id='01ad804e-2bf0-4433-a450-367ac3559ea6'"
  Stop-TestCompanions
  [SandboxSQLite]::Execute($installedDb,$sentinelSql)
  if ($priorSetup) {
    Test-InterruptedSetupHandoff
    Test-Profile $profiles[0]
    if ([SandboxSQLite]::Scalar($installedDb,$sentinelQuery) -ne 'Synthetic upgrade sentinel') { throw 'The previous app did not recover its task after interruption.' }
    Stop-TestCompanions
  }
  $preInstall = (Get-FileHash -LiteralPath $installedDb -Algorithm SHA256).Hash
  Install-Setup $candidateSetup $installerVersion
  if ((Get-FileHash -LiteralPath $installedDb -Algorithm SHA256).Hash -ne $preInstall) { throw 'In-place setup changed existing database bytes.' }
  Test-Profile $profiles[0]
  if ([SandboxSQLite]::Scalar($installedDb,$sentinelQuery) -ne 'Synthetic upgrade sentinel') { throw 'Installed upgrade lost the sentinel task.' }
  if ($priorSetup) {
    $checks.Add("Published $($manifest.previousVersion) setup upgrades in place to $installerVersion and retains its sentinel task")
  } else {
    $checks.Add('In-place setup preserves a populated database byte-for-byte and retains its sentinel task')
  }

  if ($priorPortable) {
    Stop-TestCompanions
    [SandboxSQLite]::Execute($portableDb,$sentinelSql)
    $prePortable = (Get-FileHash -LiteralPath $portableDb -Algorithm SHA256).Hash
    $previousBundle = (Resolve-Path -LiteralPath $portable).Path
    if (!$previousBundle.StartsWith($work + '\',[StringComparison]::OrdinalIgnoreCase)) {
      throw 'The previous portable bundle is outside its disposable test directory.'
    }
    Move-Item -LiteralPath $previousBundle -Destination (Join-Path $work 'Retained Previous Portable')
    Expand-Archive -LiteralPath $candidatePortable -DestinationPath $portableParent
    if ((Get-FileHash -LiteralPath $portableDb -Algorithm SHA256).Hash -ne $prePortable) { throw 'Same-path portable replacement changed existing database bytes.' }
    Test-Profile $profiles[1] -CaptureUpdatePanel:$manifest.captureSoftwareUpdates
    if ([SandboxSQLite]::Scalar($portableDb,$sentinelQuery) -ne 'Synthetic upgrade sentinel') { throw 'Portable upgrade lost the sentinel task.' }
    $checks.Add("Published $($manifest.previousVersion) portable upgrades at the exact original path and retains its sentinel task")
  }
  $checks.Add("Installer and path-with-spaces portable open separate schema-$($manifest.schemaVersion), $($manifest.tableCount)-table profiles with integrity OK")
  foreach ($item in $profiles) {
    if ($item.widgetBefore) {
      $settings = Read-WidgetPreferences $item
      if ($settings.backgroundOpacity -ne $item.widgetBefore.backgroundOpacity -or
          $settings.launchAtSignIn -ne $item.widgetBefore.launchAtSignIn) {
        throw 'The upgraded companion changed its predecessor widget preference.'
      }
    }
    if ($item.draftSlots) {
      $after = Get-DraftSlots $item
      $expectedSlots = $item.draftSlots
      if ($after.Count -ne $expectedSlots.Count -or @($expectedSlots.Keys | Where-Object { $after[$_] -ne $expectedSlots[$_] }).Count) {
        throw 'The previous Smart Import draft slots changed during upgrade.'
      }
      $db = Join-Path $item.profile 'life_manager.sqlite'
      $draftTask = (Get-Content -Raw -LiteralPath $draftFixture | ConvertFrom-Json).tasks[0].title.Replace("'","''")
      if ([SandboxSQLite]::Scalar($db,'SELECT count(*) FROM smart_import_receipts') -ne '0' -or
          [SandboxSQLite]::Scalar($db,"SELECT count(*) FROM tasks WHERE title='$draftTask'") -ne '0') {
        throw 'The previous Smart Import draft was applied during upgrade.'
      }
      $checks.Add('The previous Smart Import draft remains unchanged and unapplied after opening the upgraded app')
    }
  }
  if ($isBridge) { $checks.Add('Both profiles retain their native widget preferences') }
  if ($manifest.verificationOnly -or $manifest.smartImport) {
    if (!(Test-SmartImportAssociation)) { throw 'Smart Import Open with registration did not match the installed app.' }
    $checks.Add('Enabled installer registers the correct Open with program and quoted delivery command')
  }
  Stop-TestCompanions
  $widget = Start-Process -FilePath (Join-Path $portable 'TodorbitWidget.exe') -ArgumentList '--self-test' -Wait -PassThru -WindowStyle Hidden
  if ($widget.ExitCode -ne 0) { throw 'Packaged widget self-test failed.' }
  $checks.Add('Packaged native widget self-test succeeds')
  $before = (Get-FileHash -LiteralPath $installedDb -Algorithm SHA256).Hash
  $uninstall = Start-Process -FilePath (Join-Path $installed 'unins000.exe') -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART') -Wait -PassThru -WindowStyle Hidden
  if ($uninstall.ExitCode -ne 0 -or (Test-Path -LiteralPath $key) -or (Get-FileHash -LiteralPath $installedDb -Algorithm SHA256).Hash -ne $before) { throw 'Uninstall/profile preservation check failed.' }
  if ($manifest.verificationOnly -or $manifest.smartImport) {
    if ((Test-Path -LiteralPath $progIdKey) -or
        ((Test-Path -LiteralPath $extensionKey) -and (Get-Item -LiteralPath $extensionKey).GetValueNames() -ccontains $progId)) {
      throw 'Uninstall retained Smart Import registration.'
    }
    $checks.Add('Uninstall removes the Smart Import Open with entry and ProgID')
  }
  Install-Setup $candidateSetup $installerVersion
  $checks.Add('Uninstall removes registration while preserving database bytes; reinstall succeeds')
  $status = 'PASS'
} catch {
  # There are no OAuth calls or credentials in this smoke runner. Still emit
  # only the stage/type, never application stdout, account labels or token data.
  $failure = @{ type=$_.Exception.GetType().Name; line=$_.InvocationInfo.ScriptLineNumber }
  $checks.Add('Stopped: ' + $failure.type + ' at runner line ' + $failure.line)
} finally {
  @{
    status=$status; checks=@($checks); failure=$failure; gui='UNVERIFIED'; google='UNVERIFIED'; cleanWindowsIdentity=$true
    candidateVersion=$manifest.version; previousVersion=$manifest.previousVersion; requireWorkspaceAnchors=$isBridge
    sha256=$manifest.hashes; startupReadinessTimings=$openTimes.ToArray()
    softwareUpdatesCapture=if (!$manifest.captureSoftwareUpdates) {
      'NOT REQUESTED'
    } elseif ($captureFailure) {
      $captureFailure
    } elseif (Test-Path -LiteralPath 'C:\TodorbitResults\windows-software-updates.png' -PathType Leaf) {
      'windows-software-updates.png'
    } else {
      'NOT EXECUTED'
    }
  } | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath 'C:\TodorbitResults\acceptance.json' -Encoding UTF8
}
Write-Host "Sandbox process/schema smoke: $status. See C:\TodorbitResults\acceptance.json."
Write-Host 'Manual GUI/OAuth checks are still required. No user tokens were copied into this VM.'
Write-Host "Installer: $installed\Todorbit.exe"
Write-Host "Portable: $portable\Todorbit.exe"
if (!$manifest.verificationOnly -and !$manifest.previousVersion) { Read-Host 'Press Enter to close this report; keep Sandbox open for manual acceptance' }
