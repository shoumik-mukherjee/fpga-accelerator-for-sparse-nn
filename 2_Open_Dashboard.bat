@echo off
rem Double-click: opens the dashboard demo in Chrome, else Edge, else Brave. Never the default browser: the board link
rem needs Web Serial.
setlocal
cd /d "%~dp0"
set "PAGE=file:///%~dp0dashboard/index.html#/demo"
set "PAGE=%PAGE:\=/%"
set "CHROME=C:\Program Files\Google\Chrome\Application\chrome.exe"
set "EDGE=C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
set "BRAVE=C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe"
set "APP="
if exist "%BRAVE%" set "APP=%BRAVE%"
if exist "%EDGE%" set "APP=%EDGE%"
if exist "%CHROME%" set "APP=%CHROME%"
if defined APP echo Opening the dashboard demo with %APP%
if defined APP start "" "%APP%" "%PAGE%"
if defined APP exit /b 0
echo No Chrome, Edge or Brave was found:
echo   %CHROME%
echo   %EDGE%
echo   %BRAVE%
echo Install Chrome: the board link needs Web Serial.
pause
exit /b 1
