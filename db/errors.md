| number | name | raised by | message |
|---|---|---|---|
| 50001 | MissingDevelopmentKeyPassword | 01_security_setup.sql | Initialize the development key password on this connection. |
| 50002 | ConstraintTestFailure | db/tests/01_constraints_test.sql | Phase 3 constraint test failure. |
| 50003 | VerificationFailure | db/tests/03_helpers_test.sql, db/tests/04_roles_test.sql, 04_SQL/SSMS_Verification.sql | Phase 3 verification failed. |
| 50004 | Phase4Engine | 10_sample_data.sql, 11_bulk_data.sql | Phase 4 requires SQL Server 2022. |
| 50005 | Phase4LoadLock | 10_sample_data.sql, 11_bulk_data.sql | Could not acquire the Phase 4 load lock. |
| 50006 | Phase4Identifier | 10_sample_data.sql, 11_bulk_data.sql | Invalid synthetic identifier. |
| 50007 | Phase4Configuration | 11_bulk_data.sql | Load sample data first and choose a scale from 1 to 100. |
| 50008 | Phase4Validation | db/tests/02_data_validation.sql | Phase 4 validation failed. |
| 50009 | WorkshopSeedStock | 11_bulk_data.sql | Workshop seed movement would overdraw branch stock. |
