@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "IMAGE=spacecyber:local"
set "ROOT=%CD%\results"
echo === Space Cyber Incidents: online update ===
echo Experimental mode. Internet access required.
docker info >nul 2>&1
if errorlevel 1 (
  echo ERROR: Start Docker Desktop and try again.
  goto :fail
)
if /i "%~1"=="--build" goto :build
docker image inspect "%IMAGE%" >nul 2>&1
if errorlevel 1 goto :build
goto :run
:build
docker build -t "%IMAGE%" .
if errorlevel 1 goto :fail
:run
if not exist "%ROOT%\history\" mkdir "%ROOT%\history"
if not exist "%ROOT%\history\" goto :fail
docker run --rm -e SPACECYBER_CACHE=/results/cache --mount "type=bind,source=%ROOT%,target=/results" "%IMAGE%" update /results/history
if errorlevel 1 goto :fail
set "NEW="
for /f "delims=" %%D in ('dir /b /ad /o:-n "%ROOT%\history\update-20*" 2^>nul') do if not defined NEW if exist "%ROOT%\history\%%D\RUN_COMPLETE.txt" set "NEW=%ROOT%\history\%%D"
if not defined NEW goto :fail
if not exist "%NEW%\reports\report.html" goto :fail
echo SUCCESS: %NEW%
start "" "%NEW%\reports\report.html"
popd
pause
exit /b 0
:fail
echo ERROR: Update did not complete successfully. Previous successful results and published data were not replaced.
popd
pause
exit /b 1
