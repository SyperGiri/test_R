@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "ROOT=%CD%\results"
set "WORK=_final_work_%RANDOM%_%RANDOM%"
set "ARCHIVE=%CD%\..\test_R_archive"
docker info >nul 2>&1
if errorlevel 1 goto :fail
docker image inspect spacecyber:local >nul 2>&1
if errorlevel 1 goto :fail
if not exist "%ROOT%\cache\full_text_cache.rds" goto :fail
if exist "%ROOT%\%WORK%" goto :fail
mkdir "%ROOT%\%WORK%" || goto :fail
docker run --rm --network none --mount "type=bind,source=%ROOT%,target=/results" --mount "type=bind,source=%CD%\scripts,target=/opt/project/scripts,readonly" --mount "type=bind,source=%CD%\reports,target=/opt/project/reports,readonly" --mount "type=bind,source=%CD%\data\reference,target=/opt/project/data/reference,readonly" --mount "type=bind,source=%CD%\data\processed,target=/opt/project/data/processed,readonly" --entrypoint Rscript spacecyber:local --vanilla /opt/project/scripts/finish.R /results/%WORK%
if errorlevel 1 goto :fail
set "NEW="
for /d %%D in ("%ROOT%\%WORK%\update-test-*") do if exist "%%~fD\RUN_COMPLETE.txt" set "NEW=%%~fD"
if not defined NEW goto :fail
if not exist "%NEW%\reports\report.html" goto :fail
if not exist "%NEW%\reports\exec-summary.html" goto :fail
set "OLD="
if not exist "%ROOT%\final" goto :publish
if not exist "%ARCHIVE%\" mkdir "%ARCHIVE%"
if not exist "%ARCHIVE%\" goto :fail
set "OLD=%ARCHIVE%\previous-%WORK%"
if exist "%OLD%" goto :fail
move "%ROOT%\final" "%OLD%" >nul
if errorlevel 1 goto :fail
:publish
move "%NEW%" "%ROOT%\final" >nul
if errorlevel 1 goto :rollback
rd "%ROOT%\%WORK%" >nul 2>&1
echo SUCCESS: %ROOT%\final
start "" "%ROOT%\final\reports\report.html"
popd
pause
exit /b 0
:rollback
if defined OLD if not exist "%ROOT%\final" move "%OLD%" "%ROOT%\final" >nul
:fail
echo ERROR: Check Docker, cache and output above. Original data was not replaced.
popd
pause
exit /b 1
