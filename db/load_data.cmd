@echo off
setlocal EnableExtensions
if not defined SQL_SERVER set "SQL_SERVER=localhost\SCMS2022"
set "OPTIONS=-S %SQL_SERVER% -E -C -b -I -f 65001 -W -w 512 -d ScmsDB"
pushd "%~dp0"
if /i "%~1"=="sample" goto preflight
if /i "%~1"=="small" goto preflight
if /i "%~1"=="full" goto preflight
echo Usage: db\load_data.cmd sample^|small^|full
popd
exit /b 1

:preflight
sqlcmd %OPTIONS% -Q "IF OBJECT_ID(N'dbo.trg_Payment_PostLedger',N'TR') IS NOT NULL THROW 50025,'Load historical seed data before deploying the transaction triggers.',1;"
if errorlevel 1 (
    popd
    exit /b 1
)
if /i "%~1"=="sample" (
    sqlcmd %OPTIONS% -i 10_sample_data.sql
) else if /i "%~1"=="small" (
    sqlcmd %OPTIONS% -i tests\Small_Dataset_Config.sql,10_sample_data.sql,11_bulk_data.sql,tests\02_data_validation.sql
) else if /i "%~1"=="full" (
    sqlcmd %OPTIONS% -i 10_sample_data.sql,11_bulk_data.sql,tests\02_data_validation.sql
)
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
