| number | name | raised by | message |
|---|---|---|---|
| 50000 | StorageBackupGuard | tools/env/Backup-SCMS.ps1 | The backup requires SCMS2022 and an online ScmsDB. |
| 50001 | MissingDevelopmentKeyPassword | 01_security_setup.sql | Initialize the development key password on this connection. |
| 50002 | ConstraintTestFailure | db/tests/01_constraints_test.sql | Phase 3 constraint test failure. |
| 50003 | VerificationFailure | db/tests/03_helpers_test.sql, db/tests/04_roles_test.sql, 04_SQL/SSMS_Verification.sql | Phase 3 verification failed. |
| 50004 | Phase4Engine | 10_sample_data.sql, 11_bulk_data.sql | Phase 4 requires SQL Server 2022. |
| 50005 | Phase4LoadLock | 10_sample_data.sql, 11_bulk_data.sql | Could not acquire the Phase 4 load lock. |
| 50006 | Phase4Identifier | 10_sample_data.sql, 11_bulk_data.sql | Invalid synthetic identifier. |
| 50007 | Phase4Configuration | 11_bulk_data.sql | Load sample data first and choose a scale from 1 to 100. |
| 50008 | Phase4Validation | db/tests/02_data_validation.sql | Phase 4 validation failed. |
| 50009 | WorkshopSeedStock | 11_bulk_data.sql | Workshop seed movement would overdraw branch stock. |
| 50010 | VehicleUnavailable | usp_BookVehicle | Vehicle is already booked or unavailable. |
| 50011 | InvalidActor | usp_AuthorizeOrThrow | An active authenticated application user is required. |
| 50012 | PermissionDenied | usp_AuthorizeOrThrow | Action is outside the granted permission or resource scope. |
| 50013 | InvalidInput | Phase 6 procedures, trg_ApprovalRequest_History | The supplied values are invalid for this operation. Approval rejection requires a reason. |
| 50014 | ResourceNotFound | Phase 6 procedures | Required resource is unavailable or does not exist. |
| 50015 | InvalidState | Phase 6 procedures | Current state does not allow this operation. |
| 50017 | PaymentBalance | Payment or approval execution | Amount is inconsistent with the outstanding balance. |
| 50018 | ApprovalRequired | Approval workflows | A valid approval is required. |
| 50019 | SelfDecision | usp_DecideApproval | The requester and decision maker must be different employees. |
| 50020 | InsufficientStock | usp_IssuePart | Available stock is insufficient. |
| 50021 | BudgetLimit | Expense, dispatch and part issue | The monthly budget is missing or insufficient. |
| 50022 | ReferenceConflict | Phase 6 procedures | The reference already identifies a different request. |
| 50023 | WorkSerialization | Phase 6 procedures | Could not obtain the workflow lock. |
| 50024 | Phase6Assertion | Phase 6 evidence scripts | An assertion failed. |
| 50025 | Phase7Deployment | Phase 7 migration, seed loader | Deploy in ScmsDB on a clean connection with nested AFTER triggers enabled. Load historical seed data before deploying Phase 7. |
| 50026 | InvalidTransition | Phase 7 status triggers | Invalid status transition or booking vehicle/inquiry change. |
| 50027 | DiscountApproval | trg_Booking_ReserveVehicle | Confirming this discount requires a matching executed approval. |
| 50028 | DeliveryState | trg_Delivery_Propagate | Delivery requires a booked inquiry and a settled booking at the selling branch. |
| 50029 | BayUnavailable | trg_ServiceJob_BayStatus | The service bay is not free. |
| 50030 | StockBalance | trg_StockMovement_Apply | Movement would make available stock negative or exceed the stock limit. |
| 50031 | PostedPayment | trg_Payment_PostLedger | Posted payment values are fixed. Use a refund or a reversing entry. |
| 50032 | ExcessRefund | trg_Payment_PostLedger | Refunds cannot exceed the amount paid on the invoice. |
| 50033 | AppendOnlyLedger | trg_FinancialTransaction_Audit | The financial ledger is append only. |
| 50034 | Phase7Assertion | Phase 7 evidence scripts | A Phase 7 assertion failed. |
| 50035 | AppendOnlyMovement | trg_StockMovement_Apply | Stock movements are append only. Enter an adjustment. |
| 50036 | Phase8Assertion | Phase 8 validation | A view, permission or result assertion failed. |
