# Transaction demonstrations

The academic SQL exercises use a disposable `ScmsDB` on an authorized exercise instance. Follow the [database setup guide](../docs/database_setup.md) to install the core schema, seed data and procedure/trigger bundle before opening [transactions.sql](transactions.sql) in a fresh SSMS query window. The web demo uses the separately provisioned `ScmsDB_Classroom`.

| Scenario | What to inspect |
| --- | --- |
| T1 booking and reservation | The successful booking and Reserved vehicle, followed by rejection of a second active booking. |
| T2 consultant assignment | The assigned consultant's availability, the rejected assignment, and the separate savepoint rollback. |
| T3 payment and invoice | Payment and invoice/ledger state after commit, and the durable outcome record after rollback of an invalid payment. |
| T4 isolation and T5 booking race | The [separate two-window session exercises](sessions/README.md). |

[Core_Transaction_Procedures.sql](Core_Transaction_Procedures.sql) contains exact inspection excerpts. Deployment uses the [canonical procedure source](../db/20_procedures.sql), [triggers](../db/21_triggers.sql) and other dependencies installed by the complete bundle. [Transaction report](Transactions_Report.pdf) · [SSMS evidence](SSMS_Evidence/README.md)
