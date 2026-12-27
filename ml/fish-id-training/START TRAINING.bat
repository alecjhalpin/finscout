@echo off
cd /d "%~dp0"
title FinScout training - leave this window open
venv\Scripts\python.exe -u run.py --hours 16
pause
