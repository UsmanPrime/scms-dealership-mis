from pathlib import Path
import re


root = Path(__file__).resolve().parents[2]
sources = [root / "db/21_triggers.sql", root / "db/20_procedures.sql"]
output = root / "06_Triggers/triggers.sql"

# A separately compiled batch lets the outer CATCH roll back DDL compile errors in SSMS.
lines = [
    "USE ScmsDB;",
    "GO",
    "-- Built by tools/database/build_trigger_bundle.py. Edit the numbered sources.",
    "IF DB_NAME() <> N'ScmsDB' THROW 50025,'The trigger and procedure bundle must deploy in ScmsDB.',1;",
    "IF @@TRANCOUNT <> 0 THROW 50025,'Use a clean connection to deploy the trigger and procedure bundle.',1;",
    "SET IMPLICIT_TRANSACTIONS OFF;",
    "SET XACT_ABORT ON;",
    "SET ANSI_NULLS ON;",
    "SET QUOTED_IDENTIFIER ON;",
    "SET ANSI_PADDING ON;",
    "SET ANSI_WARNINGS ON;",
    "SET CONCAT_NULL_YIELDS_NULL ON;",
    "SET ARITHABORT ON;",
    "SET NUMERIC_ROUNDABORT OFF;",
    "BEGIN TRY",
    "    BEGIN TRAN;",
]
for source in sources:
    text = source.read_text(encoding="utf-8")
    text = re.sub(r"\AUSE ScmsDB;\s*\nGO\s*\n", "", text)
    for batch in re.split(r"^GO[ \t]*$", text, flags=re.MULTILINE):
        if batch.strip():
            lines.append("    EXEC sys.sp_executesql N'" + batch.strip().replace("'", "''") + "';")
lines.extend([
    "    COMMIT;",
    "END TRY",
    "BEGIN CATCH",
    "    IF XACT_STATE() <> 0 ROLLBACK;",
    "    THROW;",
    "END CATCH;",
    "GO",
])
output.write_text("\n".join(lines) + "\n", encoding="utf-8")
