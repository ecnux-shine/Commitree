@echo off
REM Commitree Windows 安装包本地构建脚本
REM 双击或在终端运行，产出 dist\Commitree-<版本>-windows-x64-setup.exe

REM 开启变量延迟展开
REM 循环里对变量赋值后需要即时读取，不加这个取到的还是旧值
setlocal enabledelayedexpansion

REM 切到项目根目录
REM 脚本在 windows\installer 下，上跳两级才能找到 pubspec.yaml
cd /d "%~dp0..\.."

echo [1/3] 读取版本号...

REM 从 pubspec.yaml 抓 version 行
REM delims 设成 : 与 + ，第 2 段正好是去掉构建号后的版本
for /f "tokens=2 delims=:+" %%a in ('findstr /b /c:"version:" pubspec.yaml') do (
  set "RAW=%%a"
)

REM 去掉行内空格
REM findstr 抓到的值前面带一个空格，不清掉会拼进文件名
set "VERSION=%RAW: =%"

REM 版本号为空说明没抓到
REM 提前退出，避免后面打出 0.0.0 的空包
if "%VERSION%"=="" (
  echo [错误] 无法从 pubspec.yaml 读取 version
  exit /b 1
)
echo     版本: %VERSION%

echo [2/3] 构建 Windows release...

REM 调 flutter 编译
REM 用 call 才能等子进程结束并拿到 errorlevel
call flutter build windows --release
if errorlevel 1 (
  echo [错误] flutter build 失败
  exit /b 1
)

echo [3/3] 编译安装包...

REM 逐个探测 ISCC 安装位置
REM 覆盖 32 位程序目录、64 位目录与用户级安装三种情形
set "ISCC="
for %%p in (
  "%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
  "%ProgramFiles%\Inno Setup 6\ISCC.exe"
  "%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe"
) do (
  if exist %%p set "ISCC=%%~p"
)

REM 一个都没找到就提示去装
REM 附上下载地址，省得用户自己搜
if "%ISCC%"=="" (
  echo [错误] 未找到 ISCC.exe，请先安装 Inno Setup 6：https://jrsoftware.org/isdl.php
  exit /b 1
)

REM 传入版本与产物路径编译
REM 两个宏与 CI 里 release.yml 用的是同一套，本地与线上行为一致
"%ISCC%" "/DMyAppVersion=%VERSION%" "/DMyAppSource=%CD%\build\windows\x64\runner\Release" "windows\installer\commitree.iss"
if errorlevel 1 (
  echo [错误] 安装包编译失败
  exit /b 1
)

REM 列出产物
REM 只显示 exe，避免 dist 下其他文件干扰阅读
echo.
echo [完成] 安装包输出目录：%CD%\dist
dir /b dist\*.exe

REM 还原环境变量作用域
REM 避免影响调用方 shell
endlocal