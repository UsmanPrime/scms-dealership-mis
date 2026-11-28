# Install and launch the classroom console

Use a fresh Windows x64 workstation or VM with SQL Server 2022 Developer, Shared Memory enabled, ODBC Driver 18, Windows PowerShell 5.1 x64, and trusted Node.js 24 x64 with npm. The classroom installation uses the synthetic sample seed and a new `ScmsDB_Classroom` database. The browser listens on `http://127.0.0.1:3380/`; the restricted data runner uses local TLS on port 3182.

The saved [browser acceptance](../10_Design_Rationale/Browser_Acceptance.md) used the existing `ScmsDB_ReceiptTest` environment on ports 3380 and 3182. Earlier MIS figures were captured on `ScmsDB_WebVerify`. These were historical test installations. The fresh procedure requires no database backup, local paths or Windows accounts from either environment.

## Provision the fresh database

1. In elevated Windows PowerShell, create two local **standard** Windows users with distinct private Windows passwords. Keep them out of Administrators, other privileged groups and SQL roles. If your managed Windows policy prevents local users or administrator-controlled file permissions, use an authorized isolated Windows VM.

   ```powershell
   New-LocalUser -Name scms_class_issuer -Password (Read-Host 'Issuer Windows password' -AsSecureString)
   New-LocalUser -Name scms_class_runner -Password (Read-Host 'Runner Windows password' -AsSecureString)
   ```

2. From the extracted ZIP root, as a Windows-authenticated SQL administrator, run the installer. Use the same Shared Memory endpoint in both application sessions. For the default SQL instance use `lpc:localhost`. For a named instance replace `SCMS2022` with its name.

   ```powershell
   .\tools\sql\Install-Classroom.ps1 -Server 'lpc:localhost\SCMS2022' -Apply
   ```

   Enter a new strong master-key password through the secure prompt and keep it in the administrator's password store. The installer creates the database, local certificate and symmetric key, loads the synthetic data before enabling the operational triggers, then installs the views, indexes, web bridge and MIS definitions. It maps the two local Windows accounts and checks eight explicit bridge grants, five for the runner and three for the issuer. It refuses a pre-existing classroom database or classroom SQL login. If installation stops after creation, retain the error and have the administrator inspect the incomplete disposable installation before retrying.

3. Prepare the runtime and start both processes using the [protected runtime instructions](PROTECTED-RUNTIME.md). Keep the private login sheet from the ZIP available to the demonstrator. The web sign-ins are the synthetic accounts from the sample seed. Their passwords differ from the Windows account passwords and their use requires no synchronization on a clean installation.

4. Open the loopback console. Confirm an authorized classroom sign-in loads its role home, then sign out. Use the [live demonstration](../12_Demo/README.md) and [DSS walkthrough](../12_Demo/Demo_Script.md#decision-support-centre). The fresh seed and the historical acceptance dataset may display different counts.

The historical receipt-login repair and DSS rollback fixture are maintenance and evidence tools for the receipt-test dataset. The classroom install does not run them. [Classroom accounts](../docs/Classroom_Accounts.md) · [DSS evidence](../11_MIS_Reports/Decision_Support.md)
