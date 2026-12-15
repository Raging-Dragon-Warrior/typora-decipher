@echo off
chcp 936 >nul
setlocal
title Typora 永久试用补丁 - 一键安装
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup_all.ps1" %*
echo.
pause
