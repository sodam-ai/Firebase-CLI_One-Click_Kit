@echo off
>>"%FAKE_LOG%" echo winget %*
if not defined FAKE_FAIL exit /b 0
echo winget %*| findstr /l /c:"%FAKE_FAIL%" >nul
if errorlevel 1 exit /b 0
exit /b 1
