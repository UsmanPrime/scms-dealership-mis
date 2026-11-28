# SSMS evidence

We captured the following images from the installed SSMS 22 Query Editor connected to ScmsDB.

- [T1_T2_T3.png](T1_T2_T3.png) shows the booking before and after commit, the rejected duplicate, assignment and savepoint results, the PartPaid invoice and the failed payment rollback. The last Paid row shows the first invoice after the remaining balance was paid.
- [T5_fifty_clients.png](T5_fifty_clients.png) shows the TransactionLog counts for the two benchmark vehicle IDs. Both rows show 50 attempts, one commit and 49 rejections with 50010.

The isolation and blocking tests ran on independent SQL Server connections. Their values, waits and lock modes are in [session_output.txt](../sessions/session_output.txt). To show them live in two query editors:

| Demonstration | Query results to show |
|---|---|
| Isolation levels | The reader and writer SPIDs and the before/after values in the T4 Window A and B scripts. Use the serializable pair to show RangeS-S locks or the snapshot pair to show 3960. |
| Blocking wait | The `T5_Safe_A.sql` DMV output showing `LCK_M_U`, the granted Vehicle KEY X lock and the waiting KEY U request. Capture B's 50010 alongside it. |
| One booking survives | The final Reserved result with one active booking. Run `T5_Index.sql` before cleanup to capture 2601 from the filtered index. |

Follow [the session guide](../sessions/README.md) for timing, setup and cleanup. The two-query-editor replay is separate from the 50-client Node benchmark.

The transaction report cites the original data integrity output under its historical filename. The saved transcript is now [Data_Integrity_Regression_Evidence.txt](../Data_Integrity_Regression_Evidence.txt).
