@echo off
setlocal EnableExtensions
if not defined SQL_SERVER set "SQL_SERVER=localhost\SCMS2022"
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
sqlcmd -S "%SQL_SERVER%" %AUTH_ARGS% -d ScmsDB -b -I -C -f 65001 -i "%~dp0..\06_Triggers\triggers.sql"
exit /b %errorlevel%
