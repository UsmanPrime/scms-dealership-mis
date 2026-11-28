# Procurement receiving acceptance evidence

We installed the canonical schema and receiving revision on a separate disposable SQL Server 2022 database. The sample contained synthetic data and fresh password hashes. We used separate restricted Windows issuer and runner sessions for browser testing.

| Test | Observed result |
| --- | --- |
| Partial and complete SQL receipt | Order 4 increased stock from 4 to 6 and 9. Movement 7 was for 2 and movement 8 was for 3. Received quantity became 5 with 0 outstanding. There was one PKR 2,500 posting and two receipt audit records. |
| Vehicle | Order 12 created two individual Available vehicles and history rows with one PKR 2,000 manufacturer posting. Duplicate chassis, duplicate engine and blank engine attempts were denied. |
| Rollback | Order 8 hit the missing budget rule and retained prior order, line, stock, audit and ledger state. Order 11 rejected a conflicting prior posting. |
| Concurrent receipt | With five outstanding, two clients each offered four. One committed and the other returned 50037. Branch stock rose from 11 to 15. One movement and zero final postings were recorded. |
| Scoped security | We observed matching capability acceptance, altered payload and wrong role denial, replay denial, context cleanup and the seven restricted SQL grants available during that earlier receiving run. In the console, Finance and cross-branch receipt attempts were denied. |
| Targeted regression | Order draft, approve, execute and reject, paired inventory transfer, workshop issue, finance posting, inventory report and CSV export passed in their recorded test environments. |
| Restricted browser | Order 17 moved stock from 20 to 22 and 25. A stale submit left stock unchanged. The finance report increased by PKR 2,500 and SQL independently matched the order, inventory and finance totals. No unexpected browser error was observed. |

[Ordered desktop](../09_Frontend/screenshots/receipt-ordered-desktop.png) · [Receipt drawer mobile](../09_Frontend/screenshots/final-receipt-mobile.png) · [Completed desktop](../09_Frontend/screenshots/receipt-complete-desktop.png) · [Finance CSV](../11_MIS_Reports/procurement-receipt-finance.csv)

The corrected ERD, normalization and schema remain unchanged. We measured 50 core tables, 472 columns, 117 foreign keys, 19 triggers, five views and 47 procedures, including the bridge and MIS modules. The receiving procedure and web module differ from the baseline. Earlier index and view timings apply to their original workload.
