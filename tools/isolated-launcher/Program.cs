#nullable enable

using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

return LauncherApp.Run(args);

internal static partial class LauncherApp
{
  private static readonly JsonSerializerOptions JsonOptions = new() { WriteIndented = false };

  [GeneratedRegex(@"^Todorbit isolated GUI [0-9a-f]{32}$", RegexOptions.CultureInvariant)]
  private static partial Regex TemporaryProfilePattern();

  [GeneratedRegex(@"^[a-z0-9][a-z0-9_-]{0,63}$", RegexOptions.CultureInvariant)]
  private static partial Regex PersistentSessionPattern();

  public static int Run(string[] args)
  {
    var repository = Path.GetFullPath(Path.Combine(
      AppContext.BaseDirectory, "..", "..", "..", "..", ".."));

    if (args.Length > 0 && args[0] == "--list")
    {
      if (args.Length != 1)
        throw new ArgumentException("Usage: --list");
      Console.WriteLine(JsonSerializer.Serialize(ListPersistentSessions(), JsonOptions));
      return 0;
    }

    if (args.Length > 0 && args[0] == "--inspect")
    {
      if (args.Length != 2)
        throw new ArgumentException("Usage: --inspect <profile-path-or-session-id>");
      var target = ResolveTargetProfile(args[1], repository);
      Console.WriteLine(JsonSerializer.Serialize(InspectProfile(target, expectedExe: null), JsonOptions));
      return 0;
    }

    if (args.Length > 0 && args[0] == "--cleanup")
    {
      if (args.Length != 2)
        throw new ArgumentException("Usage: --cleanup <profile-path-or-session-id>");
      var target = ResolveTargetProfile(args[1], repository);
      CleanupProfile(target);
      Console.WriteLine(JsonSerializer.Serialize(new { Cleaned = true, Profile = target }, JsonOptions));
      return 0;
    }

    var options = ParseLaunchOptions(args, repository);
    if (!File.Exists(options.Application))
      throw new FileNotFoundException("Staged executable not found.", options.Application);

    var exeSha256 = ComputeSha256(options.Application);
    string profile;
    string lifecycle;
    string sessionId;

    if (options.ResumeTarget is not null)
    {
      profile = ResolveTargetProfile(options.ResumeTarget, repository);
      ValidateExistingProfile(profile, options.Application, exeSha256, out lifecycle, out sessionId);
    }
    else if (options.Persistent)
    {
      lifecycle = "persistent";
      sessionId = options.SessionName ?? $"session-{Guid.NewGuid():N}";
      if (!PersistentSessionPattern().IsMatch(sessionId))
        throw new ArgumentException("Persistent session name must match ^[a-z0-9][a-z0-9_-]{0,63}$.");
      var persistentRoot = GetPersistentRoot();
      EnsureDirectoryNoReparse(persistentRoot);
      profile = Path.Combine(persistentRoot, sessionId);
      if (Directory.Exists(profile) || File.Exists(profile))
        throw new InvalidOperationException(
          $"Persistent profile '{sessionId}' already exists at '{profile}'. Use --resume instead of overwriting.");
      CreateOwnedProfile(profile, options.Application, exeSha256, lifecycle, sessionId, repository);
    }
    else
    {
      lifecycle = "temporary";
      sessionId = Guid.NewGuid().ToString("N");
      var tempRoot = GetTempRoot();
      profile = Path.Combine(tempRoot, "Todorbit isolated GUI " + sessionId);
      CreateOwnedProfile(profile, options.Application, exeSha256, lifecycle, sessionId, repository);
    }

    var roaming = Path.Combine(profile, "Roaming");
    var local = Path.Combine(profile, "Local");
    Directory.CreateDirectory(roaming);
    Directory.CreateDirectory(local);

    var receipt = LaunchDetached(options.Application, profile, roaming, local, lifecycle, sessionId, exeSha256);
    var receiptJson = JsonSerializer.Serialize(receipt, JsonOptions);
    File.WriteAllText(Path.Combine(profile, "launcher-receipt.json"), receiptJson);
    Console.WriteLine(receiptJson);
    return 0;
  }

  private static LaunchOptions ParseLaunchOptions(string[] args, string repository)
  {
    if (args.Length == 0)
    {
      var defaultExe = Path.Combine(
        repository, "build", "windows", "x64", "runner", "Release", "Todorbit.exe");
      return new LaunchOptions(defaultExe, Persistent: false, SessionName: null, ResumeTarget: null);
    }

    var buildLog = Path.Combine(repository, ".buildlog") + Path.DirectorySeparatorChar;
    var application = Path.GetFullPath(args[0], repository);
    if (!application.StartsWith(buildLog, StringComparison.OrdinalIgnoreCase) ||
        !Path.GetFileName(application).Equals("Todorbit.exe", StringComparison.OrdinalIgnoreCase))
      throw new ArgumentException("Stage Todorbit.exe inside this worktree's .buildlog.");

    var persistent = false;
    string? sessionName = null;
    string? resumeTarget = null;

    for (var i = 1; i < args.Length; i++)
    {
      switch (args[i])
      {
        case "--persistent":
          persistent = true;
          break;
        case "--name":
          if (i + 1 >= args.Length)
            throw new ArgumentException("--name requires a session identifier.");
          sessionName = args[++i];
          break;
        case "--resume":
          if (i + 1 >= args.Length)
            throw new ArgumentException("--resume requires a profile path or persistent session identifier.");
          resumeTarget = args[++i];
          break;
        default:
          throw new ArgumentException(
            "Supply a staged Todorbit.exe path and optionally --persistent [--name <id>] or --resume <profile>.");
      }
    }

    if (resumeTarget is not null && (persistent || sessionName is not null))
      throw new ArgumentException("--resume cannot be combined with --persistent or --name.");
    if (sessionName is not null && !persistent)
      throw new ArgumentException("--name requires --persistent.");

    return new LaunchOptions(application, persistent, sessionName, resumeTarget);
  }

  private static string GetTempRoot() =>
    Path.TrimEndingDirectorySeparator(Path.GetFullPath(Path.GetTempPath()));

  private static string GetPersistentRoot()
  {
    var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    if (string.IsNullOrWhiteSpace(localAppData))
      throw new InvalidOperationException("LOCALAPPDATA is not configured.");
    return Path.TrimEndingDirectorySeparator(
      Path.GetFullPath(Path.Combine(localAppData, "TodorbitDev", "TDAT", "profiles")));
  }

  private static string ResolveTargetProfile(string target, string repository)
  {
    if (string.IsNullOrWhiteSpace(target))
      throw new ArgumentException("Profile path or session identifier must not be empty.");

    if (!target.Contains(Path.DirectorySeparatorChar) &&
        !target.Contains(Path.AltDirectorySeparatorChar) &&
        PersistentSessionPattern().IsMatch(target))
    {
      return Path.Combine(GetPersistentRoot(), target);
    }

    return Path.TrimEndingDirectorySeparator(Path.GetFullPath(target, repository));
  }

  private static void ValidateProfileLocation(string profile, out string lifecycle, out string sessionId)
  {
    RejectProductionPaths(profile);

    var parent = Path.GetDirectoryName(profile);
    var leaf = Path.GetFileName(profile);
    var tempRoot = GetTempRoot();
    var persistentRoot = GetPersistentRoot();

    if (string.Equals(parent, tempRoot, StringComparison.OrdinalIgnoreCase) &&
        TemporaryProfilePattern().IsMatch(leaf))
    {
      lifecycle = "temporary";
      sessionId = leaf["Todorbit isolated GUI ".Length..];
      return;
    }

    if (string.Equals(parent, persistentRoot, StringComparison.OrdinalIgnoreCase) &&
        PersistentSessionPattern().IsMatch(leaf))
    {
      lifecycle = "persistent";
      sessionId = leaf;
      return;
    }

    throw new ArgumentException(
      $"Resume a profile created by this launcher for the same staged executable. '{profile}' is outside the allowed isolated profile roots.");
  }

  private static void RejectProductionPaths(string profile)
  {
    var appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
    var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    var forbidden = new List<string>();
    if (!string.IsNullOrWhiteSpace(appData))
    {
      forbidden.Add(Path.Combine(appData, "TodoPilot"));
      forbidden.Add(Path.Combine(appData, "Life Manager"));
    }
    if (!string.IsNullOrWhiteSpace(localAppData))
    {
      forbidden.Add(Path.Combine(localAppData, "TodoPilot"));
      forbidden.Add(Path.Combine(localAppData, "Todorbit"));
    }
    foreach (var prefix in forbidden)
    {
      var normalized = Path.TrimEndingDirectorySeparator(Path.GetFullPath(prefix));
      if (profile.Equals(normalized, StringComparison.OrdinalIgnoreCase) ||
          profile.StartsWith(normalized + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase))
      {
        throw new InvalidOperationException($"Refusing to access production profile path: '{profile}'.");
      }
    }
  }

  private static void CreateOwnedProfile(
    string profile, string application, string exeSha256, string lifecycle, string sessionId, string repository)
  {
    RejectProductionPaths(profile);
    Directory.CreateDirectory(profile);
    RejectReparsePoint(profile);
    var marker = Path.Combine(profile, "launcher-owner.txt");
    File.WriteAllText(marker, application, new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));

    var meta = new ProfileMetadata(
      Version: 1,
      Lifecycle: lifecycle,
      SessionId: sessionId,
      Profile: profile,
      Executable: application,
      ExecutableSha256: exeSha256,
      Worktree: repository,
      CreatedAtUtc: DateTime.UtcNow.ToString("O"));
    File.WriteAllText(
      Path.Combine(profile, "launcher-meta.json"),
      JsonSerializer.Serialize(meta, JsonOptions),
      new UTF8Encoding(encoderShouldEmitUTF8Identifier: false));
  }

  private static void ValidateExistingProfile(
    string profile, string application, string exeSha256, out string lifecycle, out string sessionId)
  {
    ValidateProfileLocation(profile, out lifecycle, out sessionId);

    if (!Directory.Exists(profile))
      throw new ArgumentException(
        $"Resume a profile created by this launcher for the same staged executable. Profile directory does not exist: '{profile}'.");

    var marker = Path.Combine(profile, "launcher-owner.txt");
    if (!File.Exists(marker))
      throw new ArgumentException(
        $"Resume a profile created by this launcher for the same staged executable. Missing ownership marker at '{marker}'.");

    var roaming = Path.Combine(profile, "Roaming");
    var local = Path.Combine(profile, "Local");
    if (!Directory.Exists(roaming) || !Directory.Exists(local))
      throw new InvalidOperationException(
        $"Profile '{profile}' is incomplete (missing Roaming or Local directory).");

    var pathsToCheck = new List<string> { profile, marker, roaming, local };
    var metaPath = Path.Combine(profile, "launcher-meta.json");
    var receiptPath = Path.Combine(profile, "launcher-receipt.json");
    if (File.Exists(metaPath)) pathsToCheck.Add(metaPath);
    if (File.Exists(receiptPath)) pathsToCheck.Add(receiptPath);
    if (lifecycle == "persistent")
      RejectReparsePoint(GetPersistentRoot());
    foreach (var path in pathsToCheck)
      RejectReparsePoint(path);

    var ownerExe = File.ReadAllText(marker).Trim();
    if (!string.Equals(ownerExe, application, StringComparison.OrdinalIgnoreCase))
      throw new ArgumentException(
        $"Resume a profile created by this launcher for the same staged executable. Profile '{profile}' is owned by '{ownerExe}', not '{application}'.");

    if (File.Exists(metaPath))
    {
      var meta = JsonSerializer.Deserialize<ProfileMetadata>(File.ReadAllText(metaPath))
        ?? throw new InvalidOperationException($"Corrupt launcher metadata in '{metaPath}'.");
      if (!string.Equals(meta.Executable, application, StringComparison.OrdinalIgnoreCase))
        throw new ArgumentException(
          $"Resume a profile created by this launcher for the same staged executable. Metadata executable '{meta.Executable}' does not match '{application}'.");
      if (!string.Equals(meta.ExecutableSha256, exeSha256, StringComparison.OrdinalIgnoreCase))
        throw new ArgumentException(
          $"Resume a profile created by this launcher for the same staged executable. Staged executable hash '{exeSha256}' does not match owner hash '{meta.ExecutableSha256}'.");
    }

    if (TryGetRunningProcess(profile, out var runningPid))
      throw new InvalidOperationException(
        $"Todorbit is already running for profile '{profile}' (PID {runningPid}). Close the existing instance before resuming.");
  }

  private static bool TryGetRunningProcess(string profile, out int runningPid)
  {
    runningPid = 0;
    var receiptPath = Path.Combine(profile, "launcher-receipt.json");
    if (!File.Exists(receiptPath))
      return false;

    LaunchReceipt? receipt;
    try
    {
      receipt = JsonSerializer.Deserialize<LaunchReceipt>(File.ReadAllText(receiptPath));
    }
    catch (JsonException)
    {
      return false;
    }

    if (receipt is null || receipt.ProcessId <= 0)
      return false;

    try
    {
      using var process = Process.GetProcessById(receipt.ProcessId);
      if (process.HasExited)
        return false;
      if (!string.IsNullOrEmpty(receipt.ProcessStartTimeUtc) &&
          DateTime.TryParse(receipt.ProcessStartTimeUtc, out var expectedStart))
      {
        var delta = Math.Abs((process.StartTime.ToUniversalTime() - expectedStart.ToUniversalTime()).TotalSeconds);
        if (delta > 5)
          return false;
      }
      runningPid = process.Id;
      return true;
    }
    catch (ArgumentException)
    {
      return false;
    }
    catch (InvalidOperationException)
    {
      return false;
    }
    catch (Win32Exception)
    {
      return false;
    }
  }

  private static IReadOnlyList<ProfileInspection> ListPersistentSessions()
  {
    var root = GetPersistentRoot();
    if (!Directory.Exists(root))
      return [];

    RejectReparsePoint(root);
    var results = new List<ProfileInspection>();
    foreach (var dir in Directory.GetDirectories(root).OrderBy(d => d, StringComparer.OrdinalIgnoreCase))
    {
      var leaf = Path.GetFileName(dir);
      if (PersistentSessionPattern().IsMatch(leaf))
        results.Add(InspectProfile(dir, expectedExe: null));
    }
    return results;
  }

  private static ProfileInspection InspectProfile(string profile, string? expectedExe)
  {
    ValidateProfileLocation(profile, out var lifecycle, out var sessionId);
    var exists = Directory.Exists(profile);
    var marker = Path.Combine(profile, "launcher-owner.txt");
    var metaPath = Path.Combine(profile, "launcher-meta.json");
    var hasMarker = exists && File.Exists(marker);
    var hasRoaming = exists && Directory.Exists(Path.Combine(profile, "Roaming"));
    var hasLocal = exists && Directory.Exists(Path.Combine(profile, "Local"));
    string? ownerExe = hasMarker ? File.ReadAllText(marker).Trim() : null;
    string? ownerSha = null;
    string? createdAtUtc = null;
    if (exists && File.Exists(metaPath))
    {
      var meta = JsonSerializer.Deserialize<ProfileMetadata>(File.ReadAllText(metaPath));
      if (meta is not null)
      {
        ownerSha = meta.ExecutableSha256;
        createdAtUtc = meta.CreatedAtUtc;
      }
    }
    var runningPid = 0;
    var isRunning = exists && TryGetRunningProcess(profile, out runningPid);
    var exeMatches = expectedExe is null
      ? (bool?)null
      : string.Equals(ownerExe, expectedExe, StringComparison.OrdinalIgnoreCase);

    return new ProfileInspection(
      Profile: profile,
      Lifecycle: lifecycle,
      SessionId: sessionId,
      Exists: exists,
      HasOwnerMarker: hasMarker,
      HasRoaming: hasRoaming,
      HasLocal: hasLocal,
      OwnerExecutable: ownerExe,
      OwnerExecutableSha256: ownerSha,
      CreatedAtUtc: createdAtUtc,
      IsRunning: isRunning,
      RunningPid: isRunning ? runningPid : null,
      ExecutableMatches: exeMatches);
  }

  private static void CleanupProfile(string profile)
  {
    ValidateProfileLocation(profile, out _, out _);
    if (!Directory.Exists(profile))
      throw new ArgumentException($"Profile directory does not exist: '{profile}'.");

    if (TryGetRunningProcess(profile, out var runningPid))
      throw new InvalidOperationException(
        $"Cannot clean up active profile '{profile}' while PID {runningPid} is running.");

    var marker = Path.Combine(profile, "launcher-owner.txt");
    if (!File.Exists(marker))
      throw new ArgumentException(
        $"Refusing cleanup without launcher-owner.txt ownership marker in '{profile}'.");

    RejectReparseTree(profile);
    Directory.Delete(profile, recursive: true);
  }

  private static void EnsureDirectoryNoReparse(string path)
  {
    Directory.CreateDirectory(path);
    RejectReparsePoint(path);
  }

  private static void RejectReparsePoint(string path)
  {
    if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
      throw new InvalidOperationException($"The isolated profile must use ordinary local paths: '{path}'.");
  }

  private static void RejectReparseTree(string root)
  {
    RejectReparsePoint(root);
    foreach (var dir in Directory.GetDirectories(root, "*", SearchOption.AllDirectories))
      RejectReparsePoint(dir);
    foreach (var file in Directory.GetFiles(root, "*", SearchOption.AllDirectories))
      RejectReparsePoint(file);
  }

  private static string ComputeSha256(string filePath)
  {
    using var stream = File.OpenRead(filePath);
    return Convert.ToHexStringLower(SHA256.HashData(stream));
  }

  private static LaunchReceipt LaunchDetached(
    string application,
    string profile,
    string roaming,
    string local,
    string lifecycle,
    string sessionId,
    string exeSha256)
  {
    var environment = new SortedDictionary<string, string>(StringComparer.OrdinalIgnoreCase);
    foreach (System.Collections.DictionaryEntry entry in Environment.GetEnvironmentVariables())
    {
      if (entry.Key is string k && entry.Value is string v)
        environment[k] = v;
    }
    environment["APPDATA"] = roaming;
    environment["LOCALAPPDATA"] = local;
    environment["TODOPILOT_ISOLATED_PROFILE"] = profile;

    var envBlock = new StringBuilder();
    foreach (var kv in environment)
      envBlock.Append(kv.Key).Append('=').Append(kv.Value).Append('\0');
    envBlock.Append('\0');

    var startupInfo = new NativeMethods.STARTUPINFO
    {
      cb = Marshal.SizeOf<NativeMethods.STARTUPINFO>(),
      dwFlags = NativeMethods.STARTF_USESHOWWINDOW,
      wShowWindow = NativeMethods.SW_SHOWNORMAL,
    };
    var commandLine = new StringBuilder($"\"{application}\"");
    const uint creationFlags =
      NativeMethods.DETACHED_PROCESS |
      NativeMethods.CREATE_NEW_PROCESS_GROUP |
      NativeMethods.CREATE_UNICODE_ENVIRONMENT;

    if (!NativeMethods.CreateProcessW(
      application,
      commandLine,
      IntPtr.Zero,
      IntPtr.Zero,
      false,
      creationFlags,
      envBlock.ToString(),
      Path.GetDirectoryName(application)!,
      ref startupInfo,
      out var processInfo))
    {
      throw new Win32Exception(Marshal.GetLastWin32Error(), "Todorbit did not start.");
    }

    try
    {
      using var process = Process.GetProcessById((int)processInfo.dwProcessId);
      try
      {
        process.WaitForInputIdle(5000);
      }
      catch (InvalidOperationException)
      {
        // Restricted desktop or early initialization falls through to liveness check.
      }
      if (process.HasExited)
        throw new InvalidOperationException($"Todorbit exited immediately with code {process.ExitCode}.");

      var startUtc = process.StartTime.ToUniversalTime().ToString("O");
      return new LaunchReceipt(
        ProcessId: process.Id,
        ProcessStartTimeUtc: startUtc,
        Profile: profile,
        Lifecycle: lifecycle,
        SessionId: sessionId,
        Executable: application,
        ExecutableSha256: exeSha256);
    }
    finally
    {
      if (processInfo.hThread != IntPtr.Zero) NativeMethods.CloseHandle(processInfo.hThread);
      if (processInfo.hProcess != IntPtr.Zero) NativeMethods.CloseHandle(processInfo.hProcess);
    }
  }

  private sealed record LaunchOptions(
    string Application, bool Persistent, string? SessionName, string? ResumeTarget);

  private sealed record ProfileMetadata(
    int Version,
    string Lifecycle,
    string SessionId,
    string Profile,
    string Executable,
    string ExecutableSha256,
    string Worktree,
    string CreatedAtUtc);

  private sealed record LaunchReceipt(
    int ProcessId,
    string ProcessStartTimeUtc,
    string Profile,
    string Lifecycle,
    string SessionId,
    string Executable,
    string ExecutableSha256);

  private sealed record ProfileInspection(
    string Profile,
    string Lifecycle,
    string SessionId,
    bool Exists,
    bool HasOwnerMarker,
    bool HasRoaming,
    bool HasLocal,
    string? OwnerExecutable,
    string? OwnerExecutableSha256,
    string? CreatedAtUtc,
    bool IsRunning,
    int? RunningPid,
    bool? ExecutableMatches);
}

internal static class NativeMethods
{
  internal const uint DETACHED_PROCESS = 0x00000008;
  internal const uint CREATE_NEW_PROCESS_GROUP = 0x00000200;
  internal const uint CREATE_UNICODE_ENVIRONMENT = 0x00000400;
  internal const uint STARTF_USESHOWWINDOW = 0x00000001;
  internal const short SW_SHOWNORMAL = 1;

  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
  internal struct STARTUPINFO
  {
    public int cb;
    public string lpReserved;
    public string lpDesktop;
    public string lpTitle;
    public int dwX;
    public int dwY;
    public int dwXSize;
    public int dwYSize;
    public int dwXCountChars;
    public int dwYCountChars;
    public int dwFillAttribute;
    public uint dwFlags;
    public short wShowWindow;
    public short cbReserved2;
    public IntPtr lpReserved2;
    public IntPtr hStdInput;
    public IntPtr hStdOutput;
    public IntPtr hStdError;
  }

  [StructLayout(LayoutKind.Sequential)]
  internal struct PROCESS_INFORMATION
  {
    public IntPtr hProcess;
    public IntPtr hThread;
    public uint dwProcessId;
    public uint dwThreadId;
  }

  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  [return: MarshalAs(UnmanagedType.Bool)]
  internal static extern bool CreateProcessW(
    string lpApplicationName,
    StringBuilder lpCommandLine,
    IntPtr lpProcessAttributes,
    IntPtr lpThreadAttributes,
    [MarshalAs(UnmanagedType.Bool)] bool bInheritHandles,
    uint dwCreationFlags,
    [MarshalAs(UnmanagedType.LPWStr)] string lpEnvironment,
    string lpCurrentDirectory,
    ref STARTUPINFO lpStartupInfo,
    out PROCESS_INFORMATION lpProcessInformation);

  [DllImport("kernel32.dll", SetLastError = true)]
  [return: MarshalAs(UnmanagedType.Bool)]
  internal static extern bool CloseHandle(IntPtr hObject);
}
