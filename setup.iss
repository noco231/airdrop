[Setup]
AppId=AirDropConnectLocal
AppName=AirDrop Connect
AppVersion=1.1.0
DefaultDirName={localappdata}\Programs\AirDrop Connect
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=dist
OutputBaseFilename=AirDropConnect
SetupIconFile=windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\airdrop_connect.exe
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
[Languages]
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
[Files]
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
Source: "runtime\*.dll"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{autodesktop}\AirDrop Connect"; Filename: "{app}\airdrop_connect.exe"
Name: "{autoprograms}\AirDrop Connect"; Filename: "{app}\airdrop_connect.exe"
[Run]
Filename: "{app}\airdrop_connect.exe"; Description: "Открыть AirDrop Connect"; Flags: postinstall nowait skipifsilent
