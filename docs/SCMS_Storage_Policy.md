# SCMS Storage Policy

We keep the SCMS repository at `E:\OneDrive - FAST National University\FAST\BS (CY)\5th Semester\Data Base\Project\scms-dealership-mis`. Source code, final deliverables and required submission evidence stay there. We keep secrets and database backups outside Git.

We use `D:\SCMS_Local` for SCMS downloads, caches, scratch data, temporary output, database backups, build output and migration logs. We reuse the tools and Python environments under `D:\tools`. Before installing dependencies or generating large output in any future phase, we check this policy and start the project environment. We keep large project output off C: when the tool supports a D: destination. Small operating system and application files may remain on C:.

From the repository root, run this in the PowerShell session that will launch the tools.

```powershell
. .\tools\env\Enter-SCMS.ps1
python -m pip cache dir
npm.cmd config get cache
```

The script sets process environment variables, so child commands inherit them. Existing shells, user settings and machine settings keep their own values. Vite, TypeScript and other packages may need the normal project dependency layout. We use supported cache, output and temporary-file settings for each tool.

We put automated browser binaries in `D:\SCMS_Local\cache\playwright`. For a persistent test browser, we configure a dedicated profile under `D:\SCMS_Local\cache\browser` and explicit download and output paths under `D:\SCMS_Local\temp` or `exports`. A personal browser profile stays separate. Screenshots used in the submission stay in their assigned E: folders.

We write SCMS database backups explicitly to `D:\SCMS_Local\sql\backups` once the SCMS2022 service identity has the required folder access. We move SQL Server files only through supported administrative procedures. We preserve Windows installations, Program Files, AppData and SQL Server system files. We never use blind copy or move commands on installed applications or active database files.
