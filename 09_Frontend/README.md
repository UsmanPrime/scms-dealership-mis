# SCMS dealership console

We serve the browser and JSON API from the Windows issuer process. A separate Windows runner calls SQL Server. Both programs use `localhost\SCMS2022 / ScmsDB_WebVerify` and check their own Windows login and SQL user.

## Clone verification order

1. Review and approve the source and candidate inventory. Prepare the [protected runtime](PROTECTED-RUNTIME.md) and check effective file access using both real Windows accounts. Use the existing accounts and clone.
2. Run the [SQL identity checks](SECURITY-VERIFY.md#verify-the-real-identities-before-installing-the-corrected-bridge) from both account sessions. Confirm the server and clone identity and the absence of elevated or live database access before continuing.
3. With SQL administrator approval, run the following from the reviewed maintenance copy. The bridge sends one guarded batch on a connection pinned to `ScmsDB_WebVerify`. If SSMS is used, select `ScmsDB_WebVerify` and execute the whole `db/24_web.sql` file in one request. The batch checks the selected database before any persistent statement and rolls back on deployment errors. Any live release needs a separate reviewed migration and approval. The existing clone already has the Phase 6 to 9 objects.

```powershell
powershell -NoProfile -File .\tools\sql\Sync-WebVerify.ps1 -Bridge
```

4. From the real runner session, use the approved SQLCMD path and reviewed `verify-runner.sql`. Then run `verify-cancellation.js` with the protected Node command. Check the expected SQL denials and restricted reconnections after cancellation and timeout.

```powershell
& $sqlcmd -S 'lpc:localhost\SCMS2022' -d ScmsDB_WebVerify -E -C -I -b -i $reviewedRunnerSql
if ($LASTEXITCODE -ne 0) { throw 'Runner SQL verification failed.' }
& $node --no-global-search-paths .\09_Frontend\verify-cancellation.js
if ($LASTEXITCODE -ne 0) { throw 'Cancellation verification failed.' }
```

5. Start the protected runner. Use the real issuer identity in a separate protected shell to run `verify-bridge.js` with Node and the same shared key. It checks actual capability issuance and rejection, including unauthorized Admin and Finance entry, expiry, payload substitution, forgery, replay, concurrent redemption, a business failure after consumption and workshop branch scope. The bridge probe writes capability rows on the clone. Start the issuer after this check succeeds.
6. Open `http://127.0.0.1:3080`. From the reviewed maintenance copy as the clone maintenance user, run `verify.ps1` with `SCMS_BROWSER_TEST=0`. It tests all nine demo accounts, role restrictions, the financed purchase and service workflow, transfer and approval flows, and stock and ledger consistency. It writes tagged fixtures. Its short-lived `verify.*` application logins are separate from the nine `demo.*` logins. The verifier disables them after use and keeps the rows for audit references. Review active `verify.*` logins before resuming an interrupted run.
7. For approved browser evidence, run the browser portion with the existing Playwright and Edge tools from the reviewed maintenance location. Use `SCMS_BROWSER_TEST=1` and a screenshot output directory under `D:\SCMS_Local` when running the combined regression. It performs additional clone writes. Check the output against SQL afterwards.

Use Node x64, ODBC Driver 18 and the locked benchmark dependencies. Perl uses the reviewed sibling `perl\usr\bin` copy. The two application ports default to `3080` and `3082` and bind only to `127.0.0.1`. Verification uses those defaults. Both processes use the same fresh `SCMS_WORKER_KEY`, provisioned as described in the protected runtime guide.

The issuer verifies bcrypt passwords and checks the active account and credential version on protected requests. SQL issues a 30-second capability bound to that actor, role, credential version and exact operation payload. The runner redeems it through a fixed role module. The module commits single-use consumption before invoking the business procedure and clears actor context on normal exit and caught errors. The adapter closes the operation pool after each request. A disconnect can occur after the business transaction commits. The local issuer and runner authenticate their channel with a shared TLS key. This boundary depends on the integrity of both Windows process environments and the issuer-only authority.

## Demo accounts and workflows

Use the nine classroom accounts from the separately supplied private credentials sheet.

- Administrator. `demo.admin`
- Sales. `demo.sales`, `demo.sales.training`, `demo.sales.lahore`, `demo.sales.rawalpindi`
- Inventory. `demo.inventory`
- Workshop. `demo.workshop`, `demo.workshop.peshawar`
- Finance. `demo.finance`

| Role | Main screens and operations |
| --- | --- |
| Administrator | Sales summary, branch and employee registers, staff account status, audit history, inquiry assignment and approval decisions. |
| Sales Consultant | Available vehicles, scoped lead and booking lists, own sales, test drives, booking, and transfer and discount requests. |
| Inventory Manager | Vehicle and part stock, movement history, reorder alerts, vehicle transfers, paired parts transfers and parts orders. |
| Workshop Manager | Branch-scoped jobs and bays, warranty expiry, job opening, part issues and overdue escalation. Use `demo.workshop.peshawar` for the seeded board. The other workshop account belongs to a branch with an empty job board. |
| Finance Officer | Monthly ledger, sales summary, invoice lines, advance and lease payments, expenses, refund requests and financial approvals. |

For a lifecycle demonstration, create an inquiry for a demo customer with an existing verified identity. Assign a consultant from the Administrator console and mark the inquiry contacted. Schedule, start and complete a test drive with a matching vehicle. Book it at the displayed offer price. The assigned consultant can request an above-limit discount for Administrator review. Finance records the advance, checks the part-paid invoice, then records the exact outstanding settlement. Open the invoice to see its line amounts. Deliver the vehicle after settlement and use the returned customer vehicle ID to open a service job and issue a part.

To demonstrate a vehicle transfer, let Inventory request it and let Administrator approve it. Dispatch and receive it with the correct branch roles or with Administrator. Parts transfers post a paired movement through the stock trigger. Inventory drafts a one-line parts order and submits the request. Finance can then approve it. Parts issued to an active job go through the existing issue procedure. The parts, vehicle and workshop tables refresh about every eight seconds while visible. Sales, ledger, stock and status charts filter the current data when a bar is selected.

## Receive procurement stock

In **Inventory**, open **Procurement orders** and filter by the branch or the Ordered status. Each line shows the ordered, received and outstanding quantities. Administrator and the receiving branch's Inventory Manager can open the receipt action on an eligible line. Finance can inspect orders and make approval decisions. Approving a procurement request executes it and moves the order to Ordered.

- For parts or accessories, select **Receive stock** and enter the quantity delivered for that line. Use a fresh line view after every receipt.
- For an existing vehicle order, select **Receive vehicle** and enter the chassis or VIN, engine number, colour and model year for one unit. The variant and cost come from the order line. The vehicle appears in branch vehicle stock after receipt.
- Partial receipts leave the order Ordered. After the last outstanding line is filled, the order is Received and its receipt actions disappear. Inspect purchases in **Stock movements** and the completed posting in the Finance ledger. If a quantity changed while the drawer was open, close it and refresh before recording a new delivery.

Deploy the numbered core procedures with the reviewed trigger bundle before deploying the web bridge in an approved environment. The bridge uses its existing restricted entry points. See the [procurement walkthrough](../12_Demo/Procurement_Receiving.md) and [transaction notes](../05_Transactions/Procurement_Receiving.md). We validated receipt behavior with the separate restricted issuer and runner on a disposable SQL Server 2022 database. See the [receipt evidence](../05_Transactions/Procurement_Receiving_Evidence.md).

## Report deployment and verification

The [MIS reports](../11_MIS_Reports/README.md) use the existing read capability for five new report areas. Apply the two approved SQL definitions to the verification clone with `tools/sql/Deploy-Mis.ps1`. A fresh bridge installation runs the web bridge deployment step first, followed by this MIS update. Include `mis.js` in the protected publication review. No new SQL grants are needed. The [final verification record](../12_Demo/Acceptance_Record.md) separates clone SQL, Edge export preview and protected workflow results.

The [verification evidence](VERIFICATION-EVIDENCE.md) records the current bridge's protected-runtime, SQL, HTTP and Edge checks. It links the six captures from the approved clone run.

To edit a branch display name or an employee's first and last names, select the row in the appropriate register. Choose the matching edit in **New operation**, confirm the record ID, and save. The register reloads the saved name. **Audit history** records the changed record ID and signed-in Administrator. Staff accounts remain an inspection screen. Account credentials, roles, employee assignments, branch identifiers and historical relationships remain protected.

The demo starts with the [protected launch procedure](PROTECTED-RUNTIME.md#3-start-after-access-review). The separate expiry verification listener uses port 3081 for a short session test. The normal console uses the two-hour session configuration on port 3080.

## Final report and decision support paths

The five MIS reports use the existing report deployment. The two read-only DSS procedures compile in the guarded bridge in db/24_web.sql. The final browser evidence uses the separate receipt-test environment. The optional browser verifier uses an installed Playwright Core module, which can be selected through SCMS_PLAYWRIGHT. [Classroom setup](Classroom_Launch.md) · [Architecture](../docs/Architecture_and_Workflows.md) · [DSS report](../11_MIS_Reports/Decision_Support.md)
