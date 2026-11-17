USE ScmsDB;
GO
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;
GO
EXECUTE AS USER=N'test_admin';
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
EXECUTE AS USER=N'test_consultant';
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
EXECUTE AS USER=N'test_workshop';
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
EXECUTE AS USER=N'test_inventory';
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
EXECUTE AS USER=N'test_finance';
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
