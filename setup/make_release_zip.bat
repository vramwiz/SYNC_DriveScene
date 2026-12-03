@echo off
setlocal

rem Copyright (c) 2026 VRAMWIZ
rem SPDX-License-Identifier: GPL-3.0-only
rem Package the existing SYNC_DriveScene Release AUF2 and update its catalog hash.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0make_release_zip.ps1" %*
set "packageExitCode=%errorlevel%"
exit /b %packageExitCode%
