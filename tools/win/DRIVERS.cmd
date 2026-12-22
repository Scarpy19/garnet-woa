@echo off
rem Double-click on the phone: asks for administrator rights and runs drivers_step.ps1.
powershell -NoProfile -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File """%~dp0drivers_step.ps1""" %*'"
if errorlevel 1 pause
