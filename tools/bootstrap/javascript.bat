@echo off

set "BUN_VERSION="
for /f "tokens=2 delims==" %%v in ('findstr /b "export BUN_VERSION=" "%~dp0..\..\dependencies.sh" 2^>nul') do set "BUN_VERSION=%%v"
set "BUN_CACHE=%~dp0.cache"
if defined TG_BOOTSTRAP_CACHE set "BUN_CACHE=%TG_BOOTSTRAP_CACHE%"
if defined BUN_VERSION if exist "%BUN_CACHE%\bun-v%BUN_VERSION%-x64\bun.exe" goto use_cached_bun

:: Call pwsh if available
set "powershellCmd=powershell"
where pwsh >nul 2>nul
if %errorlevel%==0 (
    set "powershellCmd=pwsh"
)

call %powershellCmd% -NoLogo -ExecutionPolicy Bypass -File "%~dp0\javascript_.ps1" Download-Bun
for /f "tokens=* USEBACKQ" %%s in (`
    call %powershellCmd% -NoLogo -ExecutionPolicy Bypass -File "%~dp0\javascript_.ps1" Get-Path
`) do (
    set "PATH=%%s;%PATH%"
)
goto run_bun
:use_cached_bun
set "PATH=%BUN_CACHE%\bun-v%BUN_VERSION%-x64;%PATH%"
:run_bun
where bun.exe >nul 2>nul
if %errorlevel% == 0 (
    echo | set /p printed_str="Using vendored Bun "
    call bun.exe --version
    call bun.exe %*
    goto exit_with_last_error_level
)
echo "javascript.bat: Failed to bootstrap Bun!"
%COMSPEC% /c exit 1

:exit_with_last_error_level
if not %errorlevel% == 0 %COMSPEC% /c exit %errorlevel% >nul
