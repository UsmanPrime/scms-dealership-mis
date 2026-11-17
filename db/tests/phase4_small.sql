USE ScmsDB;
GO
EXEC sys.sp_set_session_context @key=N'scms_bulk_percent',@value=1;
GO
