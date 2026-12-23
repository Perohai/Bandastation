@echo off
setlocal

set "PYTHON_VERSION="
for /f "tokens=2 delims==" %%v in ('findstr /b "export PYTHON_VERSION=" "%~dp0..\..\dependencies.sh" 2^>nul') do set "PYTHON_VERSION=%%v"
set "PYTHON_CACHE=%~dp0.cache"
if defined TG_BOOTSTRAP_CACHE set "PYTHON_CACHE=%TG_BOOTSTRAP_CACHE%"
if not defined PYTHON_VERSION goto fallback_ps
set "PYTHON_DIR=%PYTHON_CACHE%\python-%PYTHON_VERSION%"
if not exist "%PYTHON_DIR%\python.exe" goto fallback_ps
if not exist "%PYTHON_DIR%\Scripts\pip.exe" goto fallback_ps
if not exist "%PYTHON_DIR%\requirements.txt" goto fallback_ps
fc /b "%~dp0..\requirements.txt" "%PYTHON_DIR%\requirements.txt" >nul 2>nul
if errorlevel 1 goto fallback_ps

"%PYTHON_DIR%\python.exe" -u %*
exit /b %errorlevel%

:fallback_ps
call powershell.exe -NoLogo -ExecutionPolicy Bypass -File "%~dp0\python_.ps1" %*
exit /b %errorlevel%
