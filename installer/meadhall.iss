; Mead Hall installer (Inno Setup 6). Built by the GitHub workflow:
;   iscc /DAppVersion=0.3.1 /DSourceDir=build\windows\x64\runner\Release installer\meadhall.iss

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{6E3B1C52-8F0A-4C1E-9B7D-3A5E2D9F4C11}
AppName=Mead Hall
AppVersion={#AppVersion}
AppVerName=Mead Hall {#AppVersion}
AppPublisher=Runitek
AppPublisherURL=https://github.com/BFG1262/mead-hall
AppUpdatesURL=https://github.com/BFG1262/mead-hall/releases
; Per-user install: no admin prompt, so updates install silently.
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\Mead Hall
DefaultGroupName=Mead Hall
DisableProgramGroupPage=yes
DisableDirPage=auto
OutputDir=..\dist
OutputBaseFilename=MeadHall-Setup
SetupIconFile=app_icon.ico
UninstallDisplayIcon={app}\MeadHall.exe
UninstallDisplayName=Mead Hall
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[InstallDelete]
; Remove old files from earlier versions before copying the new ones.
Type: filesandordirs; Name: "{app}\data"

[Icons]
Name: "{group}\Mead Hall"; Filename: "{app}\MeadHall.exe"
Name: "{group}\Uninstall Mead Hall"; Filename: "{uninstallexe}"
Name: "{autodesktop}\Mead Hall"; Filename: "{app}\MeadHall.exe"; Tasks: desktopicon

[Run]
; Normal install: offer to launch at the end.
Filename: "{app}\MeadHall.exe"; Description: "Launch Mead Hall"; Flags: nowait postinstall skipifsilent
; Silent update from inside the app: open the new version straight away.
Filename: "{app}\MeadHall.exe"; Flags: nowait; Check: WizardSilent
