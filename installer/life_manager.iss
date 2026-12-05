#ifndef AppVersion
  #error AppVersion must be passed by build-installer.ps1
#endif
#ifndef AppNumericVersion
  #define AppNumericVersion "1.0.0.0"
#endif
#ifndef BundleDir
  #define BundleDir "..\build\windows\x64\runner\Release"
#endif
#ifdef DevDistribution
  #define ProductName "Todorbit Dev"
  #define ExeName "TodorbitDev.exe"
  #define ArtifactName "TodorbitDev"
  #define IconName "dev_icon.ico"
#else
  #define ProductName "Todorbit"
  #define ExeName "Todorbit.exe"
  #define ArtifactName "Todorbit"
  #define IconName "app_icon.ico"
#endif

[Setup]
#ifdef DevDistribution
AppId={{96D8248D-BD28-46BB-A5E0-A910E0EF36AF}
DefaultDirName={localappdata}\Programs\Todorbit Dev
DisableDirPage=yes
UsePreviousAppDir=no
#else
AppId={{8C3E7B4A-17A4-42D7-8C45-EBB4C79B6941}
DefaultDirName={localappdata}\Programs\Life Manager
#endif
AppName={#ProductName}
AppVersion={#AppVersion}
VersionInfoVersion={#AppNumericVersion}
AppPublisher=Hussam Alkhatib
DefaultGroupName={#ProductName}
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
OutputDir=..\release
OutputBaseFilename={#ArtifactName}-{#AppVersion}-win-x64-setup
SetupIconFile=..\windows\runner\resources\{#IconName}
UninstallDisplayIcon={app}\{#ExeName}
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
#ifndef DevDistribution
ChangesAssociations=yes
#endif
RestartApplications=no
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Files]
Source: "{#BundleDir}\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion; Excludes: "life_manager.exe,life_manager_widget.exe,TodoPilot.exe,TodoPilotWidget.exe,*.pdb,*.ilk,*.sqlite,*.sqlite-wal,*.sqlite-shm,*.db,*.db-wal,*.db-shm"
Source: "..\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\third_party\*"; DestDir: "{app}\third_party"; Flags: recursesubdirs createallsubdirs ignoreversion

#ifndef DevDistribution
[Registry]
#ifdef SmartImportEnabled
Root: HKCU; Subkey: "Software\Classes\.todorbit\OpenWithProgids"; ValueType: string; ValueName: "Todorbit.Import.1"; ValueData: ""; Flags: uninsdeletevalue
Root: HKCU; Subkey: "Software\Classes\Todorbit.Import.1"; ValueType: string; ValueData: "Todorbit import file"; Flags: uninsdeletekey
Root: HKCU; Subkey: "Software\Classes\Todorbit.Import.1\DefaultIcon"; ValueType: string; ValueData: "{app}\Todorbit.exe,0"
Root: HKCU; Subkey: "Software\Classes\Todorbit.Import.1\shell\open\command"; ValueType: string; ValueData: """{app}\Todorbit.exe"" --import-file ""%1"""
#else
Root: HKCU; Subkey: "Software\Classes\.todorbit\OpenWithProgids"; ValueName: "Todorbit.Import.1"; Flags: deletevalue
Root: HKCU; Subkey: "Software\Classes\Todorbit.Import.1"; Flags: deletekey
#endif

[InstallDelete]
Type: files; Name: "{app}\TodoPilot.exe"
Type: files; Name: "{app}\TodoPilotWidget.exe"
Type: files; Name: "{group}\TodoPilot.lnk"
Type: files; Name: "{autodesktop}\TodoPilot.lnk"

#endif

[Icons]
Name: "{group}\{#ProductName}"; Filename: "{app}\{#ExeName}"
Name: "{autodesktop}\{#ProductName}"; Filename: "{app}\{#ExeName}"; Tasks: desktopicon

[Tasks]
Name: desktopicon; Description: "Create a desktop shortcut"; Flags: unchecked

[Run]
Filename: "{app}\{#ExeName}"; Description: "Launch {#ProductName}"; Flags: nowait postinstall skipifsilent

[Code]
#ifdef DevDistribution
function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if CompareText(AddBackslash(ExpandConstant('{app}')),
      AddBackslash(ExpandConstant('{localappdata}\Programs\Todorbit Dev'))) <> 0 then
    Result := 'Todorbit Dev requires its separate installation directory.';
  if FileExists(ExpandConstant('{app}\Todorbit.exe')) then
    Result := 'This directory contains public Todorbit. Choose the separate Dev installation.';
end;
#else
// A previous installed TodoPilot used the legacy Life Manager profile. A
// fresh install never opts into it merely because the old database exists.
var WasTodoPilotUpgrade: Boolean;

function IsInstalledTodoPilotUpgrade: Boolean;
var
  InstallDir: String;
  DisplayName: String;
  UninstallKey: String;
begin
  UninstallKey := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\' +
    '{8C3E7B4A-17A4-42D7-8C45-EBB4C79B6941}_is1';
  Result := RegQueryStringValue(HKCU, UninstallKey, 'InstallLocation', InstallDir) and
    RegQueryStringValue(HKCU, UninstallKey, 'DisplayName', DisplayName) and
    (Pos('TodoPilot', DisplayName) = 1) and
    (CompareText(AddBackslash(InstallDir),
      AddBackslash(ExpandConstant('{app}'))) = 0) and
    FileExists(ExpandConstant('{app}\TodoPilot.exe'));
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ProfileDir: String;
  Marker: String;
  RunValue: String;
begin
  if CurStep = ssInstall then
  begin
    ProfileDir := ExpandConstant('{%APPDATA}\TodoPilot');
    Marker := ProfileDir + '\legacy-profile.json';
    WasTodoPilotUpgrade := IsInstalledTodoPilotUpgrade and
      FileExists(ExpandConstant('{%APPDATA}\Life Manager\life_manager.sqlite')) and
      not FileExists(ProfileDir + '\life_manager.sqlite') and
      not FileExists(Marker);
  end;
  if (CurStep = ssPostInstall) and WasTodoPilotUpgrade then
  begin
    if not ForceDirectories(ProfileDir) or
      not SaveStringToFile(Marker,
        '{"profile":"todopilot-upgrade-v1"}', False) then
      MsgBox('Todorbit could not select the previous TodoPilot profile. ' +
        'Your data is unchanged. Open Backups and import the old database ' +
        'explicitly before adding new data.', mbError, MB_OK);
  end;
  if CurStep = ssPostInstall then
  begin
    if RegQueryStringValue(HKCU,
      'Software\Microsoft\Windows\CurrentVersion\Run',
      'Life Manager Widget', RunValue) and
      (CompareText(RunValue,
        '"' + ExpandConstant('{app}\TodoPilotWidget.exe') + '" --widget') = 0) then
      RegWriteStringValue(HKCU,
        'Software\Microsoft\Windows\CurrentVersion\Run',
        'Life Manager Widget',
        '"' + ExpandConstant('{app}\TodorbitWidget.exe') + '" --widget');
  end;
end;

// User data is never part of the installer or removed on uninstall.
// Remove only a sign-in entry owned by the executable being uninstalled.
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Value: String;
  Expected: String;
begin
  if CurUninstallStep <> usUninstall then exit;
  Expected := '"' + ExpandConstant('{app}\TodorbitWidget.exe') + '" --widget';
  if RegQueryStringValue(HKCU,
    'Software\Microsoft\Windows\CurrentVersion\Run',
    'Life Manager Widget', Value) and (CompareText(Value, Expected) = 0) then
    RegDeleteValue(HKCU,
      'Software\Microsoft\Windows\CurrentVersion\Run',
      'Life Manager Widget');
end;
#endif
