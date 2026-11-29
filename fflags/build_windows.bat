@echo off
setlocal
x86_64-w64-mingw32-g++ -std=c++17 -O2 -Wall -Wextra -municode -mwindows -static fflags_lite_native.cpp -lcomctl32 -lcomdlg32 -lurlmon -lole32 -o FFlagsLite.exe
if errorlevel 1 exit /b 1
powershell -NoProfile -Command "Compress-Archive -Force -Path FFlagsLite.exe,fflags_bloxfruits_fps.json,README.md -DestinationPath FFlagsLite-win64.zip"
