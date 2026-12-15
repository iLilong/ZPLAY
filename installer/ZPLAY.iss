#define Version "1.0.9"
[Setup]
AppId={{04A4A4E4-D486-4F99-AE59-2C553B592249}
AppName=ZPLAY
AppVersion={#Version}
AppPublisher=ZPLAY
AppPublisherURL=https://github.com/iLilong/ZPLAY
VersionInfoVersion=1.0.9.0
VersionInfoProductName=ZPLAY
VersionInfoProductVersion=1.0.9
VersionInfoDescription=ZPLAY Windows Setup
DefaultDirName={localappdata}\Programs\ZPLAY
DisableDirPage=yes
DisableProgramGroupPage=yes
DefaultGroupName=ZPLAY
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
WizardStyle=modern
SetupIconFile=..\release\branding\ZPLAY.ico
LicenseFile=..\release\build-output\LICENSE.GPL
UninstallDisplayIcon={app}\ZPLAY.exe
UninstallDisplayName=ZPLAY {#Version}
Compression=lzma2
SolidCompression=yes
OutputDir=..\setup-output
OutputBaseFilename=ZPLAY_1.0.9_Setup_x64
CloseApplications=yes
RestartApplications=no
UsePreviousTasks=no
SetupLogging=yes
[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
[Tasks]
Name: "migrate"; Description: "Import missing settings and history from the original MPV (leave the original untouched)"; Check: HasPreviousConfig; Flags: unchecked
Name: "explorer"; Description: "Enable Play All in ZPLAY in File Explorer and Send to"
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked
[Files]
Source: "..\release\build-output\ZPLAY.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\ZPLAY.com"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\yt-dlp.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\deno.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\yt-dlp-LICENSES.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\deno-LICENSE.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\STREAMING_COMPONENTS.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\libbluray-*.jar"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\LICENSE.GPL"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\Copyright"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\upstream-commit.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\ZPLAY.sha256"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\BUILD_VERIFICATION.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\ZPLAY-source.patch"; DestDir: "{app}\source"; Flags: ignoreversion
Source: "..\release\THIRD_PARTY_LICENSES.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\config\*"; DestDir: "{app}\defaults"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "..\release\INSTALL_EXPLORER_PLAY_ALL.ps1"; DestDir: "{app}\tools"; Flags: ignoreversion
Source: "..\release\explorer\*"; DestDir: "{app}\tools\explorer"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "..\release\optional\Thumbfast\*"; DestDir: "{app}\tools\optional\Thumbfast"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "..\release\INSTALL_ZPLAY_THUMBFAST.ps1"; DestDir: "{app}\tools"; Flags: ignoreversion
Source: "Configure-ZPLAY.ps1"; DestDir: "{app}\tools"; Flags: ignoreversion
Source: "..\migration-rules.json"; DestDir: "{app}\tools"; Flags: ignoreversion
Source: "..\release\build-output\ffmpeg.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\ffprobe.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\rclone.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\FFmpeg-LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\rclone-LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\build-output\EXTRA_COMPONENTS.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\release\candidate-manifest.json"; DestDir: "{app}\tools"; Flags: ignoreversion
[Icons]
Name: "{userprograms}\ZPLAY"; Filename: "{app}\ZPLAY.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\ZPLAY"; Filename: "{app}\ZPLAY.exe"; WorkingDir: "{app}"; Tasks: desktopicon
[Run]
Filename: "{app}\ZPLAY.exe"; Description: "Launch ZPLAY"; Flags: nowait postinstall skipifsilent unchecked
[Code]
function HasPreviousConfig: Boolean;
begin
  Result := DirExists(ExpandConstant('{userappdata}\mpv'));
end;

function InitializeSetup: Boolean;
begin
  Result := not IsAdmin;
  if not Result then
    MsgBox('Run ZPLAY Setup normally, not as administrator. ZPLAY uses per-user installation and registration.', mbError, MB_OK);
end;

function RegisteredHere: Boolean;
var
  Path: String;
begin
  Result := RegQueryStringValue(HKCU64,
    'Software\Microsoft\Windows\CurrentVersion\App Paths\ZPLAY.exe', '', Path)
    and (CompareText(Path, ExpandConstant('{app}\ZPLAY.exe')) = 0);
end;

function Powershell: String;
begin
  Result := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Args, InstallPath: String;
  Code: Integer;
begin
  if CurStep = ssPostInstall then begin
    InstallPath := ExpandConstant('{app}');
    Args := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' +
      InstallPath + '\tools\Configure-ZPLAY.ps1" -InstallDir "' + InstallPath + '"';
    if WizardIsTaskSelected('migrate') then Args := Args + ' -Migrate';
    if not Exec(Powershell, Args, InstallPath, SW_HIDE, ewWaitUntilTerminated, Code)
      or (Code <> 0) then
      RaiseException('ZPLAY configuration or startup verification failed. See the setup log and ZPLAY-setup.log in your ZPLAY program folder. Existing data was not removed.');
    if not Exec(InstallPath + '\ZPLAY.com', '--no-config --register', InstallPath,
      SW_HIDE, ewWaitUntilTerminated, Code) then
      RaiseException('ZPLAY registration could not start.');
    if (Code <> 0) or not RegisteredHere then
      RaiseException('ZPLAY registration could not be verified.');
    { The player creates its own registration-only uninstall entry. Use the
      actual Inno uninstaller instead and remove only this verified ZPLAY key. }
    RegDeleteKeyIncludingSubkeys(HKCU64,
      'Software\Microsoft\Windows\CurrentVersion\Uninstall\ZPLAY');
    if WizardIsTaskSelected('explorer') then begin
      WizardForm.StatusLabel.Caption := 'Setting up Explorer Play All and Send to...';
      Args := '-NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File "' +
        InstallPath + '\tools\INSTALL_EXPLORER_PLAY_ALL.ps1" -MpvExe "' +
        InstallPath + '\ZPLAY.exe" -ConfigDir "' + ExpandConstant('{userappdata}\ZPLAY') + '"';
      if not Exec(Powershell, Args, InstallPath, SW_HIDE, ewWaitUntilTerminated, Code) then
        Log('Explorer setup could not start.')
      else if Code <> 0 then
        Log('Explorer setup reported code ' + IntToStr(Code) + '; Send to may be the fallback.');
    end;
  end;
end;

function InitializeUninstall: Boolean;
begin
  Result := not IsAdmin;
  if not Result then
    MsgBox('Run ZPLAY Uninstall normally, not as administrator.', mbError, MB_OK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Code: Integer;
  InstallPath, Args: String;
begin
  if (CurUninstallStep = usUninstall) and RegisteredHere then begin
    InstallPath := ExpandConstant('{app}');
    Args := '-NoProfile -NonInteractive -STA -ExecutionPolicy Bypass -File "' +
      InstallPath + '\tools\INSTALL_EXPLORER_PLAY_ALL.ps1" -Uninstall';
    Exec(Powershell, Args, InstallPath, SW_HIDE, ewWaitUntilTerminated, Code);
    Exec(InstallPath + '\ZPLAY.com', '--no-config --unregister', InstallPath,
      SW_HIDE, ewWaitUntilTerminated, Code);
  end;
end;
