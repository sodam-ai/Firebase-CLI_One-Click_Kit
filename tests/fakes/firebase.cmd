@echo off
>>"%FAKE_LOG%" echo firebase %*
if not defined FAKE_FAIL goto run
echo firebase %*| findstr /l /c:"%FAKE_FAIL%" >nul
if errorlevel 1 goto run
echo Error: fake failure
exit /b 1
:run
if defined FAKE_SLEEP if "%~1"=="%FAKE_SLEEP%" ping -n 6 127.0.0.1 >nul
if "%~1"=="--version" echo 15.0.0
if "%~1"=="projects:list" echo {"status":"success","result":[{"projectId":"demo-project-1","displayName":"Demo"}]}
if "%~1"=="use" if defined FAKE_PROJECT echo %FAKE_PROJECT%
if "%~1"=="use" if defined FAKE_PROJECT echo Update available: please upgrade
exit /b 0
