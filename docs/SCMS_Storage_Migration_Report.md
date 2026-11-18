# SCMS storage migration report

We kept the repository at `E:\OneDrive - FAST National University\FAST\BS (CY)\5th Semester\Data Base\Project\scms-dealership-mis`. We created the requested local directories under `D:\SCMS_Local` and reused the tool installations under `D:\tools`.

## Drive measurements

| Drive | Capacity in bytes | Used before in bytes | Free before in bytes | Free after in bytes |
|---|---:|---:|---:|---:|
| C: | 238,776,479,744 | 237,054,500,864 | 1,721,978,880 | 2,647,490,560 |
| D: | 185,786,691,584 | 149,365,497,856 | 36,421,193,728 | 36,285,833,216 |

C: free space increased by 925,511,680 bytes over the measurement window. We attribute 11,314,959 source bytes across 368 files to the verified moves. The drive-wide delta includes concurrent Windows and application activity. D: received the moved files, a verified backup and smoke-test artifacts. We measured free bytes with .NET DriveInfo.

## Inventory and completed moves

We measured candidates before copying. The detailed inventory is in `D:\SCMS_Local\migration\before-folders.csv`. It records expanded paths, file counts, byte sizes and proposed destinations. We checked for active use and reparse points, copied each file, checked both SHA-256 hashes and removed each verified C: original. We recorded the result in `moved.csv` and separate file manifests in the same directory.

| C: source under %LOCALAPPDATA%\Temp | D: destination under SCMS_Local\migration\archive | Files | Bytes |
|---|---|---:|---:|
| scms-pdf-701c494a060e4ea28c9b31bb19d15a9c | Same directory name | 350 | 11,198,736 |
| scms-check-22cd7051fed54ed3917300a602027b32 | Same directory name | 18 | 116,223 |

The larger move contained temporary PDF and screenshot-processing files, SQL evidence queries and two disposable Chrome profiles. The second contained the temporary demo password verifier and its local dependencies. Both C: source directories were removed. Required screenshots, reports, query output and benchmark evidence remain in the submission tree on E:.

| C: area inspected | Size in bytes where measured | Disposition |
|---|---:|---|
| %LOCALAPPDATA%\pip\Cache | 1,483,177,866 | Shared cache. We retained it and set the SCMS pip cache on D:. |
| %LOCALAPPDATA%\npm-cache | 3,296,901,007 | Shared cache. We retained it and set the SCMS npm cache on D:. |
| %LOCALAPPDATA%\ms-playwright | 1,492,501,998 | Shared browser binaries. New SCMS sessions use the D: setting. |
| %USERPROFILE%\.codex\tmp | 1,712 | Shared Codex storage. Named SCMS scratch files were inventoried separately. |
| %APPDATA%\Microsoft\SQL Server Management Studio | 21,829 | Application state retained. |
| C:\Program Files\nodejs | 103,013,739 | Installed Node.js retained. |
| Default C: MSSQL16.SCMS2022 DATA, Log and Backup candidates | Path absent | We identified actual paths through SQL Server metadata. |
| General Temp, Edge and Chrome profiles, Downloads and setup logs | Scoped inspection | We left shared and personal files in place. We identified no C: installer, backup or engine log attributable exclusively to SCMS. |

## SQL Server files and backups

Windows authentication initially timed out. A retry succeeded and confirmed the instance and ScmsDB were online. All ScmsDB and SCMS2022 tempdb files were already on D:. The before and after paths are identical. The engine, ScmsDB and the Express instance stayed running during verification.

The file paths below are relative to `D:\tools\SQLServer2022Data\MSSQL16.SCMS2022\MSSQL\DATA`. No additional ScmsDB files appeared in `sys.master_files`.

| Database | Logical name | File and type | Allocated bytes |
|---|---|---|---:|
| ScmsDB | ScmsDB | ScmsDB.mdf, ROWS | 478,150,656 |
| ScmsDB | ScmsDB_log | ScmsDB_log.ldf, LOG | 411,041,792 |
| tempdb | tempdev | tempdb.mdf, ROWS | 8,388,608 |
| tempdb | templog | templog.ldf, LOG | 8,388,608 |
| tempdb | temp2 | tempdb_mssql_2.ndf, ROWS | 8,388,608 |

The engine error log is under the same instance's `Log\ERRORLOG` path on D:. Its default backup directory is the sibling `Backup` directory on D:. The Windows account lacked access to list those protected directories. We confirmed their locations through SQL Server.

We granted Modify on the dedicated `D:\SCMS_Local\sql\backups` directory to `NT SERVICE\MSSQL$SCMS2022`. We created and retained `ScmsDB-copy-only-20261118T155118423Z.bak` there. It contains 85,270,528 bytes. The copy-only full backup used compression and checksums, and SQL Server reported that the backup set was valid with `RESTORE VERIFYONLY`. This operation kept the normal backup chain and instance defaults in place. Future SCMS backups can use `tools\env\Backup-SCMS.ps1`.

To check paths in SSMS 22, connect to `localhost\SCMS2022` using Windows authentication and run the following query in a Query Editor.

```sql
USE master;
GO
SELECT SERVERPROPERTY('InstanceName') AS instance_name,
       SERVERPROPERTY('ErrorLogFileName') AS error_log,
       SERVERPROPERTY('InstanceDefaultBackupPath') AS default_backup_path;

SELECT d.name AS database_name, f.name AS logical_name,
       f.type_desc, f.physical_name,
       CONVERT(bigint, f.size) * 8192 AS allocated_bytes,
       LEFT(f.physical_name, 2) AS drive, d.state_desc
FROM sys.master_files AS f
JOIN sys.databases AS d ON d.database_id = f.database_id
WHERE d.name IN ('ScmsDB', 'tempdb')
ORDER BY d.name, f.file_id;
```

## Tool and project validation

We loaded the process-scoped environment and verified D: temporary-file resolution in Python and Node, the Python bytecode prefix, pip and npm cache paths, and the Playwright browsers environment path. We reused the existing Python 3.11.9 diagrams environment and Python 3.13.4 reporting environment. Node 24.11.0, npm 11.6.1 and the existing mssql ODBC dependency loaded successfully. We opened a fresh one-page ERD PDF exported by draw.io on D: and a one-page Chrome PDF produced with a dedicated D: browser profile. Reading the five-page Phase 6 report also succeeded. We retained personal profiles and did not install Playwright binaries.

The live SQL smoke query confirmed 50 tables, 472 columns, 117 trusted foreign keys, 102 permissions, 234 role grants, 18 Phase 6 entry points, nine active demo accounts and zero operational triggers. The application authorization call and an encryption/decryption round trip against the existing certificate and symmetric key passed. We checked the existing invoice sequence and used read-only smoke queries in place of a procedure redeployment or concurrency run.

The standard Phase 4 DBCC and initial Phase 5 run encountered parallel worker and memory-grant waits. We used scratch copies on D: for the final regression. The Phase 4 copy ran the original business checks with serial plans and used live metadata to scan every CHECK expression and foreign key for invalid rows. All 29 checks passed with zero violations, including all five demo stories. The Phase 5 copy kept the 35 original query blocks and used statement-level MAXDOP 1. All 35 blocks completed through the final marker. We preserved the repository SQL and engine settings. The evidence files are phase4-serial-output.txt and phase5-serial-evidence.txt.

The Express service retained the same process ID before and after inspection. We made no Git operations and did not start Phase 7. The working logs, manifests and smoke-test output are in `D:\SCMS_Local\migration`.
