; Commitree Windows 安装包脚本
; 由 ISCC 编译，产出 dist/Commitree-<版本>-windows-x64-setup.exe

; 版本号默认值
; CI 与本地脚本都会用 /DMyAppVersion 覆盖，正常不会取到 0.0.0
#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif

; 构建产物目录默认值
; 指向 flutter build 的标准输出位置，CI 会传绝对路径覆盖
#ifndef MyAppSource
  #define MyAppSource "..\..\build\windows\x64\runner\Release"
#endif

; 应用基础信息
; 名称与仓库地址用于安装界面显示和更新链接
#define MyAppName "Commitree"
#define MyAppExeName "commitree.exe"
#define MyAppPublisher "ecnux-shine"
#define MyAppURL "https://github.com/ecnux-shine/Commitree"

; 截掉预发布后缀得到纯数字版本
; VersionInfoVersion 只接受 x.y.z.w，1.0.0-rc.1 这类会编译报错
#define MyAppVerNum Copy(MyAppVersion, 1, Pos("-", MyAppVersion + "-") - 1)

[Setup]
; 固定的应用标识
; 一经发布不可更改，升级与卸载都靠它识别新旧包
AppId={{9C4E2B71-5A8D-4F36-B0E9-7D2C1A6F8B34}

; 版本与显示名
; 安装界面与控制面板卸载项都取这里
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}

; 发布者与链接
; 供控制面板和安装向导的支持页使用
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases

; 文件属性里的版本号
; 必须是四段纯数字，前置宏已处理预发布后缀
VersionInfoVersion={#MyAppVerNum}.0

; 安装目标目录
; autopf 在 64 位系统解析为 Program Files
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}

; 跳过开始菜单文件夹选择页
; 固定用默认组名，减少用户需要做的决策
DisableProgramGroupPage=yes

; 安装前展示许可证
; 相对路径按 iss 所在目录解析
LicenseFile=..\..\LICENSE

; 默认整机安装需要提权
; 同时允许用户改选当前用户安装，避开 UAC
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog

; 限定 64 位平台
; 用 x64 而非 x64compatible，后者需 Inno Setup 6.3 以上
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64

; 输出位置与文件名
; 与 CI 里 SETUP_ASSET 的命名保持一致
OutputDir=..\..\dist
OutputBaseFilename=Commitree-{#MyAppVersion}-windows-x64-setup

; 安装包自身图标与卸载入口图标
; 复用应用图标，控制面板卸载项也显示同一图标
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}

; 压缩与界面风格
; lzma2/max 换更高压缩比，代价是编译时间变长
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

; 有多个语言时弹选择框
; 只有英文可用时自动跳过，不打扰用户
ShowLanguageDialog=auto

[Languages]
; 英文界面兜底
; 始终存在，保证任何环境下都能编译
Name: "english"; MessagesFile: "compiler:Default.isl"

; 中文界面按需启用
; CI 下载到语言包后传 /DIncludeChineseLang，缺失则整行跳过
#ifdef IncludeChineseLang
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
#endif

[Tasks]
; 桌面快捷方式可选
; 默认不勾选，避免安装后桌面堆满图标
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; 整目录拷贝构建产物
; exe 依赖同目录 dll 与 data，只拷 exe 无法运行
Source: "{#MyAppSource}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
; 开始菜单入口
; 应用主入口与卸载入口并列
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"

; 桌面快捷方式
; 仅在用户勾选对应任务时创建
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
; 安装完成后可直接启动
; 静默安装时跳过，避免 CI 环境卡在 GUI
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent

[Code]
// 检查 MSVC 运行库是否就位
// Flutter 产物以 /MD 动态链接，缺运行库会启动即崩
function HasVCRuntime(): Boolean;
var
  SysDir: String;
begin
  SysDir := ExpandConstant('{sys}');
  Result := FileExists(AddBackslash(SysDir) + 'msvcp140.dll') and
            FileExists(AddBackslash(SysDir) + 'vcruntime140.dll');
end;

// 安装前给出运行库缺失提示
// 只警告不阻断，用户可选择先装运行库或继续安装
function InitializeSetup(): Boolean;
begin
  Result := True;
  if not HasVCRuntime() then
  begin
    if MsgBox('未检测到 Microsoft Visual C++ 运行库。' + #13#10 + #13#10 +
              'Commitree 依赖该运行库，缺失时将无法启动。' + #13#10 +
              '建议先安装 “Microsoft Visual C++ 2015-2022 Redistributable (x64)” 后重试。' + #13#10 + #13#10 +
              '仍要继续安装吗？',
              mbConfirmation, MB_YESNO or MB_DEFBUTTON1) = IDNO then
      Result := False;
  end;
end;