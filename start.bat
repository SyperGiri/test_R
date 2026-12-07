@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "IMAGE=spacecyber:local"
set "ROOT=%CD%\results"
set "WORK=_snapshot_work_%RANDOM%_%RANDOM%"
set "ARCHIVE=%CD%\..\test_R_archive"

echo === Space Cyber Incidents ===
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
if not exist "%ROOT%\" mkdir "%ROOT%"
if not exist "%ROOT%\" goto :fail
if exist "%ROOT%\%WORK%" goto :fail
mkdir "%ROOT%\%WORK%" || goto :fail

echo Running saved snapshot without internet...
docker run --rm --network none --mount "type=bind,source=%ROOT%,target=/results" "%IMAGE%" snapshot "/results/%WORK%"
if errorlevel 1 goto :fail
set "NEW="
for /d %%D in ("%ROOT%\%WORK%\snapshot-*") do if exist "%%~fD\RUN_COMPLETE.txt" set "NEW=%%~fD"
if not defined NEW goto :fail
if not exist "%NEW%\reports\report.html" goto :fail
if not exist "%NEW%\reports\exec-summary.html" goto :fail

set "OLD="
if not exist "%ROOT%\latest" goto :publish
if not exist "%ARCHIVE%\" mkdir "%ARCHIVE%"
if not exist "%ARCHIVE%\" goto :fail
set "OLD=%ARCHIVE%\previous-%WORK%"
if exist "%OLD%" goto :fail
move "%ROOT%\latest" "%OLD%" >nul
if errorlevel 1 goto :fail

:publish
move "%NEW%" "%ROOT%\latest" >nul
if errorlevel 1 goto :rollback
rd "%ROOT%\%WORK%" >nul 2>&1
echo SUCCESS: %ROOT%\latest
start "" "%ROOT%\latest\reports\report.html"
popd
pause
exit /b 0

:rollback
if defined OLD if not exist "%ROOT%\latest" move "%OLD%" "%ROOT%\latest" >nul

:fail
echo ERROR: Run or publishing failed. Existing data and test files were not deleted.
echo Check the messages above. Any new work is under results\%WORK%.
popd
pause
exit /b 1
