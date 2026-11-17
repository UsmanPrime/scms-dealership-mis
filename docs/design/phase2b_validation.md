# Phase 2b validation and rebuilding

We completed mapping, the five-page horizontal schema diagram, the 50-table dictionary and six normalization examples. The full rows use 11 pt diagram text and 12 pt relation names. Pages are content sized because one horizontal row per relation cannot fit legibly on A3. Use the vector PDF at useful zoom or tiled printing. The dictionary provides a conventional paginated reading copy. All five actual draw.io PNGs were visually inspected. We also inspected PDF raster samples.

| Page | Subject | Dimensions | Complete relations | Crossings |
|---|---|---|---|---|
| 1 | Organisation and Security | 2630 x 2480 | 8 | 0 |
| 2 | Sales and CRM | 3894 x 2760 | 9 | 0 |
| 3 | Vehicles and Inventory | 3350 x 4720 | 16 | 0 |
| 4 | Workshop | 4330 x 1640 | 5 | 0 |
| 5 | Finance, Approvals and Audit | 2994 x 3600 | 12 | 0 |

The 50 relations have 472 physical columns and 117 FK constraints. One FK is composite: ServiceJob(workshop_id,bay_no) references ServiceBay(workshop_id,bay_no). The schema draws both components, so there are 118 component arrows. Each arrow identifies its constraint in XML. Repeated reference rows do not add complete relations. Names are below the PK stub cells so no incoming arrow runs through a name label. The two ServiceBay references show the same composite key, one for each component arrow.

The source model was corrected in this phase: seven monetary DECIMAL(12,2) declarations became DECIMAL(14,2), matching the stated monetary convention. The existing GRANTS.granted_at attribute now has explicit DATETIME2(3), NOT NULL and SYSUTCDATETIME() details. Counts, columns, relationships and business rules are unchanged. Re-upload conceptual_model.md to ChatGPT project sources. Downstream mapping, the dictionary, generated metadata and future DDL use the corrected declarations. The existing ERD does not display SQL types, so its graphic content is unaffected.

The normalization checks enumerate minimal candidate keys by closure, test sample rows against the declared FDs, reconstruct sample universal rows by natural join, and check dependency preservation using projected FD closures. The report supplies the general lossless proofs through shared parent keys. Sample rejoins alone are not proofs for all instances. The separate teaching example has candidate keys SC and ST, is 3NF but not BCNF under SC -> T and T -> C, and has a lossless BCNF decomposition that does not preserve SC -> T locally. Stored Inquiry priority depends on stored lead_score, so we explicitly do not claim the entire cached Inquiry row is strict 3NF or BCNF.

No course PDFs, slides or Lecture 8 were found locally. The reports identify that limitation. We did not invent course page citations.

## Rebuild from the repository root

```powershell
python tools/diagrams/schema_layout.py
python tools/diagrams/check_phase2b.py
python tools/diagrams/check_layout.py 02_Schema/Relational_Schema.drawio --verbose
& 'D:\tools\python-venvs\scms-diagrams\Scripts\python.exe' tools/diagrams/phase2b_outputs.py
& 'D:\tools\python-venvs\scms-diagrams\Scripts\python.exe' tools/diagrams/validate_phase2b_exports.py
```

The exporter uses D:\tools\drawio\draw.io.exe, the isolated export profile, disabled GPU acceleration and 1-based page indexes. PNGs and PDF samples stay in the ignored tools/diagrams/preview directory. Report conversion uses the existing PyMuPDF Story HTML paginator. No new package was installed for Phase 2b. The two Markdown reports remain editable sources.

The check reports are schema_layout_report.txt, phase2b_validation.json and phase2b_export_validation.json under tools/diagrams/. Every required output exists. The schema layout has zero overlaps, edges through unrelated shapes, crossings, outside-page content, colour violations and label conflicts. PDF validation opens every document without repair, checks page order/content and text bounds, and verifies every diagram vertex label. No blank PDF page or PNG was found.

Manual review remains useful for wording and viva practice. Alishba leads mapping and normalization, then Usman explains both independently. No mandatory diagram nudge or screenshot remains. Phase 3 needs the SQL Server instance name, authentication method, edition and available Agent scheduling. The final correction below resolves the earlier Permission.crud_type and BR43 review notes. No SQL DDL or other Phase 3 work was implemented. Push 3 is pending for Alishba.

## Exact type corrections

The seven widened monetary fields are Employee.monthly_salary, VehicleTransfer.transport_cost, InventoryItem.unit_cost, InventoryItem.unit_price, StockMovement.unit_cost, ServiceJob.labour_charge and ServiceJobPart.unit_price. Each changed from DECIMAL(12,2) to DECIMAL(14,2). No percentage or quantity precision changed. The GRANTS relationship already had granted_at; we made its physical timestamp definition explicit rather than adding a new attribute.

Final PDFs: Relational_Schema.pdf has 5 pages and 82347 bytes; Relational_Schema_Tables.pdf has 61 pages and 878035 bytes; Normalization.pdf has 14 pages and 221236 bytes. All pass structural and content checks.


## Final permission and constraint correction before Push 3

We retained Permission.code UNIQUE, crud_type CHAR(1), the five roles and RolePermission(role_id,permission_id,granted_at). Section 7 now lists 102 exact atomic permissions and 234 grants. Administrator receives 102, SalesConsultant 32, WorkshopManager 25, InventoryManager 37 and FinanceOfficer 38. The deterministic permission_seed_manifest.json contains seed rows and separate scope policy. It retains the former matrix as migration evidence. The validator reconstructs that matrix's exact CRUD subsets and scopes and compares them to both the model and manifest. No manage wildcard or alias remains valid, and no role receives broader access.

The authorization_scopes.md policy specifies the exact own, branch, service, Pending, unpaid, masked and phone-only predicates. Procedures resolve the authenticated AppUser through SESSION_CONTEXT and apply both action grants and resource predicates inside the write transaction. Views and reporting queries apply matching row filters and column restrictions. A RolePermission row does not authorize an arbitrary resource or decryption. Inventory does not gain a ledger or customer grant from a visibility note. Finance's audit access has an explicit financial-table whitelist. Existing purchase-cost restrictions and phone-only exceptions remain.

The constraint audit inventories all 224 nonempty dictionary conditions: 217 same-row conditions, two JSON checks combined with writer validation, one reversal rule combined with a trigger, one licence rule combined with workflow retention, two descriptive/input conditions and one actor FK/provenance condition. These are condition entries, not 224 emitted SQL CHECK statements. Some entries share one eventual predicate. The audit also lists unique attributes and non-stored derived formulas. It explains UNIQUE/FK/index mechanisms separately, every conditional family and SQL CHECK's acceptance of UNKNOWN. For an optional end after a nullable start, use end IS NULL OR (start IS NOT NULL AND end >= start). No cross-table CHECK or table-reading UDF is proposed.

BR43 now states field-specific sign rules. Discount and TradeInCredit invoice prices are negative, Adjustment stock movements may be negative, and refund amounts stay positive. We also made ServiceJobPart.qty_consumed >= 0 explicit alongside its sum bound; otherwise a negative consumed quantity could pass the old bound. This is a CHECK specification clarification, not a new physical column or type. CNIC/phone/licence input is validated before encryption. Hash shape and paired presence are row-local; plaintext correctness and matching hashes are trusted-writer responsibilities.

Phase 3 must implement row-local checks with NULL guards, keys, FKs, filtered nullable uniqueness and the business indexes already specified. Transaction and trigger phases must implement and test concurrent payment/refund totals, stock and budget propagation, approval policy/target checks, status transitions, specialization membership and workflow participation. A missing context must not bypass authorization. BR12 remains account-based; whether it should also prohibit approvals between two accounts of the same employee remains a later policy question. We did not change that settled rule.

Validation confirmed the identical physical signature for 50 tables, 472 columns and 117 FKs, plus 118 schema arrows. The 46 conceptual entities and 111 relationships remain. R03, the four nullable 1:1 uniqueness requirements, all seven widened monetary declarations and GRANTS.granted_at remain intact. SHA-256 comparisons prove both ERD artifacts, both schema diagram artifacts and the normalization Markdown/PDF were unchanged. Only the affected dictionary PDF was regenerated; the schema PDF still contains the actual five diagrams. All PDFs were reopened and checked. The new dictionary appendix was visually inspected after conversion.

Final correction commands, run from the repository root:

```powershell
python tools/diagrams/permission_catalog.py
python tools/diagrams/audit_constraints.py
python tools/diagrams/schema_layout.py --docs-only
python tools/diagrams/check_final_correction.py
python tools/diagrams/check_phase2b.py
python tools/diagrams/check_coverage.py
python tools/diagrams/check_layout.py 02_Schema/Relational_Schema.drawio --verbose
& 'D:\tools\python-venvs\scms-diagrams\Scripts\python.exe' tools/diagrams/phase2b_outputs.py --dictionary-only
& 'D:\tools\python-venvs\scms-diagrams\Scripts\python.exe' tools/diagrams/validate_phase2b_exports.py
```

The first two commands reproduce the manifest and audit deterministically. The final-correction check includes 75 NULL/sign cases in Python to check the predicate specifications; these are not executed SQL Server tests. The independent Phase 2b, ERD coverage, schema layout and actual PDF validators pass. Results are in final_correction_validation.json and the existing validation reports. No Phase 3 DDL, Git command, commit or push was performed. Push 3 remains pending for Alishba.

conceptual_model.md changed and must be re-uploaded to ChatGPT project sources. Future permission seed DML, views, procedures, role projections and CHECK definitions must use these corrected specifications. The additional scope, seed and constraint files remove ambiguity from those future tasks. The Phase 2a review was updated only to mark its two earlier notes resolved.
