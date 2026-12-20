; Windows installer. Built by app/tool/build_installers.ps1, which passes
; AppVersion and CrtDir (the Visual C++ runtime DLLs the app needs).
#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
; Never change AppId: it is how an update finds the installed version.
AppId={{B1F7C0A4-6E0B-4B57-9C39-5D0E7A1F2C63}
AppName=Naaksu
AppVersion={#AppVersion}
AppPublisher=Naaksu
AppPublisherURL=https://github.com/hamxa8769/naaksu
VersionInfoVersion={#AppVersion}
DefaultDirName={autopf}\Naaksu
DisableProgramGroupPage=yes
; For the current user only: no administrator password needed.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
CloseApplications=yes
WizardStyle=modern
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\naaksu.exe
Compression=lzma2
SolidCompression=yes
OutputDir=..\..\..\dist
OutputBaseFilename=Naaksu-Setup-{#AppVersion}

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "{#CrtDir}\msvcp140*.dll"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#CrtDir}\vcruntime140*.dll"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\Naaksu"; Filename: "{app}\naaksu.exe"
Name: "{autodesktop}\Naaksu"; Filename: "{app}\naaksu.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\naaksu.exe"; Description: "{cm:LaunchProgram,Naaksu}"; Flags: nowait postinstall skipifsilent
