USE ScmsDB;
GO
SET NOCOUNT ON;
OPEN SYMMETRIC KEY SymKeyScms DECRYPTION BY CERTIFICATE CertScms;
DECLARE @plain nvarchar(100)=N'12345-1234567-1', @cipher varbinary(256)=dbo.fn_EncryptText(N'12345-1234567-1');
IF @cipher IS NULL OR @cipher=CONVERT(varbinary(256),@plain) OR dbo.fn_DecryptText(@cipher)<>@plain
 THROW 50003,'Phase 3 verification failed.',1;
SELECT 'PASS' encryption_roundtrip, DATALENGTH(@cipher) ciphertext_bytes,
 dbo.fn_MaskCnic(dbo.fn_DecryptText(@cipher)) masked_cnic,
 dbo.fn_MaskPhone(N'0300-1234567') masked_phone;
CLOSE SYMMETRIC KEY SymKeyScms;
IF dbo.fn_DecryptText(@cipher) IS NOT NULL OR dbo.fn_EncryptText(@plain) IS NOT NULL
 THROW 50003,'Phase 3 verification failed.',1;
IF dbo.fn_HashText(N'12345-1234567-1')<>dbo.fn_HashText(N' 1234512345671 ')
 OR dbo.fn_HashText(N'0300-1234567')<>dbo.fn_HashText(N'03001234567')
 OR dbo.fn_HashText(N'abc')=dbo.fn_HashText(N'other')
 OR dbo.fn_HashText(NULL) IS NOT NULL
 THROW 50003,'Phase 3 verification failed.',1;
IF dbo.fn_MaskCnic(N'bad')<>N'[masked]' OR dbo.fn_MaskPhone(N'123')<>N'[masked]'
 OR dbo.fn_MaskPhone(NULL) IS NOT NULL OR dbo.fn_MaskCnic(NULL) IS NOT NULL
 THROW 50003,'Phase 3 verification failed.',1;
DECLARE @now datetime2(3)='20261117 12:00:00';
IF dbo.fn_LeadScore('Purchase','WalkIn','Cash',0,100,100,@now,@now)<>100
 OR dbo.fn_LeadScore('TestDrive','Website','Undecided',0,NULL,100,@now,@now)<>50
 OR dbo.fn_LeadScore('Purchase','WalkIn','Cash',0,100,100,DATEADD(hour,-24,@now),@now)<>93
 OR dbo.fn_LeadScore('Purchase','WalkIn','Cash',0,100,100,DATEADD(hour,-72,@now),@now)<>88
 OR dbo.fn_LeadScore('Purchase','WalkIn','Cash',0,100,100,DATEADD(day,-7,@now),@now)<>85
 OR dbo.fn_LeadScore('Other','WalkIn','Cash',0,100,100,@now,@now) IS NOT NULL
 OR dbo.fn_LeadScore('Purchase','WalkIn','Cash',0,100,100,DATEADD(day,1,@now),@now) IS NOT NULL
 OR dbo.fn_LeadScore('Purchase','WalkIn','Cash',0,-1,100,@now,@now) IS NOT NULL
 THROW 50003,'Phase 3 verification failed.',1;
SELECT 'PASS' normalized_hash_equality,'PASS' invalid_input_masking,'PASS' null_inputs,
 'PASS' closed_key_returns_null,'PASS' lead_score_examples_and_time_boundaries;
GO
