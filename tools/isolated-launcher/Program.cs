using System.ComponentModel;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;

var repository = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory,
  "..", "..", "..", "..", ".."));
var application = Path.Combine(repository, "build", "windows", "x64",
  "runner", "Release", "Todorbit.exe");
if (args.Length != 0)
{
  if (args.Length != 1 && (args.Length != 3 || args[1] != "--resume"))
    throw new ArgumentException("Supply a staged Todorbit.exe path and optionally --resume <profile>.");
  var buildLog = Path.Combine(repository, ".buildlog") + Path.DirectorySeparatorChar;
  application = Path.GetFullPath(args[0], repository);
  if (!application.StartsWith(buildLog, StringComparison.OrdinalIgnoreCase) ||
      !Path.GetFileName(application).Equals("Todorbit.exe", StringComparison.OrdinalIgnoreCase))
    throw new ArgumentException("Stage Todorbit.exe inside this worktree's .buildlog.");
}
if (!File.Exists(application)) throw new FileNotFoundException(application);
var temp = Path.TrimEndingDirectorySeparator(Path.GetFullPath(Path.GetTempPath()));
var profile = args.Length == 3
  ? Path.TrimEndingDirectorySeparator(Path.GetFullPath(args[2]))
  : Path.Combine(temp, "Todorbit isolated GUI " + Guid.NewGuid().ToString("N"));
var marker = Path.Combine(profile, "launcher-owner.txt");
if (args.Length == 3)
{
  if (!string.Equals(Path.GetDirectoryName(profile), temp, StringComparison.OrdinalIgnoreCase) ||
      !Regex.IsMatch(Path.GetFileName(profile), @"^Todorbit isolated GUI [0-9a-f]{32}$") ||
      !File.Exists(marker) ||
      !string.Equals(File.ReadAllText(marker), application, StringComparison.OrdinalIgnoreCase))
    throw new ArgumentException("Resume a profile created by this launcher for the same staged executable.");
  foreach (var path in new[] { profile, marker, Path.Combine(profile, "Roaming"), Path.Combine(profile, "Local") })
    if ((File.GetAttributes(path) & FileAttributes.ReparsePoint) != 0)
      throw new InvalidOperationException("The isolated profile must use ordinary local paths.");
}
else
{
  Directory.CreateDirectory(profile);
  File.WriteAllText(marker, application);
}
var roaming = Path.Combine(profile, "Roaming");
var local = Path.Combine(profile, "Local");
Directory.CreateDirectory(roaming);
Directory.CreateDirectory(local);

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
{
  envBlock.Append(kv.Key).Append('=').Append(kv.Value).Append('\0');
}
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

  var receipt = JsonSerializer.Serialize(new { ProcessId = process.Id, Profile = profile });
  File.WriteAllText(Path.Combine(profile, "launcher-receipt.json"), receipt);
  Console.WriteLine(receipt);
}
finally
{
  if (processInfo.hThread != IntPtr.Zero) NativeMethods.CloseHandle(processInfo.hThread);
  if (processInfo.hProcess != IntPtr.Zero) NativeMethods.CloseHandle(processInfo.hProcess);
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
