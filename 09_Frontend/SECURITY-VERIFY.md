# SQL identities and bridge verification

For a clean deployment use the [classroom installer](Classroom_Launch.md) with two standard local Windows accounts. The SQL database users retain the names `scms_web_issuer_test` and `scms_web_runner_test`; Windows logins for a classroom install use the current computer name and the `scms_class_issuer` and `scms_class_runner` accounts. The setup needs no database backup or credentials from the development workstation.

## Verify the real identities

Provisioning must use the actual local account identities. After setup, in each session run `whoami`, then connect with Windows authentication to the configured classroom database and inspect the effective SQL identity. Substitute the same Shared Memory endpoint used by the installer.

```powershell
sqlcmd -S 'lpc:localhost\SCMS2022' -d ScmsDB_Classroom -E -C -b -Q "SELECT ORIGINAL_LOGIN(), USER_NAME(), DB_NAME(), IS_SRVROLEMEMBER('sysadmin'), IS_MEMBER('db_owner'), IS_MEMBER('db_securityadmin'), HAS_DBACCESS('ScmsDB');"
```

The login and database user must match the intended process. The three elevated memberships must be zero. The protected `ScmsDB` must be inaccessible or absent. Neither process may have control permissions or direct reads of `dbo.AppUser`. The issuer has three explicit EXECUTE grants for identity, capability issuance and authentication audit. The runner has five for the fixed role entry points. Application startup checks every one of these expected permissions under the real process identity. The SQL role modules use separate users without Windows logins and authorize the actor and exact payload when redeeming the capability.

The original restricted-runner and capability probes were recorded on the verification clone. The historical verifier scripts, for example [verify-runner.sql](verify-runner.sql), remain pinned to that original review context. The saved [runner transcript](RUNNER-EVIDENCE.txt) and [browser acceptance](../10_Design_Rationale/Browser_Acceptance.md) describe the recorded environments. Use the [protected launch](PROTECTED-RUNTIME.md#start-after-access-review) on a fresh installation.

The current sources define 31 core procedures, 22 bridge procedures and one MIS procedure. These are source counts. The eight explicit EXECUTE grants are for the Windows-mapped issuer and runner users.
