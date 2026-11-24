# Protected Push 9 verification runtime

We use the existing Windows issuer and runner accounts and the existing `ScmsDB_WebVerify` clone. During Step 0, both restricted accounts could write to the E: checkout and the installed MSYS2 tree. The administrator approved `D:\SCMS-WebVerifyRuntime` for the reviewed copy. This dedicated directory keeps `D:\SCMS_Local` available for scratch data without changing its inherited permissions. Each setup step starts after the relevant Windows or SQL administrator approval.

## 1. Approve the files

Review the exact application and deployment sources. The candidate fingerprints are in `D:\SCMS_Local\temp\scms-push9-step1-candidate`. An administrator records the reviewed snapshot and approves a separate inventory built from trusted inputs. Use independently reviewed npm lock data and verified package content for the existing dependency tree. Verify the Windows addon against the pinned npm archive and the five Perl files against authenticated MSYS2 package content. Check host binary provenance and effective filesystem protection. Local fingerprints identify the candidate bytes.

Use the approved runtime file list for the copy. It includes the application, clone probes, the existing locked dependency tree with its Windows addon, and the five Perl files. Keep `docs\credentials.md` in the issuer-only portion. The finalization uses a standalone, vendor-signed Node 24.22.3 in `host\node.exe`. We reuse the registered ODBC Driver 18 and system SQLCMD. Keep the SQL migration and maintenance inputs separately reviewed.

## 2. Create the protected copy

1. On USMAN-PC, use an elevated administrator session. Check `D:\`, the final path and the reviewed source files for unexpected owners, links or reparse points. Start with a new runtime directory. Review the DACLs of the drive root, the host executables and their parents. The drive root must deny untrusted accounts delete-child, permission-change and ownership rights. Keep the shared directory ACLs intact.
2. Save the drive root's owner and DACL SDDL in a separate administrator-only folder. We saved this baseline and the published runtime descriptor under `SCMS-Push9-AclBackup` in the administrator's local profile. Treat any later change to the parent rights as a separate administrative decision.
3. Create the runtime with inheritance from the parent disabled. Set the owner to Administrators and give Administrators and SYSTEM full control. Copy reviewed bytes into the private directory using destination permissions. Compare the complete copied file set and SHA-256 values against the administrator-approved inventory. Reject extras and links. Keep the trusted Perl files together at `perl\usr\bin`.
4. Grant the two named accounts inherited Read & Execute on shared runtime files. Protect `docs` separately and allow only the issuer, Administrators and SYSTEM to read the classroom fixture. Keep any issuer-only configuration there or in an equally protected external location. Supply the shared TLS key separately to the two process launches. Keep it out of the source and runtime files.
5. Verify effective access using each real Windows token, including inherited group rights and elevated privileges. Check file and directory owners, parent delete-child rights, and effective write, create, delete, rename, replacement, DACL and ownership rights. Check every staged path and the relevant ancestors of Node, ODBC Driver 18 and the runtime. Check that package and DLL resolution reaches protected paths, including any ancestor `node_modules` and the launch directory. Both accounts must be able to read and execute their required files. Only the issuer may read the classroom fixture. Stop on a difference before either process starts.

## 3. Start after access review

Open separate Windows PowerShell sessions with the existing restricted accounts and confirm their identities using the [SQL identity checks](SECURITY-VERIFY.md#verify-the-real-identities-before-installing-the-corrected-bridge). Use `-NoProfile` and set the current directory to the protected runtime. Clear inherited Node preload, loader and module variables, including `NODE_OPTIONS`, `NODE_PATH`, `MSNODESQLV8_PREBUILD` and npm platform and architecture overrides. Use a Windows system-only process PATH and the absolute Node path. Confirm the default ports are free. Run Node with `--no-global-search-paths`.

Use a fresh random 32-byte shared key, encoded as 64 hex characters, for both sessions. Enter it through a secure prompt in each session. The launch and bridge check inherit it from the shell. Remove it from each shell when its commands finish.

```powershell
Set-Location -LiteralPath 'D:\SCMS-WebVerifyRuntime'
$node = 'D:\SCMS-WebVerifyRuntime\host\node.exe'
$secret = Read-Host 'Shared verification key' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
try { $env:SCMS_WORKER_KEY = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); $secret.Dispose() }
```

In the runner window, run `& $node --no-global-search-paths .\09_Frontend\runner.js`. In the issuer window, run `& $node --no-global-search-paths .\09_Frontend\server.js`. Confirm the respective login and clone in the startup output. In each window, clear the key with `Remove-Item Env:\SCMS_WORKER_KEY` after the commands finish. The [console guide](README.md#approved-clone-verification-order) gives the order for the SQL, capability and workflow checks.

Leave `SCMS_VERIFY_SESSION_SECONDS` unset for the normal console. For an approved expiry check, a separate issuer on port 3081 accepts an explicit lifetime between 5 and 30 seconds while using the same protected runner. Stop that listener when the check finishes. Stop the normal console in the issuer window first, then stop the runner. If they run under the verification supervisor, stopping the supervised issuer triggers cleanup of the runner.

## 4. Roll back with administrator approval

Stop both processes and clear the shared key. Compare the drive root to the recorded SDDL. With the runtime offline, revoke the two restricted read and execute grants on the runtime and its private subtree. Check the resolved path and retire the resulting administrator-only copy. Verify that the old runtime path is absent and that the drive root still matches the saved descriptor. The dedicated deployment required no parent ACL change. Keep the ACL backup and review evidence outside the runtime. SQL changes have their own approval and rollback.

For a failed targeted replacement, keep the runtime's existing DACL. Check the current files against `deployed-changes.csv` and the saved copies against `rollback-hashes.csv` in `SCMS-Push9-AclBackup\final-r3`. Restore the reviewed previous files under the same protected parent. Archive only the newly added files listed in the deployment record. Review any digest mismatch before restarting. With clone deployment approval, use the saved `usp_WebRead.sql` and `usp_WebDispatch.sql` definitions to restore those modules on `ScmsDB_WebVerify`. The previous dispatcher has no path to the added private helper. Recheck the seven public grants and use the protected startup procedure. The ACL rehearsal exercised descriptor restoration only on the disposable fixture.
