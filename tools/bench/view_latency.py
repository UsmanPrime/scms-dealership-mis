"""Measure Phase 8 view and base-query pairs with the installed SQL Server sqlcmd."""

import json
import re
import statistics
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SERVER = r"localhost\SCMS2022"
REPEATS = 11
PLAN_NS = {"p": "http://schemas.microsoft.com/sqlserver/2004/07/showplan"}


def sql(query):
    process = subprocess.run(
        ["sqlcmd", "-S", SERVER, "-E", "-C", "-I", "-b", "-r", "1", "-d", "ScmsDB",
         "-y", "0", "-w", "65535", "-f", "65001", "-Q", "SET NOCOUNT ON;\n" + query],
        capture_output=True, encoding="utf-8", timeout=120,
    )
    if process.returncode:
        raise RuntimeError(process.stderr + process.stdout[-4000:])
    return process.stdout


def plan_summary(xml):
    root = ET.fromstring(xml)
    statement = root.find(".//p:StmtSimple", PLAN_NS)
    operators = [node.attrib["PhysicalOp"] for node in statement.findall(".//p:RelOp", PLAN_NS)]
    runtime = statement.find(".//p:QueryTimeStats", PLAN_NS)
    return {
        "hash": statement.attrib.get("QueryPlanHash"),
        "operators": operators,
        "runtime_ms": runtime.attrib if runtime is not None else {},
    }


def measure(name, definition, branch, key):
    view_source = f"dbo.{name}"
    base_source = f"({definition}) AS base_query"
    predicate = f" WHERE branch_code = '{branch}'" if branch else ""
    view_query = f"SELECT * FROM {view_source}{predicate}"
    base_query = f"SELECT * FROM {base_source}{predicate}"
    context = """
        DECLARE @workshop_user int;
        SELECT TOP (1) @workshop_user = u.app_user_id
        FROM dbo.AppUser AS u
        JOIN dbo.Employee AS e ON e.employee_id = u.employee_id
        JOIN dbo.Role AS r ON r.role_id = u.role_id
        JOIN dbo.Workshop AS w ON w.branch_id = e.branch_id
        JOIN dbo.ServiceJob AS j ON j.workshop_id = w.workshop_id
        WHERE r.role_name = 'WorkshopManager' AND u.is_active = 1 AND e.is_active = 1
          AND (u.locked_until IS NULL OR u.locked_until <= SYSUTCDATETIME())
          AND j.status IN ('Queued', 'InProgress', 'WaitingParts')
        ORDER BY u.app_user_id;
        EXEC sys.sp_set_session_context N'app_user_id', @workshop_user;
    """ if not branch else ""

    def timed(query, label):
        return f"""
            SET @started = SYSUTCDATETIME();
            {query};
            SELECT CONCAT('P8_{label}=', DATEDIFF_BIG(microsecond, @started, SYSUTCDATETIME()));
        """

    view_timed = timed(view_query, "VIEW")
    base_timed = timed(base_query, "BASE")
    output = sql(f"""
        {context}
        IF EXISTS ({view_query} EXCEPT {base_query})
           OR EXISTS ({base_query} EXCEPT {view_query})
           OR (SELECT COUNT(*) FROM ({view_query}) AS v) <>
              (SELECT COUNT(*) FROM ({base_query}) AS b)
            THROW 50036, 'Phase 8 result mismatch.', 1;
        SELECT CONCAT('P8_ROWS=', COUNT(*)) FROM ({view_query}) AS result;
        SELECT CONCAT('P8_EXAMPLE=', (
            SELECT TOP (1) * FROM ({view_query}) AS result ORDER BY {key} FOR JSON PATH
        ));
        {view_query};
        {base_query};
        DECLARE @run int = 1, @started datetime2(7);
        WHILE @run <= {REPEATS}
        BEGIN
            IF @run % 2 = 1
            BEGIN
                {view_timed}
                {base_timed}
            END
            ELSE
            BEGIN
                {base_timed}
                {view_timed}
            END;
            SET @run += 1;
        END;
        SET STATISTICS XML ON;
        {view_query};
        {base_query};
        SET STATISTICS XML OFF;
    """)
    timings = [list(map(int, re.findall(fr"^P8_{label}=(\d+)", output, re.M)))
               for label in ("VIEW", "BASE")]
    plans = re.findall(r"<ShowPlanXML\b.*?</ShowPlanXML>", output, re.S)
    row_count = int(re.search(r"^P8_ROWS=(\d+)", output, re.M)[1])
    if any(len(samples) != REPEATS for samples in timings) or len(plans) != 2 or not row_count:
        raise RuntimeError(
            f"Incomplete benchmark evidence for {name}: {row_count} rows, "
            f"{list(map(len, timings))} timings, {len(plans)} plans"
        )
    return {
        "view": name,
        "branch_filter": branch,
        "rows_per_query": row_count,
        "example": json.loads(re.search(r"^P8_EXAMPLE=(\[.*\])", output, re.M)[1])[0],
        "view_us": timings[0],
        "base_us": timings[1],
        "view_median_us": statistics.median(timings[0]),
        "base_median_us": statistics.median(timings[1]),
        "view_plan": plan_summary(plans[0]),
        "base_plan": plan_summary(plans[1]),
    }


def main():
    source = (ROOT / "db/22_views.sql").read_text(encoding="utf-8")
    definitions = dict(re.findall(
        r"CREATE OR ALTER VIEW dbo\.(\w+)\nAS\n(.*?);\nGO", source, re.S
    ))
    cases = [
        ("vw_Consultant_VehicleStock", "KHI-02", "vehicle_id"),
        ("vw_Finance_LedgerSummary", "KHI-02", "month_start, category"),
        ("vw_Report_SalesByBranchModel", "KHI-02", "model_id"),
        ("vw_Inventory_BranchStock", "KHI-02", "item_id"),
        ("vw_Workshop_JobBoard", None, "service_job_id"),
    ]
    # Use the view body inline so its projection, predicates and grouping match exactly.
    results = [measure(name, definitions[name], branch, key) for name, branch, key in cases]
    print(json.dumps(results, indent=2))


if __name__ == "__main__":
    main()
