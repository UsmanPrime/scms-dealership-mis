@echo off
setlocal EnableExtensions

rem AUTH is windows (uses -E) or sql (uses SQL_USER).
rem For sql, set the SQLCMDPASSWORD environment variable first; sqlcmd reads it, so the password never sits in this file.
if not defined SQL_SERVER set "SQL_SERVER=localhost\SCMS2022"
set "SERVER=%SQL_SERVER%"
if not defined AUTH set "AUTH=windows"
if not defined SQL_USER set "SQL_USER=scms_dev"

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
set "OPTIONS=-S %SERVER% %AUTH_ARGS% -b -I -C -f 65001"
set /a COUNT=0
rem Sample and bulk data are opt-in through load_data.cmd.
for /f "delims=" %%F in ('dir /b /a-d /on *.sql ^| findstr /r "^[0][0-5]_.*\.sql$"') do (
    call :deploy "%%F"
    if errorlevel 1 (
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

:deploy
echo Running %~1
if /i "%~1"=="01_security_setup.sql" (
    sqlcmd %OPTIONS% -d ScmsDB -Q "IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='##MS_DatabaseMasterKey##') THROW 50001, 'Initialize the development key password on this connection.', 1;" >nul 2>nul
    if errorlevel 1 (
        if not exist security.local.sql (
            echo Provision db/security.local.sql first. See docs/database_setup.md.
            exit /b 1
        )
        sqlcmd %OPTIONS% -d master -i security.local.sql,%~1
        exit /b
    )
)
sqlcmd %OPTIONS% -d master -i %~1
exit /b
