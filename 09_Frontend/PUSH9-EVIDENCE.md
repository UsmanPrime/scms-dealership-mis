# Push 9 verification evidence

We verified the protected console on USMAN-PC against `localhost\SCMS2022 / ScmsDB_WebVerify`. We kept the live database and the shared drive ACLs unchanged. These results apply to the reviewed clone deployment.

## Finalization evidence

We targeted the changed application and verification files in `D:\SCMS-WebVerifyRuntime`. We verified the standalone Node 24.22.3 binary against the published SHA-256 and the valid OpenJS Foundation Authenticode signature. The existing Node installation and dependency tree stayed in place. We kept the rollback copies, saved descriptors, previous clone module definitions and deployed hashes under the administrator-only `SCMS-Push9-AclBackup\final-r3` folder. [Node.js 24.22.3 release](https://nodejs.org/en/blog/release/v24.22.3)

We backed up the DACL of `D:\SCMS-Push9AclTrial-v2` before changing its runner read access, then restored its original permissions. Both actual restricted tokens checked the restored disposable fixture and the eight changed files in the working tree. The runner could read the dummy shared file and could not read the issuer-only dummy file. Neither token could modify or replace the tested runtime files or read the protected SQL backup. We compared the working runtime and drive-root descriptors with their saved baselines.

The real runner passed 23 checks and failed zero. We retained each expected and actual SQL code, the five grants and both real connection identities. Both SQL identities saw zero effective access to live `ScmsDB`. [Final restricted SQL transcript](PUSH9-RUNNER-EVIDENCE.txt)

Windows reported both protected process owners and the executable path `D:\SCMS-WebVerifyRuntime\host\node.exe`. The patched runner and issuer repeated the capability suite, including the one accepted and one rejected concurrent redemption. A controlled client disconnect canceled a blocked runner request during business SQL and posted zero stock movements. A protected stock read succeeded immediately afterward.

The ten-second expiry issuer on port 3081 returned HTTP 401 for the original cookie after it expired naturally. Edge returned to sign-in and a fresh login worked. We shut down port 3081 and checked that the normal issuer on port 3080 emitted a 7,200-second session cookie.

The consolidated final smoke returned exit code 0 and 11 passing groups. The browser went from records 1 to 50 to records 51 to 100 with no repeated vehicle ID, sorted the second page numerically and found one vehicle by exact ID. An Administrator saved a branch display name and an employee first name. SQL confirmed both values and both actor-attributed audit rows. Sales received 403 for either edit, and the Administrator received 422 for an invalid branch name. We restored the fixture values through the same bridge and confirmed zero temporary profile names remained. A separate Administrator approved the pending transfer in Edge. The browser displayed confirmation and the approved history row. The transfer later reached Received and the approval history showed Executed. An unauthorized Sales decision was denied. Two accounts for the requesting employee both received 50019.

The final run signed in all nine demo users through HTTP and Edge and loaded all five role home screens. Final sale `BK-2026-171d269e` reached Delivered, and invoice `INV-ISB-01-2026-000019` reached Paid. The two payment rows and two ledger postings each reconciled to the invoice total. Stock refreshed automatically in Edge. The workshop had all bays occupied during the first smoke. We corrected the fixture check to retain the new queued service job and test part issuance on a separate active tagged job with an unused part. The final run verified the cross-branch denial and counted one issue movement on retry.

| Database | State | Active demo accounts | Deliveries | Enabled triggers | Views | Phase 9 indexes | Public web interfaces |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `ScmsDB` | Online | 9 | 39,000 | 19 | 5 | 2 | 0 |
| `ScmsDB_WebVerify` | Online | 9 | 39,003 | 19 | 5 | 2 | 7 |

The clone started final smoke at 39,001 deliveries. The first and final smoke runs each added one tagged delivery. We confirmed zero active verification logins at the end. The public interfaces remain `usp_WebIdentity` and `usp_WebIssueCapability` for the issuer, and `usp_WebRunAdmin`, `usp_WebRunSales`, `usp_WebRunInventory`, `usp_WebRunWorkshop` and `usp_WebRunFinance` for the runner. The clone has 19 web modules including the private edit helper.

### Final Edge captures

- [Branch name saved](screenshots/push9-final-edit-branch.png)
- [Employee name saved](screenshots/push9-final-edit-employee.png)
- [Separate Administrator approval](screenshots/push9-final-approval.png)
- [Vehicle pagination and sort](screenshots/push9-final-pagination.png)

## Runtime and database boundary

| Check | Observed result |
| --- | --- |
| Reviewed copy | We published 8,052 files to `D:\SCMS-WebVerifyRuntime`, then added the protected verification harness. We compared 77 pinned npm archives, 8,033 extracted npm files and five Perl/MSYS2 files with upstream content. The local npm lock metadata also matched. Windows reported valid signatures on Node, SQLCMD and ODBC Driver 18. |
| Effective access | Both restricted Windows tokens were denied modification and replacement rights on the 8,051 shared application-tree files tested and their relevant directories. We checked write, delete, delete-child, DACL and ownership access as applicable. Both were denied access to the live backup file. Only the issuer could read the staged classroom fixture. |
| SQL identities | `USMAN-PC\scms_web_runner_test` and `USMAN-PC\scms_web_issuer_test` authenticated separately to the clone. The restricted identity guard checked elevated roles, CONTROL permissions and access to `ScmsDB`. The runner's direct SQL verifier completed with the restricted identity. The retained transcript has the exit result and omits individual SQLCMD result rows. |
| Deployment | The final clone bridge has 18 web modules and seven public grants. The issuer has identity and issuance. The runner has the five fixed role modules, with the expected database execution users. The standalone target guard rejected `master` with 50012. We submitted only the guard to that database. |
| Catalog | Live and clone each retained 19 enabled triggers, five views, two Phase 9 indexes and nine active demo accounts. Live remained at 39,000 deliveries and zero public web modules. The clone reached 39,001 deliveries and seven public web modules. Both databases were online. |

The first HTTP run exposed a private audit-helper failure under the scoped Admin module. SQL error 515 came from the hidden procedure name. We passed fixed names to a private audit helper and kept all seven grants unchanged. The focused HTTP request returned 200, and the following full regression exited 0.

## Security and interruptions

The real issuer and runner accepted the valid capability. The suite rejected forgery, expiry, changed payload, wrong role, Admin and Finance entry via a Sales capability, replay, and stale credential version. Concurrent redemption returned one success and one rejection. A failed business operation consumed its capability. A disabled test account with otherwise matching credentials returned HTTP 401. The SQL runner checks cover direct issuer access, role impersonation and a client-supplied session actor. Workshop branch isolation passed on sequential requests and a cross-branch part issue returned 50012. A distinct AppUser for the same employee received 50019 when attempting the approval.

| Interruption point | Observed result |
| --- | --- |
| Before a complete HTTP body | The client disconnected with an incomplete transfer request. Zero stock movements posted. |
| After consumption and before dispatch | The code consumes before dispatch. We have a business-failure burn test. We did not independently time a disconnect in this interval. |
| In business SQL | We observed one real runner request waiting on a controlled clone stock lock. The client canceled, the runner cleared the blocked request while the lock remained held, and zero movements posted. The next protected stock read succeeded. |
| After commit | We observed two committed transfer movements before the client closed without reading the reply. Retrying the exact reference left two rows. |
| Driver timeout and reconnect | The restricted runner's direct SQL cancellation and timeout verifier passed. Both reconnects rechecked the runner identity. |

If the result is unclear after disconnect, use the stored receipt, transfer reference or booking status before retrying. Delivery has a status lookup. An already committed transaction remains committed.

## Workflow and browser

The full HTTP verifier reported seven passing groups and exit code 0. It authenticated all nine classroom users. Booking `BK-2026-80efb699` progressed from an inquiry and assignment through first contact, test drive, booking, approved discount, advance, lease settlement, delivery and service job `JC-80efb699`. The duplicate booking and conflicting receipt were rejected. Invoice `INV-ISB-01-2026-000016` was paid. The two payments and two ledger entries matched the invoice total. A part issue posted one movement on retry. The parts transfer reconciled both branches, generated the low-stock alert and posted two offsetting movements. The browser transfer also posted two offsetting movements and had stock outbox events for both branches. The clone retained two disabled `verify.*` fixture accounts and zero active fixture accounts.

We ran three additional protected HTTP checks on separate fixtures. A finance expense produced one outflow posting. A refund cleared the paid balance, voided the invoice, canceled the booking, released the vehicle and produced one refund posting. A new workshop job escalated to level 1 after its promised time and produced one open overdue alert.

Edge passed nine logins, five role home screens, the inquiry form, sales filtering, automatic stock refresh, refresh error recovery and 1440 × 960 and 1280 × 720 viewports. These are the approved run's captures.

- [Sign in](screenshots/push9-login.png) and [Administrator sales](screenshots/push9-sales-dashboard.png)
- [Consultant leads](screenshots/push9-consultant-leads.png) and [Inventory stock](screenshots/push9-inventory-stock.png)
- [Workshop](screenshots/push9-workshop.png) and [Finance ledger](screenshots/push9-finance-ledger.png)

## Remaining acceptance checks

The precise post-consumption and pre-dispatch disconnect window remains unmeasured. The SQL module commits consumption before dispatch and exposes no synchronization point between them. We kept the deployment free of a debug gate. We verified one-use consumption, replay rejection after a business failure, rollback during business SQL and idempotent retry after commit.

The console is a loopback classroom deployment tied to the verification clone. Any live release needs separate approval. We performed no Git operations. The baseline remained `47399b91aad996e9fe624d6d74a8abd86b5221c2` and we preserved the separate Phase 6 replay.

## Push 9 review set

- `09_Frontend/app.js`, `catalog.js`, `database.js`, `index.html`, `runner.js`, `server.js`, `styles.css` and `worker-transport.js`.
- `09_Frontend/verify-bridge.js`, `verify-browser.js`, `verify-cancellation.js`, `verify-runner.sql`, `verify.js` and `verify.ps1`.
- `09_Frontend/README.md`, `PROTECTED-RUNTIME.md`, `SECURITY-VERIFY.md`, `PUSH9-EVIDENCE.md` and `PUSH9-RUNNER-EVIDENCE.txt`.
- The ten linked `09_Frontend/screenshots/push9-*.png` captures.
- `db/24_web.sql`, `db/errors.md`, `tools/sql/Sync-WebVerify.ps1`, `README.md`, `docs/HANDOFF.md`, `docs/database_setup.md` and `docs/design/conceptual_model.md`.

Keep `05_Transactions/Phase6_T1_T2_T3.sql`, the runtime, backups, candidate inventories, raw logs, browser profiles, local packages, executable copies and any runtime secrets outside the staging set.
