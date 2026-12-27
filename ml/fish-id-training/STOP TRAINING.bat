@echo off
cd /d "%~dp0"
echo stop> STOP
echo Training will save its progress and stop within a minute.
timeout /t 8
