@echo off
setlocal
set "entry=%~dp0..\share\Shuttle\shuttle.cmake"
if not exist "%entry%" set "entry=%~dp0..\shuttle.cmake"
cmake -P "%entry%" -- %*
exit /b %errorlevel%
