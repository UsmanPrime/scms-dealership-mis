@echo off
setlocal EnableExtensions

rem AUTH is windows (uses -E) or sql (uses SQL_USER).
rem For sql, set the SQLCMDPASSWORD environment variable first; sqlcmd reads it, so the password never sits in this file.
set "SERVER=localhost"
set "AUTH=windows"
set "SQL_USER=scms_dev"

if /i "%AUTH%"=="windows" (
    set "AUTH_ARGS=-E"
) else if /i "%AUTH%"=="sql" (
    set "AUTH_ARGS=-U %SQL_USER%"
) else (
    echo AUTH must be windows or sql.
    exit /b 1
)

where sqlcmd >nul 2>nul
if errorlevel 1 (
    echo sqlcmd was not found on PATH.
    exit /b 1
)

pushd "%~dp0"

set /a COUNT=0
rem -I turns QUOTED_IDENTIFIER ON like SSMS. -C trusts the local self signed certificate. -f 65001 reads files as UTF-8.
for /f "delims=" %%F in ('dir /b /a-d /on *.sql ^| findstr /r "^[0-9][0-9]_.*\.sql$"') do (
    echo Running %%F
    sqlcmd -S "%SERVER%" %AUTH_ARGS% -d master -b -I -C -f 65001 -i "%%F"
    if errorlevel 1 (
        echo.
        echo FAILED: %%F
        popd
        exit /b 1
    )
    set /a COUNT+=1
)

popd
echo.
echo Done. %COUNT% script(s) ran without errors.
exit /b 0
