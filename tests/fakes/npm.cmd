@echo off
>>"%FAKE_LOG%" echo npm %*
if not defined FAKE_FAIL goto run
echo npm %*| findstr /l /c:"%FAKE_FAIL%" >nul
if errorlevel 1 goto run
echo npm ERR! fake failure
exit /b 1
:run
if "%~1 %~2 %~3"=="config get prefix" goto prefix
if defined FAKE_SLEEP if "%~1"=="%FAKE_SLEEP%" ping -n 6 127.0.0.1 >nul
if "%~1"=="-v" echo 11.0.0
if "%~1"=="view" echo 15.0.0
if "%~1"=="uninstall" del "%~dp0firebase.cmd"
if "%~1"=="install" if exist "%~dp0firebase.cmd.off" copy /y "%~dp0firebase.cmd.off" "%~dp0firebase.cmd" >nul
exit /b 0
:prefix
echo %~dp0
exit /b 0
