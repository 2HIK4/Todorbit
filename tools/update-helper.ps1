param(
  [ValidateSet('installed', 'portable')][string]$Mode,
  [Parameter(Mandatory)][string]$Package,
  [Parameter(Mandatory)][string]$Target,
  [Parameter(Mandatory)][string]$Digest,
  [Parameter(Mandatory)][long]$Size,
  [Parameter(Mandatory)][int]$ParentPid,
  [Parameter(Mandatory)][string]$ReadyFile,
  [Parameter(Mandatory)][string]$ExpectedVersion,
  [switch]$ShowErrors,
  [switch]$Dev,
  [switch]$NoRestart,
  [switch]$SignedFeed,
  [int]$ExpectedBuild = 0,
  [string]$Stage = ''
)

$ErrorActionPreference = 'Stop'
$status = Join-Path (Split-Path -Parent $Package) 'last-install-result.txt'
$rollback = ''
$replacementStarted = $false
$exeName = if ($Dev) { 'TodorbitDev' } else { 'Todorbit' }
$installId = if ($Dev) { '{96D8248D-BD28-46BB-A5E0-A910E0EF36AF}' } else { '{8C3E7B4A-17A4-42D7-8C45-EBB4C79B6941}' }
$exeFile = "$exeName.exe"
$mutexName = "Local\$($exeName)UpdateHandoff"
$handedOff = $false
$updateMutex = $null
$ownsUpdateMutex = $false
try {
  $packagePath = [IO.Path]::GetFullPath($Package)
  $targetPath = [IO.Path]::GetFullPath($Target).TrimEnd('\')
  if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) {
    throw 'The staged package is missing.'
  }
  $stream = [IO.File]::OpenRead($packagePath)
  try {
    $hasher = [Security.Cryptography.SHA256]::Create()
    try {
      $actualDigest = [BitConverter]::ToString($hasher.ComputeHash($stream)).Replace('-', '')
    } finally {
      $hasher.Dispose()
    }
  } finally {
    $stream.Dispose()
  }
  if ((Get-Item -LiteralPath $packagePath).Length -ne $Size -or
      $actualDigest -ine $Digest) {
    throw 'The staged package changed after verification.'
  }
  if (-not (Test-Path -LiteralPath (Join-Path $targetPath $exeFile) -PathType Leaf)) {
    throw 'The current Todorbit installation is missing.'
  }
  if ($Mode -eq 'installed') {
    if ([IO.Path]::GetExtension($packagePath) -ine '.exe') {
      throw 'Installed updates require the verified setup executable.'
    }
    $registration = Get-ItemProperty -LiteralPath "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\${installId}_is1" -ErrorAction SilentlyContinue
    if (-not $registration -or
        [IO.Path]::GetFullPath($registration.InstallLocation).TrimEnd('\') -ine $targetPath) {
      throw 'This copy is not the registered Todorbit installation. The existing installation was left in place.'
    }
  }
  $appPath = Join-Path $targetPath $exeFile
  $updateMutex = [System.Threading.Mutex]::new($false, $mutexName)
  $ownsUpdateMutex = $updateMutex.WaitOne(0)
  if (-not $ownsUpdateMutex) {
    throw 'Another Todorbit update is already running. Wait for it to finish, then retry.'
  }
  for ($attempt = 0; $attempt -lt 20; $attempt++) {
    $otherApps = @(Get-Process -Name $exeName -ErrorAction SilentlyContinue | Where-Object {
      try {
        $_.Id -ne $ParentPid -and $_.Path -and
          [IO.Path]::GetFullPath($_.Path) -ieq $appPath
      } catch { $false }
    })
    if ($otherApps.Count -eq 0) { break }
    Start-Sleep -Milliseconds 100
  }
  if ($otherApps.Count -gt 0) {
    $ids = ($otherApps | ForEach-Object { $_.Id }) -join ', '
    throw "Another Todorbit process is using this installation (PID $ids). Close it and retry."
  }
  # The app must observe this file before closing. Without the handshake a
  # failed PowerShell startup leaves no visible explanation or recovery path.
  Set-Content -LiteralPath $ReadyFile -Value 'Helper ready.'
  $oldProcess = Get-Process -Id $ParentPid -ErrorAction SilentlyContinue
  if ($SignedFeed -and $oldProcess) {
    $exitDeadline = (Get-Date).AddSeconds(90)
    while (-not $oldProcess.HasExited) {
      if (Test-Path -LiteralPath "$ReadyFile.cancelled" -PathType Leaf) {
        Remove-Item -LiteralPath "$ReadyFile.cancelled"
        throw 'Todorbit deferred the update.'
      }
      if ((Get-Date) -ge $exitDeadline) { throw 'Todorbit did not exit before the update deadline.' }
      Start-Sleep -Milliseconds 100
    }
  } elseif ($oldProcess) {
    $oldProcess | Wait-Process -Timeout 90
  }
  for ($attempt = 0; $attempt -lt 20; $attempt++) {
    $apps = @(Get-Process -Name $exeName -ErrorAction SilentlyContinue | Where-Object {
      try { $_.Path -and [IO.Path]::GetFullPath($_.Path) -ieq $appPath } catch { $false }
    })
    if ($apps.Count -eq 0) { break }
    Start-Sleep -Milliseconds 100
  }
  if ($apps.Count -gt 0) {
    $ids = ($apps | ForEach-Object { $_.Id }) -join ', '
    throw "A Todorbit process started during the update handoff (PID $ids). Close it and retry."
  }
  $handedOff = $true
  if ($SignedFeed) {
    $authorizationPath = "$ReadyFile.authorized"
    if (-not (Test-Path -LiteralPath $authorizationPath -PathType Leaf)) {
      throw 'The app did not finish closing its local data. No update was installed.'
    }
    Remove-Item -LiteralPath $authorizationPath
    $digestAfterExit = (Get-FileHash -LiteralPath $packagePath -Algorithm SHA256).Hash
    if ((Get-Item -LiteralPath $packagePath).Length -ne $Size -or $digestAfterExit -ine $Digest) {
      throw 'The staged package changed after handoff.'
    }
  }
  # The widget is a separate process and can keep files in the bundle locked
  # after its IPC exit command has returned.
  $widgetPath = Join-Path $targetPath 'TodorbitWidget.exe'
  $widgetDeadline = (Get-Date).AddSeconds(15)
  do {
    $widgets = @(Get-Process -Name TodorbitWidget -ErrorAction SilentlyContinue | Where-Object {
      try { $_.Path -and [IO.Path]::GetFullPath($_.Path) -ieq $widgetPath } catch { $false }
    })
    if ($widgets.Count -eq 0) { break }
    Start-Sleep -Milliseconds 250
  } while ((Get-Date) -lt $widgetDeadline)
  if ($widgets.Count -gt 0) {
    throw 'The native widget did not close. The existing installation was left in place.'
  }
  if ($Mode -eq 'installed') {
    $installerLog = Join-Path (Split-Path -Parent $packagePath) 'installer.log'
    $setup = Start-Process -FilePath $packagePath -ArgumentList @('/SILENT', '/NORESTART', '/CLOSEAPPLICATIONS', ('/LOG="' + $installerLog + '"')) -PassThru -Wait
    if ($setup.ExitCode -ne 0) {
      $reason = switch ($setup.ExitCode) {
        { $_ -in 2, 5 } { 'Installation was canceled.'; break }
        8 { 'Windows must restart before installation can continue.'; break }
        7 { 'Windows could not prepare this installation.'; break }
        default { 'The installer could not complete.' }
      }
      throw "$reason Installer exit code $($setup.ExitCode). See installer.log for details."
    }
  } else {
    if ([IO.Path]::GetExtension($packagePath) -ine '.zip') {
      throw 'Portable updates require the verified ZIP.'
    }
    $stagePath = [IO.Path]::GetFullPath($Stage).TrimEnd('\')
    $parent = [IO.Path]::GetDirectoryName($targetPath)
    if ([IO.Path]::GetDirectoryName($stagePath) -ine $parent -or
        $stagePath -ieq $targetPath -or
        -not (Test-Path -LiteralPath (Join-Path $stagePath $exeFile) -PathType Leaf) -or
        -not (Test-Path -LiteralPath (Join-Path $stagePath 'PORTABLE-MODE') -PathType Leaf)) {
      throw 'The staged portable folder is invalid.'
    }
    $rollback = Join-Path $parent ('.todorbit-rollback-' + [guid]::NewGuid().ToString('N'))
    Move-Item -LiteralPath $targetPath -Destination $rollback
    try {
      Move-Item -LiteralPath $stagePath -Destination $targetPath
    } catch {
      Move-Item -LiteralPath $rollback -Destination $targetPath
      throw
    }
  }
  try {
    $installedVersion = [Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path $targetPath $exeFile)).ProductVersion
    if ($installedVersion -ne $ExpectedVersion -and
        -not $installedVersion.StartsWith($ExpectedVersion + '+')) {
      throw "Installed version $installedVersion does not match expected $ExpectedVersion."
    }
    if ($SignedFeed) {
      $info = [Diagnostics.FileVersionInfo]::GetVersionInfo($appPath)
      $expectedProduct = if ($Dev) { 'Todorbit Dev' } else { 'Todorbit' }
      if ($info.FilePrivatePart -ne $ExpectedBuild -or $info.ProductName -cne $expectedProduct) {
        throw 'Installed application identity or build number differs from the approved update.'
      }
    }
    if (-not $NoRestart) {
      $started = Start-Process -FilePath (Join-Path $targetPath $exeFile) -ArgumentList '--update-restart' -WorkingDirectory $targetPath -PassThru
      $replacementStarted = $true
      Start-Sleep -Seconds 3
      $started.Refresh()
      if ($started.HasExited) {
        throw "Updated Todorbit exited immediately (code $($started.ExitCode))."
      }
    }
  } catch {
    if ($Mode -eq 'portable' -and (-not $SignedFeed -or -not $replacementStarted) -and $rollback -and
        (Test-Path -LiteralPath $rollback -PathType Container)) {
      $failed = Join-Path ([IO.Path]::GetDirectoryName($targetPath)) ('.todorbit-failed-' + [guid]::NewGuid().ToString('N'))
      Move-Item -LiteralPath $targetPath -Destination $failed
      Move-Item -LiteralPath $rollback -Destination $targetPath
    }
    throw
  }
  Set-Content -LiteralPath $status -Value "Update installed: $installedVersion."
} catch {
  $failureMessage = $_.Exception.Message
  Set-Content -LiteralPath $status -Value ('Update failed: ' + $failureMessage)
  if (-not $NoRestart -and -not ($SignedFeed -and $replacementStarted) -and $targetPath -and
      (Test-Path -LiteralPath (Join-Path $targetPath $exeFile) -PathType Leaf)) {
    try {
      $running = @(Get-Process -Name $exeName -ErrorAction SilentlyContinue | Where-Object {
        try { $_.Path -and [IO.Path]::GetFullPath($_.Path) -ieq (Join-Path $targetPath $exeFile) } catch { $false }
      })
      if ($running.Count -eq 0) {
        Start-Process -FilePath (Join-Path $targetPath $exeFile) -ArgumentList '--update-restart' -WorkingDirectory $targetPath | Out-Null
      }
    } catch {}
  }
  if ($ShowErrors -and $handedOff) {
    try {
      Add-Type -AssemblyName System.Windows.Forms
      [System.Windows.Forms.MessageBox]::Show(
        "Update failed: $failureMessage`r`n`r`n" +
        'Todorbit attempted to reopen the available installation. ' +
        'Open Settings > Software Updates to retry. If Todorbit does not open, ' +
        'run a verified installer manually and keep the profile data untouched.',
        'Todorbit update failed',
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error) | Out-Null
    } catch {}
  }
  exit 1
} finally {
  if ($ownsUpdateMutex) { $updateMutex.ReleaseMutex() }
  if ($updateMutex) { $updateMutex.Dispose() }
}
