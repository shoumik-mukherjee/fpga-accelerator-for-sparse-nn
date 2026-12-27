@echo off
rem Double-click: programs the EDGE Artix 7 over JTAG (never the flash) and pings it. Work is done by scripts\board_up_edge.py.
setlocal
cd /d "%~dp0"
set "PY=D:\Shoumik\fpga-accelerator-for-sparse-nn\.venv\Scripts\python.exe"
set "BIT=board\out\phase5_edge\edge_phase5.bit"
set "SAFE=D:\Shoumik\safe\phase5-edge\edge_phase5.bit"
set "WHY="
set "RC=1"
echo.
echo   EDGE Artix 7: program the board
echo   1. Close the dashboard page and Vivado first: the dashboard holds the COM port.
echo   2. USB cable in U9, power switch SW2 on USB, board switched on. No other FPGA board connected.
echo.
if not exist "%BIT%" echo   %BIT% is missing, using the safe copy.
if not exist "%BIT%" set "BIT=%SAFE%"
if not exist "%BIT%" set "WHY=No bitstream: neither board\out\phase5_edge\edge_phase5.bit nor %SAFE% exists."
if not exist "%PY%" set "WHY=Python not found: %PY%"
if not defined WHY "%PY%" scripts\board_up_edge.py --bit "%BIT%" %*
if not defined WHY set "RC=%ERRORLEVEL%"
echo.
echo ================================================================
echo.
if "%RC%"=="0" echo      BOARD READY
if "%RC%"=="0" echo      Next: double-click 2_Open_Dashboard.bat
if not "%RC%"=="0" echo      BOARD NOT READY
if defined WHY echo      %WHY%
if not "%RC%"=="0" if not defined WHY echo      The reason is in the last line above this block.
echo.
echo ================================================================
pause
exit /b %RC%
