; Inno Setup script for EasyGit.
; Build first:  flutter build windows --release
; Then compile: ISCC.exe windows\installer\easygit.iss

#define AppName "EasyGit"
#define AppVersion "0.3.3"
#define AppExe "easygit.exe"
#define ReleaseDir "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{6B0E2C1A-4E7D-4B8F-9C2A-EA5761F0A1B3}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppName}
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\dist
OutputBaseFilename=EasyGit-{#AppVersion}-setup
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExe}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"
Name: "explorercontextmenu"; Description: "Add 'Open in EasyGit' to the Explorer context menu"; GroupDescription: "Windows integration:"; Flags: checkedonce

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs; Excludes: "shell\EasyGit.ExplorerMenu.msix,shell\EasyGit.ExplorerMenu.cer,shell\explorer_menu.ps1"
Source: "{#ReleaseDir}\shell\EasyGit.ExplorerMenu.msix"; DestDir: "{app}\shell"; Flags: ignoreversion
Source: "{#ReleaseDir}\shell\EasyGit.ExplorerMenu.cer"; DestDir: "{app}\shell"; Flags: ignoreversion
Source: "{#ReleaseDir}\shell\explorer_menu.ps1"; DestDir: "{app}\shell"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
; The shared helper trusts a self-signed signing certificate (with one UAC
; prompt when needed) and registers the signed sparse package for this user.
Filename: "powershell.exe"; Parameters: "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ""try {{ & '{app}\shell\explorer_menu.ps1' -Bundle '{app}' } catch {{ Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'EasyGit Explorer context menu', 'OK', 'Error') | Out-Null; exit 1 }"""; Flags: runhidden waituntilterminated; StatusMsg: "Adding the Explorer context menu..."; Tasks: explorercontextmenu
Filename: "{app}\{#AppExe}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command ""& '{app}\shell\explorer_menu.ps1' -Uninstall"""; Flags: runhidden; RunOnceId: "RemoveExplorerMenu"
Filename: "reg.exe"; Parameters: "delete HKCU\Software\Classes\Directory\shell\EasyGit /f"; Flags: runhidden; RunOnceId: "RemoveClassicMenu1"
Filename: "reg.exe"; Parameters: "delete HKCU\Software\Classes\Directory\Background\shell\EasyGit /f"; Flags: runhidden; RunOnceId: "RemoveClassicMenu2"
