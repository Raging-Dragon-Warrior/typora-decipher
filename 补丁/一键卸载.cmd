@echo off
chcp 936 >nul
setlocal
title Typora ÓÀ¾ÃÊÔÓÃ²¹¶¡ - Ò»¼üÐ¶ÔØ
cd /d "%~dp0"
taskkill /f /im Typora.exe >nul 2>&1
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall_all.ps1"
echo.
pause
