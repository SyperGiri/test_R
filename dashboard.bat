@echo off
setlocal EnableExtensions DisableDelayedExpansion
pushd "%~dp0" || exit /b 1
set "REPORT=%CD%\published\extended\reports\report.html"
if not exist "%REPORT%" (
  echo ERROR: Published extended report is missing.
  echo Expected: %REPORT%
  popd
  pause
  exit /b 1
)
start "" "%REPORT%"
popd
exit /b 0
