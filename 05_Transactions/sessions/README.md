# Running the two-window demonstrations

We connect both SSMS Query Editor windows to `localhost\SCMS2022` with Windows authentication. Use the local deployment account for the fixtures and lock DMVs. Open each SQL file in ordinary Query Editor mode. Run setup and cleanup only after any earlier test on the same fixture has finished.

## T4 Isolation levels

1. Run `T4_Setup.sql` once.
2. For each row below, start the matching `_A.sql` file and immediately start the matching `_B.sql` file in the other editor. Wait for both files to finish before moving to the next row.
3. Run `T4_Cleanup.sql`. To repeat a pair, clean up and rerun setup first.

| Script basename | Expected reader results | Expected writer behavior |
|---|---|---|
| T4_ReadUncommitted | 10, 11, 10 | Writes 11, holds it during A's dirty read and rolls back. |
| T4_ReadCommitted | 20, 21, 21 | Commits between A's reads. |
| T4_RepeatableRead | 30, 30, 31 | Waits for A to commit. |
| T4_Serializable | 1, 1, 2 qualifying rows | Waits to insert into the indexed key range. |
| T4_Snapshot | 50, 50, 51 | Commits during A's transaction. A's stale update returns 3960. |

## T5 Concurrent double booking

1. Run `T5_Unsafe_Setup.sql`. Start `T5_Unsafe_A.sql` and then immediately start `T5_Unsafe_B.sql`. Both read 100. B commits 120 and A overwrites it with 110. Run `T5_Unsafe_Cleanup.sql`.
2. Run `T5_Fixture_Setup.sql`. Start `T5_Safe_A.sql` followed immediately by `T5_Safe_B.sql`. A holds the calling transaction open briefly after reserving the car. B attempts the same booking while A holds the vehicle key. A captures the blocking request and the held and waiting locks. B should return 50010 after A commits.
3. Run `T5_Index.sql` before cleanup. SQL Server should report 2601 from `UX_Booking_ActiveVehicle`. The active booking count should stay at one.
4. Run `T5_Fixture_Cleanup.sql`. This removes the marked fixture. Its TransactionLog outcomes remain.

The actual two-connection results are in [session_output.txt](session_output.txt). We use `node tools/bench/run_transaction_sessions.js` for automated replay. Run it without another two-window demonstration using the same scratch tables. The benchmark driver uses Windows integrated authentication over local shared memory.
