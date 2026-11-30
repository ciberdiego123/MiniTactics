@echo off
rem Runs the GUT unit tests in test/ without opening a window.
set GODOT=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe
rem Import first so GUT's classes are registered on a fresh checkout.
"%GODOT%" --headless --path "%~dp0." --import >nul 2>&1
"%GODOT%" --headless --path "%~dp0." -s res://addons/gut/gut_cmdln.gd
pause
