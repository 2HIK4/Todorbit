using System.Diagnostics;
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
var start = new ProcessStartInfo(application) { UseShellExecute = false };
start.Environment["APPDATA"] = roaming;
start.Environment["LOCALAPPDATA"] = local;
start.Environment["TODOPILOT_ISOLATED_PROFILE"] = profile;
using var process = Process.Start(start) ?? throw new InvalidOperationException("Todorbit did not start.");
var receipt = JsonSerializer.Serialize(new { ProcessId = process.Id, Profile = profile });
File.WriteAllText(Path.Combine(profile, "launcher-receipt.json"), receipt);
Console.WriteLine(receipt);
