@echo off
setlocal EnableExtensions
if not defined SQL_SERVER set "SQL_SERVER=localhost\SCMS2022"
set "OPTIONS=-S %SQL_SERVER% -E -C -b -I -f 65001 -W -w 512 -d ScmsDB"
pushd "%~dp0"
if /i "%~1"=="sample" (
    sqlcmd %OPTIONS% -i 10_sample_data.sql
) else if /i "%~1"=="small" (
    sqlcmd %OPTIONS% -i tests\phase4_small.sql,10_sample_data.sql,11_bulk_data.sql,tests\02_data_validation.sql
) else if /i "%~1"=="full" (
    sqlcmd %OPTIONS% -i 10_sample_data.sql,11_bulk_data.sql,tests\02_data_validation.sql
) else (
    echo Usage: db\load_data.cmd sample^|small^|full
    popd
    exit /b 1
)
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
