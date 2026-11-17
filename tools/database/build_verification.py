"""Build the SSMS lab verification and focused database role tests."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
def write(p,s): (ROOT/p).write_text(s,encoding='utf-8')
head='USE ScmsDB;\nGO\nSET NOCOUNT ON;\nSET QUOTED_IDENTIFIER ON;\nGO\n'
security=head
for role in ('admin','consultant','workshop','inventory','finance'):
    security+=f'''EXECUTE AS USER=N'test_{role}';
BEGIN TRY
 SELECT USER_NAME() tested_user;
 SELECT TOP (1) name FROM dbo.Make;
 IF HAS_PERMS_BY_NAME('dbo.Make','OBJECT','SELECT')<>1 THROW 50003,'Phase 3 verification failed.',1;
 BEGIN TRY
  EXEC(N'SELECT purchase_cost FROM dbo.Vehicle;');
  THROW 50003,'Phase 3 verification failed.',1;
 END TRY BEGIN CATCH
  IF ERROR_NUMBER()<>230 AND ERROR_NUMBER()<>229 THROW;
  SELECT 'PASS: confidential cost denied' result,ERROR_NUMBER() actual_error;
 END CATCH;
 BEGIN TRY
  EXEC(N'UPDATE dbo.Make SET name=name;');
  THROW 50003,'Phase 3 verification failed.',1;
 END TRY BEGIN CATCH
  IF ERROR_NUMBER()<>229 THROW;
  SELECT 'PASS: direct catalogue write denied' result,ERROR_NUMBER() actual_error;
 END CATCH;
 BEGIN TRY
  EXEC(N'SELECT dbo.fn_DecryptText(0x00);');
  THROW 50003,'Phase 3 verification failed.',1;
 END TRY BEGIN CATCH
  IF ERROR_NUMBER()<>229 THROW;
  SELECT 'PASS: direct decryption denied' result,ERROR_NUMBER() actual_error;
 END CATCH;
 SELECT dbo.fn_MaskPhone(N'03001234567') permitted_masking;
 REVERT;
END TRY BEGIN CATCH
 REVERT;
 THROW;
END CATCH;
GO
'''
write('db/tests/04_roles_test.sql',security)
verify=head+'''-- A. We verify the engine, database and isolation options. Required major version: 16.
SELECT @@SERVERNAME AS server_name, CONVERT(varchar(80),SERVERPROPERTY('Edition')) AS edition,
 CONVERT(varchar(30),SERVERPROPERTY('ProductVersion')) AS product_version,
 CONVERT(int,SERVERPROPERTY('ProductMajorVersion')) AS major_version,
 ORIGINAL_LOGIN() AS login_name,DB_NAME() AS current_database;
SELECT name,collation_name,snapshot_isolation_state_desc,is_read_committed_snapshot_on FROM sys.databases WHERE name=DB_NAME();
GO
-- B. We expect 50 tables, 472 physical columns and 50 primary keys.
SELECT name FROM sys.tables WHERE is_ms_shipped=0 ORDER BY name;
SELECT (SELECT COUNT(*) FROM sys.tables WHERE is_ms_shipped=0) AS tables,
 (SELECT COUNT(*) FROM sys.columns c JOIN sys.tables t ON t.object_id=c.object_id WHERE t.is_ms_shipped=0) AS physical_columns,
 (SELECT COUNT(*) FROM sys.key_constraints WHERE type='PK') AS primary_keys,
 (SELECT COUNT(*) FROM sys.foreign_keys) AS foreign_keys,
 (SELECT COUNT(*) FROM sys.check_constraints) AS checks,
 (SELECT COUNT(*) FROM sys.default_constraints) AS defaults;
GO
-- C. We inspect primary keys in column order and all 117 foreign keys.
SELECT t.name AS table_name,k.name AS primary_key,c.name AS column_name,ic.key_ordinal
FROM sys.key_constraints k JOIN sys.tables t ON t.object_id=k.parent_object_id
JOIN sys.index_columns ic ON ic.object_id=t.object_id AND ic.index_id=k.unique_index_id
JOIN sys.columns c ON c.object_id=t.object_id AND c.column_id=ic.column_id WHERE k.type='PK' ORDER BY t.name,ic.key_ordinal;
SELECT f.name,OBJECT_NAME(f.parent_object_id) child,OBJECT_NAME(f.referenced_object_id) parent,
 f.delete_referential_action_desc,f.update_referential_action_desc,f.is_disabled,f.is_not_trusted FROM sys.foreign_keys f ORDER BY f.name;
GO
-- D. These unique indexes enforce conditional business rules.
SELECT t.name AS table_name,i.name,c.name AS key_column,ic.key_ordinal,i.filter_definition
FROM sys.indexes i JOIN sys.tables t ON t.object_id=i.object_id
JOIN sys.index_columns ic ON ic.object_id=i.object_id AND ic.index_id=i.index_id
JOIN sys.columns c ON c.object_id=t.object_id AND c.column_id=ic.column_id
WHERE i.is_unique=1 AND i.has_filter=1 ORDER BY i.name,ic.key_ordinal;
GO
-- E. We inspect the actual CHECK and DEFAULT definitions.
SELECT OBJECT_NAME(parent_object_id) table_name,name,definition,is_disabled,is_not_trusted FROM sys.check_constraints ORDER BY name;
SELECT OBJECT_NAME(parent_object_id) table_name,name,definition FROM sys.default_constraints ORDER BY name;
GO
-- F. Atomic grants must total 102, 32, 25, 37 and 38 respectively, 234 overall.
SELECT r.role_name,COUNT(rp.permission_id) permission_count FROM dbo.Role r LEFT JOIN dbo.RolePermission rp ON rp.role_id=r.role_id GROUP BY r.role_name;
SELECT COUNT(*) atomic_permissions FROM dbo.Permission;
SELECT COUNT(*) total_role_grants FROM dbo.RolePermission;
GO
-- G. These are reference records only. Phase 4 business data is not seeded.
SELECT * FROM dbo.Make;
SELECT * FROM dbo.VehicleModel;
SELECT * FROM dbo.Variant;
SELECT branch_id,branch_code,name,city FROM dbo.Branch;
SELECT * FROM dbo.Workshop;
SELECT * FROM dbo.ServiceBay;
SELECT entity_name,COUNT(*) allowed_transitions FROM dbo.StatusTransition GROUP BY entity_name;
SELECT * FROM dbo.ApprovalPolicy;
GO
-- H. We accept a valid value, reject an invalid value, and roll back both.
BEGIN TRAN;
UPDATE dbo.Variant SET list_price=list_price+1 WHERE variant_id=(SELECT MIN(variant_id) FROM dbo.Variant);
SELECT 'Valid positive price accepted' result;
BEGIN TRY
 UPDATE dbo.Variant SET list_price=-1 WHERE variant_id=(SELECT MIN(variant_id) FROM dbo.Variant);
 ROLLBACK;
 THROW 50003,'Phase 3 verification failed.',1;
END TRY BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 IF ERROR_NUMBER()<>547 OR CHARINDEX('CK_Variant_list_price',ERROR_MESSAGE())=0 THROW;
 SELECT 'PASS: negative price rejected' result,ERROR_NUMBER() error_number,ERROR_MESSAGE() error_message;
END CATCH;
GO
-- I. We show database permissions, then impersonate each test user WITHOUT LOGIN.
SELECT r.name database_role,p.permission_name,p.state_desc,OBJECT_NAME(p.major_id) object_name,COL_NAME(p.major_id,p.minor_id) column_name
FROM sys.database_permissions p JOIN sys.database_principals r ON r.principal_id=p.grantee_principal_id WHERE r.name LIKE 'db_role_%' ORDER BY r.name,object_name;
GO
'''+security+'''-- J. We use only synthetic identifiers. Keys must be closed before impersonation.
'''+(ROOT/'db/tests/03_helpers_test.sql').read_text()
write('04_SQL/SSMS_Verification.sql',verify)
print('Built SSMS verification and explicit role tests.')
