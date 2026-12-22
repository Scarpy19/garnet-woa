@echo off
rem Double-click on the phone: asks for administrator rights and runs remove_drivers.ps1.
powershell -NoProfile -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File """%~dp0remove_drivers.ps1"""'"
if errorlevel 1 pause
