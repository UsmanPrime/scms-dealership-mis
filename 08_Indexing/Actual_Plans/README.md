# Saved indexing evidence

These files come from our 21 November 2026 local SQL Server 2022 benchmark. Open each .sqlplan in SSMS. The before plans keep the existing schema and integrity indexes. The after plans add the two performance indexes. The inventory trial adds an item-type index in a separate test. The read summary and write outputs belong to the same benchmark. The writes used rolled-back 120-row batches. [Indexing report](../Indexing_Report.pdf)
