@echo off
setlocal
set "EDITOR_FILE=%~1"
if not defined EDITOR_FILE if defined HITORI_EDITOR set "EDITOR_FILE=%HITORI_EDITOR%"
if not defined EDITOR_FILE for %%C in (Release Debug RelWithDebInfo) do if not defined EDITOR_FILE if exist "%~dp0..\..\Build\Bin\%%C-windows-x86_64\HitoriEditor.exe" set "EDITOR_FILE=%~dp0..\..\Build\Bin\%%C-windows-x86_64\HitoriEditor.exe"
if not defined EDITOR_FILE goto :missing
if not exist "%EDITOR_FILE%" goto :missing
for %%E in ("%EDITOR_FILE%") do start "" /D "%%~dpE" "%%~fE" "%~dp0JungleCampusSurvey.hproject"
exit /b 0
:missing
echo Usage: %~nx0 "C:\path\to\HitoriEditor.exe"
exit /b 1
