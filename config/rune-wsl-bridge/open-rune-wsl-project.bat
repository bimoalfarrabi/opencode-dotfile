@echo off
setlocal
REM Opens the Windows folder picker inside WSL (~/koding), registers the
REM picked folder on the WSL backend, creates a fresh session there, then
REM launches Rune Desktop against the same backend.
REM Usage:
REM   open-rune-wsl-project.bat                          (picker)
REM   open-rune-wsl-project.bat /home/viasco/koding/wbs  (direct Linux path)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0launch-rune-wsl.ps1" -PromptFolder -ProjectFolder "%~1"
pause
