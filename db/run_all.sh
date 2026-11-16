#!/usr/bin/env bash
set -euo pipefail

# AUTH is windows (uses -E) or sql (uses SQL_USER).
# For sql, export SQLCMDPASSWORD first; sqlcmd reads it, so the password never sits in this file.
SERVER="localhost"
AUTH="windows"
SQL_USER="scms_dev"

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
files=([0-9][0-9]_*.sql)

if [ ${#files[@]} -eq 0 ]; then
    echo "No numbered scripts found in db/." >&2
    exit 1
fi

# -I turns QUOTED_IDENTIFIER ON like SSMS. -C trusts the local self signed certificate. -f 65001 reads files as UTF-8.
for f in "${files[@]}"; do
    echo "Running $f"
    if ! sqlcmd -S "$SERVER" "${auth_args[@]}" -d master -b -I -C -f 65001 -i "$f"; then
        echo
        echo "FAILED: $f" >&2
        exit 1
    fi
done

echo
echo "Done. ${#files[@]} script(s) ran without errors."
