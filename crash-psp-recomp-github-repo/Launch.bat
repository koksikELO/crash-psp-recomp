@echo off
rem Crash PSP Recomp Launcher - double-click to start.
powershell -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0launcher.ps1"
if errorlevel 1 pause
