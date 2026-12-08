@echo off

@rem utf-8 로 인식
chcp 65001 >nul

set "APP_NAME=fastrun"
set "APP_VER="
set BUN_SRC=C:\project\pto\node-sidnft-firebase\pi4server\cmd_light.ts
set BUN_TOOL=bun %BUN_SRC%
set BUN_YN=bun C:\project\pto\node-sidnft-firebase\pi4server\index_yn.ts


rem 명령어 리턴으로 set 하기
rem rem bun "%BUN_SRC%" get_value --file pubspec.yaml --search version:
rem rem for /f "usebackq tokens=2 delims==" %%A in (`cmd /c bun %BUN_SRC% get_value --file pubspec.yaml --search version: --no_cut`) do set "APP_VER=%%A"
rem for /f "usebackq delims==" %%A in (bun %BUN_SRC% get_value --file pubspec.yaml --search version:`) do set "APP_VER=%%A"


echo SET_APP_VER - START
rem 리턴을 파일로 받아  set 하기
del .deploy_app_ver
bun "%BUN_SRC%" get_value --file pubspec.yaml --search version: > .deploy_app_ver
if %errorlevel% NEQ 0 (
    echo SET_APP_VER_FAIL
    exit 1
)
set /p "APP_VER="< .deploy_app_ver
rem del lib\version.dart
%BUN_TOOL% make_ver lib\version.dart
del .deploy_app_ver
echo SET_APP_VER - DONE


echo SET_BUILD_DATE - START
%BUN_TOOL% make_build_date lib\builddate.dart
echo SET_BUILD_DATE - START



echo DEPLOY : %APP_NAME%  %APP_VER%
%BUN_TOOL% menus


rem %BUN_TOOL% input_yn ANDROID BUILD
echo:
rem echo ANDROID BUILD
rem %BUN_YN%
%BUN_TOOL% is_select android
if %errorlevel% EQU 0 (
    rem echo 빌드합니다. (Exit Code: %errorlevel%)
    echo ANDROID BUILD
    echo BUILD START
    %BUN_TOOL% stopwatch --start %APP_NAME%
    cmd /C flutter.bat build appbundle --release
    if %errorlevel% NEQ 0 (
        echo BUILD FAIL
        exit %errorlevel%
    )

    echo BUILD OK
    %BUN_TOOL% stopwatch --stop %APP_NAME%
    echo:

    echo ANDROID COPY
    echo f | xcopy /Y/Q .\build\app\outputs\bundle\release\app-release.aab C:\project\output\%APP_NAME%-%APP_VER%.aab
    echo OUTPUT: C:\project\output\%APP_NAME%-%APP_VER%.aab
    echo:

    echo ANDROID OUTPUT 
    echo C:\project\output\
    echo:

    echo PLAY-STORE CONSOLE
    echo https://play.google.com/console/u/0/developers/4621696790078628729/app/4974675516456113212/app-dashboard
    echo:
) else (
    rem echo 취소했습니다. (Exit Code: %errorlevel%)
)



rem %BUN_TOOL% input_yn echo WEB BUILD
rem echo WEB BUILD
rem %BUN_YN%
%BUN_TOOL% is_select web
if %errorlevel% EQU 0 (
    rem echo 빌드합니다. (Exit Code: %errorlevel%)
    echo WEB BUILD
    echo BUILD START
    %BUN_TOOL% stopwatch --start %APP_NAME%
    cmd /C flutter.bat build web --release --base-href /%APP_NAME%/web/
    if %errorlevel% NEQ 0 (
        echo BUILD FAIL
        exit %errorlevel%
    )

    echo BUILD OK
    echo WEB COPY
    rmdir /s /q "C:\project\pto\cflare-res\res-2\%APP_NAME%\web"
    xcopy /Y/S/Q .\build\web C:\project\pto\cflare-res\res-2\%APP_NAME%\web\
    rmdir /s /q "C:\project\output\%APP_NAME%_web_%APP_VER%"
    xcopy /Y/S/Q .\build\web C:\project\output\%APP_NAME%_web_%APP_VER%\
    %BUN_TOOL% stopwatch --stop %APP_NAME%

    echo WEB OUTPUT
    echo C:\project\pto\cflare-res\res-2\%APP_NAME%\web\
    echo:

    echo WEB PAGE
    echo https://gotothemetaverse.github.io/%APP_NAME%/web/
    echo:
) else (
    rem echo 취소했습니다. (Exit Code: %errorlevel%)
)




rem %BUN_TOOL% input_yn WINDOWS BUILD
rem echo WINDOWS BUILD
rem %BUN_YN%
%BUN_TOOL% is_select windows
if %errorlevel% EQU 0 (
    rem echo 빌드합니다. (Exit Code: %errorlevel%)
    echo WINDOWS BUILD
    echo BUILD START
    %BUN_TOOL% stopwatch --start %APP_NAME%
    cmd /C flutter.bat build windows
    if %errorlevel% NEQ 0 (
        echo BUILD FAIL
        exit %errorlevel%
    )

    echo BUILD OK
    echo WINDOWS COPY
    rmdir /s /q "C:\project\output\%APP_NAME%_win_%APP_VER%\"
    xcopy /Y/S/Q .\build\windows\x64\runner\Release C:\project\output\%APP_NAME%_win_%APP_VER%\
    %BUN_TOOL% stopwatch --stop %APP_NAME%

    echo WINDOWS OUTPUT
    echo C:\project\output\%APP_NAME%_win_%APP_VER%\
    echo:
) else (
    rem echo 취소했습니다. (Exit Code: %errorlevel%)
)






%BUN_TOOL% is_select msix
if %errorlevel% EQU 0 (
    rem echo 빌드합니다. (Exit Code: %errorlevel%)
    echo MSIX BUILD START
    %BUN_TOOL% stopwatch --start %APP_NAME%
    cmd /C dart run msix:create --store
    if %errorlevel% NEQ 0 (
        echo BUILD FAIL
        exit %errorlevel%
    )

    echo BUILD OK
    echo MSIX COPY
    mkdir C:\project\output\%APP_NAME%_%APP_VER%_msix
    xcopy /Y/S/Q .\build\windows\x64\runner\Release\FastRun.msix C:\project\output\%APP_NAME%_%APP_VER%_msix
    %BUN_TOOL% stopwatch --stop %APP_NAME%

    echo MSIX OUTPUT
    echo C:\project\output\%APP_NAME%_%APP_VER%_msix
    echo:
) else (
    rem echo 취소했습니다. (Exit Code: %errorlevel%)
)





%BUN_TOOL% is_select msix_debug
if %errorlevel% EQU 0 (
    rem echo 빌드합니다. (Exit Code: %errorlevel%)
    echo MSIX_DEBUG BUILD START
    %BUN_TOOL% stopwatch --start %APP_NAME%
    cmd /C dart run msix:create
    if %errorlevel% NEQ 0 (
        echo BUILD FAIL
        exit %errorlevel%
    )

    echo BUILD OK
    echo MSIX_DEBUG COPY
    rem 폴더 없이 파일로 출력
    rem mkdir C:\project\output\%APP_NAME%_%APP_VER%_msix
    echo f | xcopy /Y/S/Q .\build\windows\x64\runner\Release\FastRun.msix C:\project\output\%APP_NAME%_%APP_VER%_debug.msix
    %BUN_TOOL% stopwatch --stop %APP_NAME%

    echo MSIX_DEBUG OUTPUT
    echo C:\project\output
    echo %APP_NAME%_%APP_VER%_debug.msix
    echo:
) else (
    rem echo 취소했습니다. (Exit Code: %errorlevel%)
)

