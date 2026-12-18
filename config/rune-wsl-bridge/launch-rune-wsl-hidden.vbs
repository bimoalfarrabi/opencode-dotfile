' launch hidden - double click this instead of bat if you don't want any console window at all
Set WshShell = CreateObject("WScript.Shell")
' Run bat hidden
WshShell.Run """%~dp0launch-rune-wsl.bat""", 0, False
