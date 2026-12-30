@echo off
setlocal
REM ============================================================
REM  Builds the plugin into Roblox Studio's local plugins folder,
REM  then builds it again each time a file in src is saved.
REM  Keep the window open while you work. Close it to stop.
REM
REM  Needs Rokit (it installs the other tools):
REM  https://github.com/rojo-rbx/rokit/releases/latest
REM ============================================================

REM  Work from the folder this script is in, wherever it is.
cd /d "%~dp0"

REM  Where Rokit puts its tools. A window opened before Rokit was
REM  installed doesn't know about it yet.
set "PATH=%USERPROFILE%\.rokit\bin;%PATH%"

REM  The pull can replace THIS file while it runs, and Windows would then
REM  carry on at the same position in the new file. So the pull sits in
REM  one bracketed block (read whole before it runs), then the script
REM  starts again from the top of the fresh copy.
REM  --ff-only: your own unfinished changes are never merged or lost.
if /i not "%~1"=="--pulled" (
    echo.
    echo [1/3] Getting the latest version from GitHub...
    git pull --ff-only
    if errorlevel 1 (
        echo.
        echo  Couldn't update from GitHub. Carrying on with the files on this PC.
    )
    "%~f0" --pulled
)

echo.
echo [2/3] Checking the tools and packages...
where rokit >nul 2>nul
if errorlevel 1 goto no_rokit
rokit install
if errorlevel 1 goto tools_failed
wally install
if errorlevel 1 if not exist "Packages\" goto packages_failed

echo.
echo [3/3] Building. Save a file in src and it builds again.
echo  Close this window to stop.
echo.
rojo build plugin.project.json --plugin MBEEE.rbxmx --watch
echo.
echo  The build stopped. The reason should be above.
goto end

:no_rokit
echo.
echo  Rokit isn't installed. Download it for Windows from:
echo    https://github.com/rojo-rbx/rokit/releases/latest
echo  Unzip it, double-click rokit.exe, then run this again.
goto end

:tools_failed
echo.
echo  Rokit couldn't install the tools. The reason should be above.
goto end

:packages_failed
echo.
echo  Wally couldn't download the packages. The reason should be above.

:end
echo.
pause
