@echo off
rem do not run programs that merely sit in this folder
set "NoDefaultCurrentDirectoryInExePath=1"
chcp 65001 >nul
title Firebase Kit - Start Here (Korean)
cd /d "%~dp0"

REM ============================================
REM   Korean guide launcher. All Korean text lives
REM   in lib\start.ps1 (UTF-8 BOM) so cmd never
REM   mangles it. This .bat stays ASCII on purpose.
REM ============================================

REM The dashboard window first; the old Korean guide if it cannot open
if not exist "%~dp0lib\dash_launch.ps1" goto :CLASSIC
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0lib\dash_launch.ps1" -Screen home
if "%errorlevel%"=="0" exit /b 0
:CLASSIC
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0lib\start.ps1"
if %errorlevel% NEQ 0 (
    echo.
    echo [!] Could not open the Korean guide.
    echo     You can still use INSTALL.bat / RUN.bat / UNINSTALL.bat directly.
    echo.
    pause
)
exit /b 0
