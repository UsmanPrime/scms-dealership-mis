# Smart Car Showroom Management Information System

Group members:

- Usman Ibrahim, 24i-2038
- Alishba Inam, 24i-2036

See the [database setup](docs/database_setup.md) for the schema, demo data and validation commands.

See the [Phase 5 query catalog](04_SQL/Query_Catalog.md) for the 35 reports and the SSMS viva guide. The [execution results](04_SQL/query_results.txt) show the row counts and up to ten sample rows per report from SQL Server 2022.

The current `db\deploy_procedures.cmd` deploys the Phase 7 triggers and integrated procedures together. We recorded the deployment order, verification and viva examples in the [Phase 7 handoff](06_Triggers/Phase7_Handoff.md). The [transaction report](05_Transactions/Transactions_Report.pdf) and [two-window scripts](05_Transactions/sessions/README.md) record the original Phase 6 concurrency checks.

For local development, load the project-only D: paths with `. .\tools\env\Enter-SCMS.ps1`. [SCMS Storage Policy](docs/SCMS_Storage_Policy.md)
