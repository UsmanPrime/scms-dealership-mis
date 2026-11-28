# Acceptance record

We verified the protected console on 24 November 2026. Its browser URL is `http://127.0.0.1:3080/`. Both processes use the signed Node 24.22.3 binary under `D:\SCMS-WebVerifyRuntime\host` and authenticate to `localhost\SCMS2022 / ScmsDB_WebVerify`. The issuer runs as `DEMO-HOST\scms_web_issuer_test`. The runner uses `DEMO-HOST\scms_web_runner_test` and listens on loopback port 3082.

| Area | Acceptance result |
| --- | --- |
| Published files | We matched the previous five frontend assets to the earlier verified build and confirmed the MIS asset was new. An administrator saved the previous bytes in the protected rollback directory and published the six reviewed assets. All six published hashes matched. |
| Runtime access | Both real tokens were denied write opens on the six assets and read access to the live backup. The runner was denied a read of the issuer-only fixture. The protected root, application folder, fixture and drive root ACLs matched the pre-publication descriptors. |
| SQL deployment | Both report definitions already matched the clone. The two-module compile check rolled back. The standalone web and MIS SQL files each rejected a master connection with 50012. |
| Live MIS | All five actual protected responses and browser CSVs matched direct clone SQL. Edge covered branch, 50-row detail pages, sorting, empty date ranges, print, laptop viewport, refresh recovery and logout. All 25 role and report combinations matched the expected access matrix. |
| Role and business smoke | All nine Edge logins and all five role homes passed. The existing HTTP and browser verifier covered inquiry, assignment, test drive, booking, duplicate rejection, advance and lease settlement, delivery, workshop job, part issue, stock refresh, transfers, approvals, Admin profile edits and logout. |
| Role denials | The scoped consultant received SQL 50012 for company sales. HTTP checks denied unauthorized Admin and Finance operations and cross-branch workshop writes. Same-account and same-employee approval attempts were denied. |
| Restricted SQL | The real runner finished 23 checks with zero failures. Direct issuance and sensitive reads returned 229, role impersonation returned 15517, and missing capabilities and a client-supplied session actor returned 50012. Bounded cancellation and timeout both recovered under the same restricted identity. |
| Capability boundary | The installed issuer, consumption, dispatch and five fixed role modules match the reviewed source. The valid, forged, replayed, mismatched-role and changed-payload capability cases are documented in the earlier verification run. This acceptance repeated the direct runner and application denials and exercised the same guarded bridge with live requests. |
| Catalog | Both databases stayed ONLINE. The clone retained nine active demo users, zero active test accounts, 19 enabled triggers, five reporting views, both performance indexes and the original seven public web EXECUTE grants. |
| Reconciliation | The tagged booking `BK-2026-b89fbb90` has a paid invoice for PKR 4,872,000. Two payments and two ledger postings sum to that amount. The part issue retry produced one movement and the transfer retry produced two opposing movements. We found zero duplicate payment-to-ledger links and zero unmatched paired parts transfers. |
| Live database | Live `ScmsDB` reported 39,000 deliveries and zero web procedures before and after acceptance. Its connections were read-only for those two baseline checks. |
| Documents | We rendered all 14 packaged PDFs, including the 12-page rationale and five two-page reports. The MIS PDFs and CSVs retain the verified classroom snapshot taken before the workflow smoke. The MIS guide records the changed totals afterward. |

Use the [protected launch instructions](../09_Frontend/PROTECTED-RUNTIME.md) and the [demo guide](Demo_Script.md). Keep the two approved restricted processes running for the presentation. On a locally approved clone maintenance connection, run [Verify_Clone.sql](../11_MIS_Reports/Verify_Clone.sql) to verify the report and accounting sources. Run the existing `verify.js` with `SCMS_BROWSER_TEST=1` for another complete tagged workflow. From the intended restricted runner session, run `verify-runner.sql` and the protected `verify-cancellation.js`.

The [MIS guide](../11_MIS_Reports/README.md#live-acceptance) links five live Edge screenshots. The documented post-consumption and pre-dispatch disconnect interval remains unmeasured. A clean-room protected install remains unverified. We retain a live walkthrough and screenshots for the presentation.

## Later disposable acceptance

The protected clone record above is historical. The final disposable build passed the glass interface, trade-in, Negotiation and Lost, workshop routing and parts reconciliation, and procurement receiving. The separate DSS run passed with six shortages, 38 reconciled checks and zero settled exceptions. The isolated rollback fixture detected missing, duplicate and incorrect postings. [Latest browser acceptance](../10_Design_Rationale/Browser_Acceptance.md) · [DSS evidence](../11_MIS_Reports/Decision_Support.md)
