@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
set "ENTRY_SCRIPT=%SCRIPT_DIR%Start-CfaManager.ps1"

where pwsh >nul 2>nul
if %errorlevel%==0 (
    pwsh -NoProfile -ExecutionPolicy Bypass -File "%ENTRY_SCRIPT%" %*
    exit /b %errorlevel%
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%ENTRY_SCRIPT%" %*
exit /b %errorlevel%
