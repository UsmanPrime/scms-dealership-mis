# Phase 3 execution report

We implemented and tested ScmsDB on 17 November 2026. We used the approved Phase 2b model without changing its entities, relationships, physical columns or keys. Phase 4 has not started. Push 4 remains for Alishba after Phase 4 and review.

## Environment we observed

| Item | Actual result |
|---|---|
| SSMS installation | SQL Server Management Studio 22, installed version 22.9.1 |
| SSMS executable version | 22.9.12112.369 |
| SSMS executable | `D:\tools\SQL Server Management Studio\Common7\IDE\SSMS.exe` |
| Original engine | `Usman-Pc\SQLEXPRESS`, Express Edition, 17.0.1000.7, SQL Server 2025 |
| Required engine installed alongside it | `Usman-Pc\SCMS2022`, Developer Edition (64-bit), 16.0.1000.6, SQL Server 2022 |
| Authentication used | Integrated Windows authentication, sqlcmd `-E` |
| sqlcmd executable | `C:\Program Files\Microsoft SQL Server\Client SDK\ODBC\180\Tools\Binn\SQLCMD.EXE` |
| Application database | ScmsDB |
| Collation | SQL_Latin1_General_CP1_CI_AS |
| Snapshot isolation | ON |
| Read committed snapshot | OFF |
| SQL Server Agent | Installed for SCMS2022, stopped. No jobs created in Phase 3. Express Agent is unavailable for jobs. |

The existing Microsoft-signed Developer bootstrapper crashed with exit code -532462766 and a .NET FatalActivityException. We downloaded the Developer ISO directly from Microsoft's distribution host, mounted it and verified the setup executable's Microsoft signature. The separate SCMS2022 installation completed with exit code 0. Its setup summary reports Passed, from 22:33:15 to 22:36:17 local time. Existing SQLEXPRESS and lab databases remain in place. No existing database was dropped or restored.

We followed Microsoft's [command-line installation documentation](https://learn.microsoft.com/en-us/sql/database-engine/install-windows/install-sql-server-from-the-command-prompt?view=sql-server-ver16). Engine and data locations are `D:\tools\SQLServer2022` and `D:\tools\SQLServer2022Data`. Shared setup components use Microsoft's system locations. We did not reinstall SSMS or add third party dependencies.

## Actual catalog and seed results

We created or completed `db/01_security_setup.sql`, `02_tables.sql`, `03_lookup_data.sql`, `04_functions.sql` and `05_db_roles.sql`. We updated `00_create_database.sql`, both automatic runners and `errors.md`. The submission DDL is generated as `04_SQL/ddl.sql`. We added the SSMS verification script, this report, four test scripts and their actual output files, the execution ledger, and the dictionary comparison output. We added or completed the standard-library build, execution and validation tools in `tools/database/`, the 224-condition enforcement map and deferred-condition list in `docs/design/`, and `docs/database_setup.md`. We synchronized the phase markers in AGENTS.md, CLAUDE.md and docs/HANDOFF.md. The existing `.gitignore` already excludes the local bootstrap secret.

| Catalog item | Observed |
|---|---:|
| User tables | 50 |
| Physical columns | 472 |
| Primary keys | 50 |
| Foreign key constraints | 117 |
| CHECK constraints | 202 |
| DEFAULT constraints | 101 |
| Filtered unique indexes | 24 |
| Permission rows | 102 |
| RolePermission rows | 234 |
| Application roles | 5 |
| SQL database roles | 5 |

The dictionary comparison checked every column's type, length, precision, scale, nullability and identity property. It checked all ordered primary keys and all FK column pairs, including the composite ServiceJob to ServiceBay reference. It also compared all 202 trusted CHECK definitions and 101 DEFAULT definitions with generated SQL, accounting for SQL Server's canonical expression formatting. All 117 FKs are enabled and trusted, with explicit NO ACTION for DELETE and UPDATE. All 102 permission definitions and all 234 exact role grants match the manifest. The 118 FK column pairs include the two-column bay reference and therefore form 117 constraints.

ServiceBay uses (workshop_id,bay_no), InvoiceLine uses (invoice_id,line_no), and ProcurementOrderLine uses (procurement_order_id,line_no). Vehicle.row_ver is SQL Server ROWVERSION. AppUser.employee_id has no unique constraint or unique index.

| Application role | Atomic grants |
|---|---:|
| Administrator | 102 |
| SalesConsultant | 32 |
| WorkshopManager | 25 |
| InventoryManager | 37 |
| FinanceOfficer | 38 |

`UX_Booking_ActiveVehicle` is unique on Booking(vehicle_id) with `WHERE status IN ('Pending','Confirmed')`. The four required nullable 1:1 indexes are unique on Branch.manager_employee_id, Workshop.manager_employee_id, FinancialTransaction.transfer_id and ApprovalRequest.procurement_order_id, each with `WHERE column IS NOT NULL`.

Other filtered indexes cover optional natural keys and 1:1 FKs, primary customer phones, open consultant assignments, active service bays, active booking approvals and open LowStock/LowVehicleStock alerts. The complete actual names, ordered key columns and predicates are in section D of [the SSMS verification output](../db/tests/SSMS_Verification_output.txt). These are integrity indexes. We did not add Phase 9 performance indexes.

The 224 audited conditions do not imply 224 CHECK objects. Some conditions share one same-row CHECK; others need keys, procedures or triggers. [phase3_enforcement.json](../docs/design/phase3_enforcement.json) maps every condition to concrete CHECK names and records remaining mixed-layer work. No same-row condition is left without a mapped predicate.

## Execution evidence

We ran `python tools/database/execute_phase3.py` with its default `localhost\SCMS2022` target. It invokes the ordinary runner and sqlcmd. The submitted SQL does not need Python at runtime. The process [execution ledger](../db/tests/phase3_execution.json) records every actual command, UTC time, output path and exit code.

| Execution | Exit code | Evidence |
|---|---:|---|
| Engine diagnostic and major-version assertion | 0 | [Engine](../db/tests/phase3_engine_output.txt) |
| First complete deployment | 0 | [First run](../db/tests/phase3_run1_output.txt) |
| Second complete deployment | 0 | [Second run](../db/tests/phase3_run2_output.txt) |
| Constraint suite | 0 | [24 of 24 passed](../db/tests/01_constraints_output.txt) |
| Catalog, seed and baseline security checks | 0 | [Catalog](../db/tests/02_catalog_security_output.txt) |
| Encryption, masking, hashing and scoring | 0 | [Helpers](../db/tests/03_helpers_output.txt) |
| Explicit impersonated role operations | 0 | [Roles](../db/tests/04_roles_output.txt) |
| Full dictionary and manifest comparison | 0 | [Dictionary](../db/tests/phase3_dictionary_output.txt) |
| SSMS-compatible verification script through sqlcmd | 0 | [Lab script output](../db/tests/SSMS_Verification_output.txt) |

Both deployments succeeded on SQL Server 2022. The second did not recreate the database or encryption keys and did not duplicate lookup, permission or grant rows. Tests use rollback transactions, leaving zero test inventory rows. Early diagnostic outputs named phase3_setup_output, phase3_database_output, phase3_tables_output and phase3_current_run1_output belong to preliminary work on the original 2025 Express instance. They are not the successful 2022 deployment evidence above.

The 24 invalid tests verify the actual error number and named constraint. Fixture creation fails the suite if any required parent is invalid. Tests include negative and over-reserved BranchStock, invalid domains, duplicate natural keys, negative prices, an invalid FK, duplicate chassis, a second active booking, duplicate non-NULL manager, negative or excessive part consumption, missing invoice source, invalid discount sign, duplicate composite bay key, missing composite bay reference and malformed hexadecimal hash. Each invalid statement is rolled back to its savepoint, and the complete fixture transaction is rolled back.

## Encryption and database access results

The database master key and SymKeyScms report AES_256 and 256-bit keys. CertScms exists. Encrypting the synthetic CNIC produced 84 bytes of ciphertext, different from its UTF-16 plaintext. Decryption returned the original value. Closing the symmetric key made both encryption and decryption helpers return NULL. Normalized CNIC and phone hash equality tests passed, as did distinct-input and NULL tests.

The CNIC mask is `*****-*******-1`; the phone mask is `*******4567`. Short or invalid inputs return `[masked]`. Lead score tests passed for the model's 100-point and 50-point examples and exact 24-hour, 72-hour and seven-day boundaries. Invalid domain, negative budget and future inquiry inputs returned NULL. The function does not automatically refresh stored scores.

Every test user WITHOUT LOGIN successfully read Make and executed phone masking. Each was denied confidential vehicle cost reads, direct catalogue UPDATE and direct decryption, with actual SQL Server permission error 229. The earlier baseline also verified denied Customer reads for all five users. No application role was granted db_owner or sysadmin. An Administrator application grant is not a SQL Server administrator grant.

The UDFs compile and execute on SQL Server 2022. OPEN/CLOSE SYMMETRIC KEY must occur in the caller's session, outside UDFs. We implemented all six planned helpers. We did not replace bcrypt with encryption. [Setup documentation](../docs/database_setup.md) explains secret provisioning, key lifetime, normalized equality lookup and recovery. The ignored local bootstrap secret has file access restricted to the current Windows account and SYSTEM. It is absent from submitted DDL and evidence.

## SSMS demonstration and screenshot checklist

We provide [SSMS_Verification.sql](SSMS_Verification.sql) with labelled sections A to J. It uses normal T-SQL and GO, with no SQLCMD directives. It passed through sqlcmd on the real 2022 engine. We attempted to launch the installed SSMS application for screenshots. A completed connected SSMS window was not available to capture during that attempt. We leave the following explicit placeholders rather than presenting terminal output as an application screenshot.

| Placeholder | Exact action in SSMS |
|---|---|
| [Screenshot P3-A: SSMS connected to ScmsDB] | Connect to localhost\SCMS2022 with Windows authentication. Run section A. Include the status bar and engine results. |
| [Screenshot P3-B: Object Explorer tables] | Expand Databases, ScmsDB, Tables. Include the server node and dbo tables. |
| [Screenshot P3-C: Catalog counts] | Execute section B's count query. Show 50 tables, 472 columns, 50 PKs and 117 FKs. |
| [Screenshot P3-D: Filtered unique indexes] | Execute section D. Show UX_Booking_ActiveVehicle and nullable manager indexes with predicates. |
| [Screenshot P3-H: Rejected constraint] | Execute section H. Capture error 547 naming CK_Variant_list_price and the rollback result. |
| [Screenshot P3-I: Role permission test] | Execute section I's test_consultant block. Show allowed Make read and denied cost/write/decryption results. |
| [Screenshot P3-J: Encryption and masks] | Execute section J. Show PASS, 84 ciphertext bytes and synthetic masked outputs. |

Screenshot capture remains a presentation step for the team. Database implementation and automated execution do not depend on it.

## Deferred work and handoff

Phases 6 and 7 still implement transition guards, approval authority and matching targets, self approval, invoice and payment/refund sums, delivery prerequisites, budgets, stock movements, total specialization, required child participation, audit/outbox writers and scheduled refresh. BR12's multiple-account self-approval issue is recorded for review without changing its current policy. Phase 8 supplies role views. Own, branch, masked and phone-only authorization still requires the exact trusted identity and resource predicates in authorization_scopes.md. We have not claimed that RolePermission rows alone enforce those scopes.

No conceptual model modification was needed, so there is no new model to re-upload from this phase. The plan remains five pushes by Usman and five by Alishba. No Git command was run. Phase 4 sample and bulk data scripts were not created. Push 4 is not marked complete.

Phase 3 implementation complete, ready for review before Phase 4.
