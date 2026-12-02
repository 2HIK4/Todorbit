param([long]$Window, [uint32]$ProcessId)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
Add-Type -Path (Join-Path $PSScriptRoot 'WindowsAccessibility.cs') -ReferencedAssemblies Accessibility
$request = ConvertFrom-Json ([Console]::In.ReadToEnd())
$deadline = [Diagnostics.Stopwatch]::StartNew()
do {
    $result = [TodorbitWindowsAccessibility]::Query(
        [IntPtr]$Window, $ProcessId, $request.label, $request.role,
        $request.scope, $request.action, $request.values, $request.limit
    )
    if ($result.Available -and (
        !$request.label -or $result.Elements.Length -gt 0
    )) { break }
    Start-Sleep -Milliseconds 150
} while ($deadline.Elapsed.TotalSeconds -lt $request.wait)
ConvertTo-Json -InputObject $result -Depth 6 -Compress
