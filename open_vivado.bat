@echo off
setlocal
set "K7_ROOT=%~dp0"
set "TEMP=%K7_ROOT%temp"
set "TMP=%K7_ROOT%temp"
if not exist "%TEMP%" mkdir "%TEMP%"
if not exist "%K7_ROOT%build\k7_clean.xpr" (
    echo Project not found. Create it in Vivado as described in README.md.
    exit /b 2
)
cd /d "%K7_ROOT%build"
if exist "%K7_ROOT%scripts\configure_layout.tcl" (
    call "E:\software\vivado\Vivado\2020.2\bin\vivado.bat" "%K7_ROOT%build\k7_clean.xpr" -source "%K7_ROOT%scripts\configure_layout.tcl"
) else (
    call "E:\software\vivado\Vivado\2020.2\bin\vivado.bat" "%K7_ROOT%build\k7_clean.xpr"
)
endlocal
