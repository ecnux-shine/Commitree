# Commitree

<p align="center">
  <img src="res/img/logo-doc.png" width="120" alt="Commitree Logo">
</p>

<p align="center">
  <b>一个用 Flutter 构建的可视化 Git 桌面客户端</b>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="许可证"></a>
  <a href="https://github.com/ecnux-shine/Commitree/actions/workflows/build.yml">
  <img src="https://img.shields.io/badge/Flutter-3.47.9-02569B" alt="Flutter 3.47.9">
  <img src="https://img.shields.io/badge/version-0.1.1-6E7681" alt="版本 0.1.1">
</p>

<p align="center">
  简体中文 · <a href="README.md">English</a>
</p>

---

Commitree 是一款把 Git 正在做什么直接呈现出来的桌面 Git 客户端。提交图、工作区、暂存区和真实终端同处一个窗口，点击操作与命令行输入可以随时切换，思路不必中断。

它面向已经熟悉 Git、不希望工具隐藏所执行命令的人。所有 Git 操作都通过你指定的 `git` 可执行文件执行，因此钩子（hooks）、凭据助手（credential helpers）和现有配置都和在命令行里一样生效。

> **状态：** 早期开发阶段（`0.1.1`）。目前以 Windows 为主要平台；CI 已覆盖 Windows 与 Linux，macOS runner 尚未纳入。

<p align="center">
  <img src="res/img/screenshot.png" width="760" alt="Commitree 欢迎窗口">
</p>

<p align="center">
  <sub>欢迎窗口：最近项目、新建仓库、打开文件夹与克隆仓库。</sub>
</p>

---

## 目录

- [功能特性](#功能特性)
- [环境要求](#环境要求)
- [快速开始](#快速开始)
- [项目结构](#项目结构)
- [架构说明](#架构说明)
- [数据存放位置](#数据存放位置)
- [主题与语言包](#主题与语言包)
- [参与贡献](#参与贡献)
- [许可证](#许可证)

---

## 功能特性

### 工作区

- 欢迎窗口，提供新建仓库、打开文件夹与克隆仓库
- 最近项目列表，并自动恢复上次打开的项目
- 侧边栏三个标签页——目录树、暂存区、提交历史——分隔条可拖动
- 实时刷新：监听文件变化，当前视图自动更新，无需手动重新加载

### 暂存与提交

- 文件级暂存，支持多选复选框与三态全选
- 提交信息输入框，提供 **Commit**、**Commit & Push** 与修改提交（amend）对话框
- 推送目标默认跟随当前分支，也可固定为其他分支
- 进行中的 merge、rebase、revert、cherry-pick 会显示冲突横幅

### 历史与差异

- 基于泳道布局绘制的提交图，带分支、标签与远程分支标记
- 提交详情面板：提交信息、作者、日期与变更文件
- 差异查看器，按增删着色，支持统一 / 分栏两种布局
- 提交右键菜单：新建分支、新建标签、cherry-pick、revert、reset（soft / mixed / hard）、rebase、交互式 rebase、移动分支、修改提交信息

### 分支与远程

- 分支选择器，用于切换、新建与合并分支
- 支持多个远程，提供远程切换器与添加远程向导
- fetch（可选拉取全部标签）、pull、push、force push 与标签同步
- 鉴权失败时弹出凭据输入，克隆过程有进度视图

### 浏览与编辑文件

- 浏览完整的工作区目录树；被 `.gitignore` 命中的条目会以样式标记
- `.gitignore` 编辑器：勾选文件即可生成规则，并保留原有的注释与顺序
- Markdown、README 与 LICENSE 预览，可就地编辑并带语法高亮
- 图片查看器，其他文件可用系统默认程序打开

### 内嵌终端

- 多标签终端会话，由真实 PTY 支撑，工作目录为仓库根目录
- 停靠在主视图下方，可折叠

### 外观与语言

- 内置浅色与深色调色板，自定义主题可从 `themes/` 加载，也可在设置里上传主题包（`.zip` 或 JSON）
- 开箱提供英文与简体中文，并支持语言包（设置里可上传 `.zip` 或 `.json`）
- 设置项覆盖主题、语言、Git 身份（`git config --global`）、Git 可执行文件与扩展
- 启动时检查 GitHub 上的最新标签，可「跳过此版本」

---

## 环境要求

| 依赖 | 版本 / 说明 |
| --- | --- |
| Flutter | `3.47.x`（CI 固定为 `3.47.9`） |
| Dart SDK | `^3.13.7`（见 `pubspec.yaml`） |
| Git | 任意较新的 2.x；从 `PATH` 解析，或在 **设置 → Git** 中指定 |

平台工具链：

- **Windows** —— 安装带 *使用 C++ 的桌面开发* 工作负载的 Visual Studio
- **macOS** —— Xcode 及命令行工具
- **Linux** —— GTK 3 开发包、`ninja-build`、`clang`、`pkg-config`

---

## 快速开始

```bash
git clone https://github.com/ecnux-shine/Commitree.git
cd Commitree
flutter pub get
flutter run -d windows
```

提交改动前请运行分析与格式化：

```bash
dart format lib
flutter analyze
```

### 发布构建

```bash
flutter build windows --release
```

产物位于 `build/windows/x64/runner/Release/`。

两个 GitHub Actions 工作流：

- `.github/workflows/build.yml` —— 推送 `main` 或手动触发时并行构建 Windows 与 Linux 桌面包，分别上传为 `windows-release` 与 `linux-release` artifact，保留 7 天，不发布 Release。
- `.github/workflows/release.yml` —— 推送 `v*.*.*` 标签或手动触发时，先校验标签与 `pubspec.yaml` 版本一致，再产出 `Commitree-<版本>-windows-x64.zip`（便携版）、`Commitree-<版本>-windows-x64-setup.exe`（Inno Setup 安装包）与 `Commitree-<版本>-linux-x64.tar.gz`，附 `SHA256SUMS.txt` 并创建 Release。

预编译版本（如有）会发布在 [Releases](https://github.com/ecnux-shine/Commitree/releases) 页面。

### 构建期 define

| Define | 用途 |
| --- | --- |
| `COMMITREE_COMMIT` | GitHub API 不可达时，**设置 → 关于** 中显示的提交哈希 |
| `COMMITREE_BUILD_DATE` | 同一回退路径使用的构建日期 |
| `COMMITREE_ENABLE_SEMANTICS=true` | 重新启用 Windows 无障碍树（默认关闭，用于规避 Flutter Windows 引擎崩溃，详见 `lib/main.dart`） |

---

## 项目结构

```text
Commitree/
├─ lib/
│  ├─ main.dart              应用入口：窗口设置、会话恢复、更新检查
│  ├─ core/                  服务与领域逻辑（Git、监听、设置、主题、国际化）
│  ├─ views/                 主要面板：提交图、暂存区、历史、目录树、终端、提交详情
│  ├─ workspace/             窗口外壳：标题栏、侧边栏、停靠布局
│  ├─ dialogs/               操作对话框（克隆、合并、变基、重置、gitignore、设置……）
│  ├─ widgets/               共享输入框、按钮与选择器
│  ├─ menu/                  自绘菜单系统（多级弹出、树控制器、工具栏按钮）
│  └─ start/                 欢迎窗口与最近项目面板
├─ res/
│  ├─ img/                   图标、Logo 与文档截图
│  ├─ icons/                 SVG 图标集
│  └─ font/                  JetBrains Mono
├─ windows/                  Windows runner（含 `win32_window`）与 Inno Setup 安装包脚本
├─ linux/ · macos/           其他平台 runner（macOS 未纳入 CI）
├─ themes/Warm/ · plugins/Japanese/
│                            本地测试样例（主题与语言包，不随安装包分发）
├─ test/                     Widget 测试脚手架
└─ .github/workflows/        Windows / Linux 构建与发布流程
```

---

## 架构说明

**Git 集成。** 所有仓库操作都通过 `GitExec.run` 交给 `git` 命令行执行，显式使用 `-C <root>`，stdout/stderr 按 UTF-8 解码。Git 调用层没有 libgit2，也不直接使用 FFI；终端由 `kyroon_pty`、窗口能力由 `window_manager`（cnativeapi）各自的原生实现提供。可执行文件在启动时解析一次，在 **设置 → Git** 中校验后复用。

**仓库监听。** `RepoWatcher` 订阅文件系统事件，对短时间内的连续事件做防抖，并把 `.git/index` 的变化与 `HEAD`/refs 的变化分开处理。暂存区因 index 变化而刷新，历史视图只在引用变化时重新加载，因此每次 `git status` 都不会让提交图闪烁。Commitree 自身命令触发的事件会在短时间内被忽略。

**状态管理。** 没有引入状态管理库。服务以单例形式暴露 `ValueNotifier` / `ChangeNotifier`，组件只监听自己需要的那一个（`ThemeService.palette`、`RepoWatcher.historyRevision`、`RemoteOperationProgress.active` 等）。

**渲染。** 提交图由 `GitTreeLayout` 计算布局，再由 `GitGraphView` 中的 `CustomPainter` 绘制；标签宽度在布局前先行测量，避免泳道重叠。菜单、按钮、复选框与标题栏都是自绘组件，输入框则以 Material `TextField` 为基础定制外观。

**性能。** 大目录扫描与 `.gitignore` 解析通过 `compute` 放到 isolate 中执行。文件列表与解析后的忽略规则按仓库缓存，5 分钟后失效。

**本地化。** `LocalizationService.t(key)` 查表取词；英文即键名本身，简体中文为内置表，其他语言是启动时发现的 JSON 包。切换语言会让界面在新的语言键下整体重建，译文即时生效。

**主题。** `AppPalette` 定义十个语义颜色（`background`、`surface`、`surfaceAlt`、`border`、`text`、`muted`、`accent`、`hover`、`selection`、`danger`）。浅色与深色编译在内，其余主题从 `themes/` 加载。

---

## 数据存放位置

Commitree 的数据与缓存都放在自身目录中，不落在被打开的仓库里（旧版本的系统配置目录仅作为一次性迁移来源）。下表所有路径均以应用目录为基准，与仓库根目录无关。

| 内容 | 位置 |
| --- | --- |
| 设置 | `<应用目录>/.tmp/settings.json`（若该文件缺失，会一次性读取旧的 `%APPDATA%\Commitree\settings.json` 作为迁移来源） |
| 最近项目 | `<应用目录>/.tmp/recent.json` |
| 上次会话 | `<应用目录>/.tmp/session.json` |
| 版本信息缓存 | `<应用目录>/.tmp/about.json` |
| 按仓库生成的缓存 | `<应用目录>/.tmp/repos/<sha256(仓库路径)>/`（`files.json`、`gitignore.json`） |
| 主题 | `<应用目录>/themes/<名称>/theme.json`（上传的 `.zip` 会解压成同名目录） |
| 语言包 | `<应用目录>/plugins/`（目录内含 `plugin.json`，或单个 `.json` 文件；上传的 `.zip` 解压成同名目录） |

`<应用目录>` 在设置了 `COMMITREE_ROOT` 环境变量时取该值，否则取可执行文件（`commitree.exe`）所在目录。

---

## 主题与语言包

**主题** —— 将 JSON 文件放到 `themes/<名称>/theme.json`（或 `themes/<名称>.json`），或在 **设置 → 选项 → 主题 → 上传** 里选择 `.zip`（自动解压为同名目录）。只有 `background`、`surface`、`text` 是必填项，其余颜色回退到内置调色板；深浅模式根据 `background` 与 `text` 的相对亮度推断。

```json
{
  "name": "MyTheme",
  "colors": {
    "background": "#F4EAE0",
    "surface": "#FFFCF8",
    "text": "#3B2E24",
    "accent": "#C0703A"
  }
}
```

**语言包** —— 插件目录下的 JSON 文件，`name` 是语言下拉里显示的名称，`strings` 是「英文原文 → 译文」的映射；文件可放在 `plugins/<名称>/plugin.json`，也可直接放 `plugins/<名称>.json`，两种形式都支持 `.zip` 上传。英文与简体中文已内置。

```json
{
  "type": "language",
  "name": "Français",
  "strings": { "Settings": "Paramètres", "Cancel": "Annuler" }
}
```

---

## 参与贡献

欢迎提交 issue 与 pull request。发起 pull request 之前：

1. 保持改动聚焦——一个 pull request 只做一件事。
2. 运行 `dart format lib` 与 `flutter analyze`，两者都应无告警。
3. 遵循周边代码风格：文件名使用 `PascalCase.dart`，服务采用单例，界面文案统一走 `LocalizationService` 并补充到内置中文表。
4. 在 pull request 中说明用户可见的行为变化；涉及界面的改动请附截图或录屏。

`test/` 目前仍是 Flutter 模板留下的脚手架，因此 `flutter test` 尚未列入必跑检查——欢迎补充新的 widget 测试。

参与前请阅读 [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)。

---

## 许可证

基于 [MIT 许可证](LICENSE) 发布。Copyright (c) 2026 Shine.
