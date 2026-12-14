@echo off
REM Wrapper to run the PowerShell logging script from cmd
pushd %~dp0
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run_and_collect_logs.ps1"
popd
pause