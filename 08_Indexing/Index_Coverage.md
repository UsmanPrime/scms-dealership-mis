# Index coverage

Keys and constraints come from db/02_tables.sql. The two additional indexes come from the identical db/23_indexes.sql and 08_Indexing/indexes.sql. Q1–Q5 refer to the saved indexing evidence. The operational query catalog uses separate numbering.

| Attribute | Index | Key columns | Type | Query or evidence |
| --- | --- | --- | --- | --- |
| Branch / location | `UQ_Branch_branch_code` | `Branch(branch_code)` | Unique nonclustered, single | Q1/Q2/Q5 seek by branch code. |
| Branch stock / status / variant | `IX_Vehicle_current_branch_id_status_variant_id` | `Vehicle(current_branch_id, status, variant_id)` | Nonclustered, composite | Q1/Q2 seek. Q3 status-only scans the narrower index. |
| Make name | `UQ_Make_name` | `Make(name)` | Unique nonclustered, single | Make name lookup. Q2 recorded PK_Make seeks by make_id instead. |
| Model name within make | `UQ_VehicleModel_make_id_model_name` | `VehicleModel(make_id, model_name)` | Unique nonclustered, composite | Model lookup within a make. Q2 recorded PK_VehicleModel seeks by model_id instead. |
| Variant within model | `UQ_Variant_model_id_variant_name` | `Variant(model_id, variant_name)` | Unique nonclustered, composite | Catalog lookup. Q1/Q2 recorded PK_Variant seeks by variant_id. |
| Stock per branch | `PK_BranchStock` | `BranchStock(branch_id, item_id)` | Clustered primary key, composite | Q5 seeks the selected branch stock. |
| Inventory item type | `PK_InventoryItem` | `InventoryItem(item_id)` | Clustered primary key, single | Q5 seeks items by ID and filters item_type. No retained index keyed on item_type. |
| Ledger timestamp | `IX_FinancialTransaction_txn_at` | `FinancialTransaction(txn_at)` | Nonclustered, single | Q4 seeks a one-day ledger range. |

The branch-first Vehicle index narrows the branch and status lookup and carries variant_id plus colour, model_year, condition and asking_price. In the recorded Q1 run it reduced reads from 1,696 to 974. Q2 fell from 1,414 to 692 reads. Q3 still scans because status is not the leading key, but reads dropped from 728 to 280.

The ledger index supports selective ranges on txn_at and covers branch_id, category, direction and amount. Q4 dropped from 10,107 to 13 reads and from 53 ms to 3 ms. The saved 120-row write batches show the extra log overhead, including 137,296 to 156,496 bytes for ledger inserts.

The Q5 item_type-only trial used an eight-row item catalog. SQL Server kept the same plan and 16 logical reads. The index was rolled back. BranchStock and InventoryItem primary-key seeks support the query before the type filter. The rubric's named index coverage is present. The project statement also lists item type as an example, and there is no direct type-key index in this release. The recorded trial provided no justification for retaining it.

[Before, after and trial execution plans](Actual_Plans/README.md) · [Indexing report](Indexing_Report.pdf) · [Operational query catalog](../04_SQL/Query_Catalog.md)
