@echo off
setlocal
rem ==========================================================================
rem run_img_sim.bat: image simulation of tb_img_matrix_3x3_gen with Questa.
rem Inputs come from tb\pic (python scripts\gen_test_bmp.py makes them), output frames go to
rem tb\pic\out\<run>\dut_out_f<n>.bmp, logs to scripts\logs\img_<run>.log.
rem A run stops by itself after FRAME_NUM frames; MAX_SIM_MS only ends a run that hangs.
rem Usage: run_img_sim.bat           all runs
rem        run_img_sim.bat waves     all runs, waveforms saved to scripts\logs\img_<run>.wlf
rem ==========================================================================

set "QUESTA=A:\software\Questa\questa24.1\win64"
set "MAX_SIM_MS=2000"
set "TOP=tb_img_matrix_3x3_gen"
for %%i in ("%~dp0..") do set "ROOT=%%~fi"
set "RTL=%ROOT%\rtl"
set "TB=%ROOT%\tb"
set "PIC=%ROOT%\tb\pic"
set "LOGS=%~dp0logs"
set "WORK=%TEMP%\img_sim_questa_work"
set "LIB=%WORK:\=/%"
rem LIB: the same folder with forward slashes, vsim -lib does not take backslashes
set "WAVE_CMD="
if /i "%~1"=="waves" set "WAVE_CMD=log -r /%TOP%/*; "
set "FAIL=0"

if not exist "%LOGS%" mkdir "%LOGS%"
if not exist "%PIC%\gray_640x480.bmp" python "%~dp0gen_test_bmp.py" || goto :error

rem ---- compile ----
if exist "%WORK%" rmdir /s /q "%WORK%"
"%QUESTA%\vlib" "%LIB%" > nul || goto :error
"%QUESTA%\vlog" -sv -svinputport=net -work "%LIB%" +incdir+"%RTL%" +incdir+"%RTL%\matrix_3x3_gen" ^
    "%RTL%\ip\fifo\isp_dc_fifo.sv" "%RTL%\matrix_3x3_gen\matrix_3x3_gen.sv" ^
    "%TB%\img\bmp_pkg.sv" "%TB%\img\axis_img_source.sv" "%TB%\img\axis_img_save.sv" ^
    "%TB%\tb_img_matrix_3x3_gen.sv" > "%LOGS%\img_compile.log" 2>&1
if errorlevel 1 (
    type "%LOGS%\img_compile.log"
    goto :error
)
echo Compile done, see scripts\logs\img_compile.log

rem ---- runs: name  PIXEL_TAP_NUM  CHANNEL_NUM  image ----
rem gray files with CHANNEL_NUM 1 (8-bit output files), color files with CHANNEL_NUM 3 (24-bit output files);
rem PIXEL_TAP_NUM 2 with 642x480 top-down files, whose rows are padded to 4 bytes
call :run tap4_gray      4  1  gray_640x480.bmp
call :run tap4_color     4  3  color_640x480.bmp
call :run tap2_gray_td   2  1  gray_642x480_td.bmp
call :run tap2_color_td  2  3  color_642x480_td.bmp

echo.
if "%FAIL%"=="0" (echo IMAGE SIMULATION DONE) else (echo IMAGE SIMULATION NOT DONE, see scripts\logs\img_*.log)
pause
exit /b %FAIL%

rem ---- one run: %1 name  %2 PIXEL_TAP_NUM  %3 CHANNEL_NUM  %4 input image in tb\pic ----
:run
set "OUT=%PIC%\out\%~1"
if not exist "%OUT%" mkdir "%OUT%"
del /q "%OUT%\*.bmp" 2> nul
rem run returns on $stop or after MAX_SIM_MS; exit code 0 only when the testbench set test_complete
set "DO=onerror {quit -code 1}; %WAVE_CMD%run %MAX_SIM_MS% ms; if {[examine -radix decimal /%TOP%/test_complete] != 0} {quit -code 0} else {quit -code 1}"
echo Running %~1 ...
"%QUESTA%\vsim" -c -voptargs=+acc -lib "%LIB%" %TOP% -gPIXEL_TAP_NUM=%~2 -gCHANNEL_NUM=%~3 ^
    +IMG="%PIC%\%~4" +OUT_DIR="%OUT%" -do "%DO%" ^
    -l "%LOGS%\img_%~1.log" -wlf "%LOGS%\img_%~1.wlf" > "%LOGS%\img_%~1.log.console" 2>&1
set "RC=%errorlevel%"
set "N=0"
set "NAME=%~1                    "
for %%f in ("%OUT%\*.bmp") do set /a N+=1
if "%RC%"=="0" (echo   %NAME:~0,20% DONE      %N% frames) else (echo   %NAME:~0,20% NOT DONE  %N% frames & set "FAIL=1")
exit /b

:error
echo IMAGE SIMULATION FAILED TO START
pause
exit /b 1
