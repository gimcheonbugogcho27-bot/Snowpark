; Inno Setup 스크립트: 실행 파일 하나를 설치 파일(Setup.exe)로 감쌉니다.
; CI에서 ISCC.exe에 /D 값을 넘겨 실행합니다 (AppName, ExeName, SourceExe, OutputBase, AppVer).

#ifndef AppName
  #define AppName "4반의눈대전"
#endif
#ifndef ExeName
  #define ExeName "SnowPark-Play.exe"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\play"
#endif
#ifndef OutputBase
  #define OutputBase "SnowPark-Play-Setup"
#endif
#ifndef AppVer
  #define AppVer "1.0.0"
#endif

[Setup]
AppId=com.snowpark.{#OutputBase}
AppName={#AppName}
AppVersion={#AppVer}
AppPublisher=4반
DefaultDirName={autopf}\{#AppName}
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..\build\setup
OutputBaseFilename={#OutputBase}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "korean"; MessagesFile: "compiler:Languages\Korean.isl"

[Tasks]
Name: "desktopicon"; Description: "바탕화면 바로가기 만들기"; GroupDescription: "추가 작업:"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#ExeName}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#ExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#ExeName}"; Description: "지금 실행"; Flags: nowait postinstall skipifsilent
