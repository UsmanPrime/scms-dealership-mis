#!/usr/bin/env bash
set -euo pipefail

# AUTH is windows (uses -E) or sql (uses SQL_USER).
# For sql, export SQLCMDPASSWORD first; sqlcmd reads it, so the password never sits in this file.
SERVER="${SQL_SERVER:-localhost\\SCMS2022}"
AUTH="${AUTH:-windows}"
SQL_USER="${SQL_USER:-scms_dev}"

case "$AUTH" in
    windows) auth_args=(-E) ;;
    sql) auth_args=(-U "$SQL_USER") ;;
    *) echo "AUTH must be windows or sql." >&2; exit 1 ;;
esac

if ! command -v sqlcmd >/dev/null 2>&1; then
    echo "sqlcmd was not found on PATH." >&2
    exit 1
fi

cd "$(dirname "$0")"
export LC_ALL=C
shopt -s nullglob
# Sample and bulk data are opt-in through load_data.cmd or an explicit SQL session.
files=(0[0-5]_*.sql)

if [ ${#files[@]} -eq 0 ]; then
    echo "No numbered scripts found in db/." >&2
    exit 1
fi

# -I turns QUOTED_IDENTIFIER ON like SSMS. -C trusts the local self signed certificate. -f 65001 reads files as UTF-8.
for f in "${files[@]}"; do
    echo "Running $f"
    inputs="$f"
    if [[ "$f" == 01_security_setup.sql ]] && ! sqlcmd -S "$SERVER" "${auth_args[@]}" \
       -b -C -d ScmsDB -Q "IF NOT EXISTS (SELECT 1 FROM sys.symmetric_keys WHERE name='##MS_DatabaseMasterKey##') THROW 50001, 'Initialize the development key password on this connection.', 1;" >/dev/null 2>&1; then
        if [[ ! -f security.local.sql ]]; then
            echo "Provision db/security.local.sql first. See docs/database_setup.md." >&2
            exit 1
        fi
        inputs="security.local.sql,$f"
    fi
    if ! sqlcmd -S "$SERVER" "${auth_args[@]}" -d master -b -I -C -f 65001 -i "$inputs"; then
        echo "FAILED: $f" >&2
        exit 1
    fi
done

echo
echo "Done. ${#files[@]} script(s) ran without errors."
