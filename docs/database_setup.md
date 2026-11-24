# Database setup

We use SSMS 22 as the query editor and SQL Server 2022 Developer as the engine. These have separate version numbers. The intended instance is `localhost\SCMS2022`. We preserve the existing `Usman-Pc\SQLEXPRESS` lab instance, which runs SQL Server 2025 Express.

We keep installation media, engine files and data under `D:\tools`. SQL Server shared components and installer logs also use Microsoft's system locations. We do not reinstall SSMS.

## Run the scripts

We use Windows authentication. `db\run_all.cmd` uses `SQL_SERVER` when provided and otherwise connects to `localhost\SCMS2022`. It runs schema scripts 00 to 05 with `sqlcmd -E -b -I -C -f 65001`. `-C` trusts the local development certificate. No SQL login password is stored in the runner. SQL authentication is optional through `AUTH=sql`, `SQL_USER` and the process environment variable `SQLCMDPASSWORD`.

Before the first deployment, we provision `db/security.local.sql`. The generator creates a random development master-key password there only when the file is absent. The file is ignored by `.gitignore`. We keep it local, restrict its file access to our Windows account, and never copy it into reports or the submission. It contains an `sp_set_session_context` call for `scms_dev_key_password`. This is a deployment secret, separate from the application's `app_user_id` context.

In ordinary SSMS Query Editor, we connect with Windows authentication and open the local `security.local.sql`. We execute it on the same connection before `01_security_setup.sql`, or before the combined `04_SQL/ddl.sql`. We then execute scripts 00 to 05 in order. SQLCMD mode is not needed. Each new Query Editor window has a separate connection and context. On reruns, an existing master key needs no password provisioning. We never replace an existing master key or certificate.

The combined `04_SQL/ddl.sql` is built from `db/` by `python tools/database/build_phase3.py`. Python is used to build sources, not to execute submitted SQL. `python tools/database/build_verification.py` builds the SSMS verification script. Neither command needs third party packages. We regenerate only after editing the generator or numbered sources as appropriate.

## Encryption and lookup hashes

On the connection performing encryption we execute:

```sql
USE ScmsDB;
GO
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
SELECT dbo.fn_EncryptText(N'12345-1234567-1');
CLOSE SYMMETRIC KEY SymKeyScms;
```

Both encryption and decryption UDFs compile on the tested engine. They do not open keys. SQL Server does not permit session changes such as OPEN/CLOSE SYMMETRIC KEY inside a scalar UDF. A closed key causes these helpers to return NULL. The trusted future procedure must check key state and NULL results before storing ciphertext. We close keys before impersonation or returning pooled connections. Open keys are session state and must not be treated as authorization checks.

`fn_HashText` trims, removes spaces and hyphens, and uppercases before SHA2_256. The trusted writer validates a CNIC, phone or lease-reference domain before canonicalization. This is an equality lookup hash, not a password hash. The later backend retains bcrypt for AppUser passwords. We normalize every writer and search input consistently. Existing populated databases need a deliberate rehash migration before changing normalization.

The masking helpers reveal only the last CNIC digit or the last four digits of an accepted mobile format. Unexpected formats return `[masked]`. Decryption and encryption functions have no application-role EXECUTE grants. Future scoped, audited procedures and views will control their use.

`fn_LeadScore` takes the variant price and an explicit UTC evaluation time. We test exact 24-hour, 72-hour and seven-day boundaries. Invalid arguments return NULL. It does not update Inquiry.lead_score or priority. Phase 6 procedures and the BR17 scheduled refresh will do that work.

## Security and deferred enforcement

The five SQL database roles are separate from the five rows in Role. All five have catalogue reads and harmless masking/hash/scoring helper execution. All five deny direct business-table writes and reads, with catalogue read exceptions. This includes the application Administrator. No test user has a login or db_owner membership. A consultant also has an explicit column DENY on Vehicle.purchase_cost. Future approved views and procedures receive individual grants when they exist. We do not grant blanket table access to stand in for those objects.

`docs/design/phase3_enforcement.json` maps all 224 audited dictionary conditions to concrete CHECK names and records mixed-layer work. `constraint_audit.md` remains the approved interpretation. Phases 6 and 7 must enforce status transitions, cross-row totals, actor provenance, approval authority and target meaning, invoice totals, specialization membership, required child counts, stock propagation, payment/refund limits, budgets, delivery readiness, audit logging and outbox propagation. BR12 currently compares accounts. Different accounts for one employee can bypass a naive account-only self-approval guard. We record that issue for review in Phase 6/7 without changing the approved policy.

The backend must authenticate the caller, set SESSION_CONTEXT('app_user_id') on the same connection, and apply the exact manifest scope predicates. Own, branch, masked and phone-only scopes are not yet implemented. StatusTransition seeds describe allowed moves but do not enforce them until guard triggers exist.

## Recovery and evidence

We do not drop ScmsDB on deployment. Tables, constraints, keys and lookup records are added only if absent. Existing incompatible definitions must be diagnosed rather than silently replaced. Before any future destructive migration, we take a SQL Server full database backup with CHECKSUM, run RESTORE VERIFYONLY, and test a restore under a separate database name. We also back up the certificate with its private key and the database master key, with separate passwords kept outside tracked source. A database backup alone does not replace secure custody of key backups. This phase does not perform destructive migrations.

We run `db/tests/01_constraints_test.sql`, `02_catalog_security_test.sql`, `03_helpers_test.sql` and `04_roles_test.sql` with sqlcmd. Constraint fixtures are rolled back and are not Phase 4 data. `tools/database/validate_phase3.py` compares actual column types, lengths, precision, scale, identities, nullability, ordered primary keys, all FK pairs and all permission definitions/grants to the approved sources.

For the lab demonstration we execute `04_SQL/SSMS_Verification.sql` in an ordinary SSMS window as the deployment owner. We capture genuine SSMS screenshots using the labels in the execution report. Command-line outputs are execution evidence, not screenshots.

## Phase 4 data load

From PowerShell in the repository root, deploy the schema if needed and then choose a data mode. The validation that follows a bulk mode expects the scale selected for that run. Use full after a rehearsal. Use full or standalone validation for a database that already contains the full dataset.

```powershell
.\db\run_all.cmd
.\db\load_data.cmd sample
.\db\load_data.cmd small
.\db\load_data.cmd full
sqlcmd -S 'localhost\SCMS2022' -E -C -I -b -d ScmsDB -i db/tests/02_data_validation.sql
```

In SSMS 22, run `db/10_sample_data.sql` for the demo only. For the 1 percent rehearsal, run `db/tests/phase4_small.sql`, then `db/11_bulk_data.sql`, then `db/tests/02_data_validation.sql` on the same connection. In a new connection, run `04_SQL/dml.sql` for the sample and full load. Use an ordinary Query Editor window with SQLCMD mode off. To reuse the rehearsal connection for a full load, first execute `EXEC sys.sp_set_session_context @key=N'scms_bulk_percent', @value=NULL;`.

We rebuild the submission DML by concatenating the two numbered data scripts in order with their section comments. See the [generation report](../04_SQL/Data_Generation_Report.md) for the screenshot checklist and the [demo login list](credentials.md) for application credentials.

## Phase 5 reports

We run the query script separately from schema deployment and the data load. We use the Windows account that deployed the database so the session can read the report tables and request execution plans. Connect to `ScmsDB` in SSMS and open [queries.sql](../04_SQL/queries.sql). The [query catalog](../04_SQL/Query_Catalog.md) gives the viva selections and links to the SSMS results.

From PowerShell at the repository root, we rebuild the submission copy from the numbered source and regenerate the evidence with the installed Windows PowerShell and SQL Server client provider.

```powershell
Copy-Item -LiteralPath db/12_queries.sql -Destination 04_SQL/queries.sql
powershell -NoProfile -ExecutionPolicy Bypass -File tools/sql/Run-Phase5.ps1
```

To run the submission as one script from the command line, use the installed sqlcmd.

```powershell
sqlcmd -S 'localhost\SCMS2022' -E -C -b -I -d master -i 04_SQL/queries.sql
```

## Phase 7 trigger and procedure deployment

We install the Phase 3 schema and permission seed and load any Phase 4 data before deploying Phase 7. We run `db\deploy_procedures.cmd` or open `06_Triggers/triggers.sql` in a fresh SSMS Query Editor connection. Both run one deployment transaction for the triggers and procedures and preserve the invoice sequence. We regenerate the bundle with `python -B tools/database/build_phase7.py` after changes to the numbered SQL sources.

The Phase 4 seed scripts load historical statuses and already include their ledger, movements and history. The loader command checks for Phase 7 before starting. In SSMS, run historical scripts such as `04_SQL/dml.sql` and `05_Transactions/transactions.sql` only on the earlier schema and procedure baseline. To check data already loaded in ScmsDB, run `db/tests/02_data_validation.sql`.

Run `db/tests/06_triggers_test.sql` and `db/tests/05_procedures_test.sql` for the trigger and procedure fixture suites on the local development database. The [Phase 6 session instructions](../05_Transactions/sessions/README.md) describe the earlier concurrency demonstrations.

Application accounts are checked in the procedures. The backend must authenticate the user before setting `app_user_id` on the same SQL connection. SQL role membership must match that application role for a regular SQL principal. We reserve role-bearing SQL credentials for the trusted application or scheduler. SQL Server lets a client set its own session context, so an end user who receives those SQL credentials could impersonate another application account of the same SQL role.

## Phase 8 views

We deploy the views after the schema and roles. Run the submission copy in an ordinary SSMS window or use the commands below from the repository root. We use the existing Phase 4 data and Phase 7 triggers and procedures for validation. The workflow check rolls back its rows and can consume identity and invoice sequence values.

```powershell
. .\tools\env\Enter-SCMS.ps1
sqlcmd -S 'localhost\SCMS2022' -E -C -I -b -i 07_Views/views.sql
sqlcmd -S 'localhost\SCMS2022' -E -C -I -b -i db/tests/07_views_test.sql
python tools/bench/view_latency.py
```

We edit `db/22_views.sql` first and copy it to `07_Views/views.sql` after each change. The benchmark uses the existing sqlcmd and Python standard library. Run it through a database operator connection able to read the comparison tables and capture actual plans. The workshop board requires the trusted same-connection app identity above. The [Phase 8 report](../07_Views/View_Latency_Report.pdf) contains the measured results.

## Push 9 web verification

We deploy the web bridge to the existing `ScmsDB_WebVerify` clone after approval. The reviewed runner targets this database explicitly and submits `db/24_web.sql` as one guarded batch. Connect to `localhost\SCMS2022` using Windows authentication. For SSMS, choose `ScmsDB_WebVerify` in the database list and execute the entire file. The first statement raises 50012 if the selected database differs. The live database keeps its earlier objects.

Use the [protected runtime procedure](../09_Frontend/PROTECTED-RUNTIME.md) for the two SQL login identities. Use the [console guide](../09_Frontend/README.md) for the sequence from identity checks through browser verification, and the [recorded evidence](../09_Frontend/PUSH9-EVIDENCE.md) for the results.

For the demonstration, look up the clone booking by its recorded `booking_no`. Join `Invoice` to `Payment` by `invoice_id` and `Payment` to `FinancialTransaction` by `payment_id`. The approval decision is in `ApprovalAction` and `AuditLog`. We inspect `StockMovement` by `transfer_ref`, then check both `BranchStock` balances and related `EventOutbox` events. Use the clone maintenance account for these inspection queries. Show the sanitized fields and amounts.

## SCMS Storage Policy

Run `.\tools\env\Backup-SCMS.ps1` for a verified copy-only backup in `D:\SCMS_Local\sql\backups`. The SQL Server service identity needs Modify access to that folder. Connect to `localhost\SCMS2022` in SSMS 22 before checking file locations. Use the [migration report](SCMS_Storage_Migration_Report.md) for the metadata query and current verification status. See the [storage policy](SCMS_Storage_Policy.md) for process-scoped temporary paths.
