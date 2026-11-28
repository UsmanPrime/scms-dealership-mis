# Protected classroom runtime

[Provision the local Windows users and database first](Classroom_Launch.md). The machine's SQL administrator installs the database. The issuer and runner launch as their own standard Windows users and use integrated SQL authentication.

## Prepare the runtime

1. Use a new administrator-owned directory under a protected parent such as `C:\Program Files\SCMS Classroom`, outside OneDrive. Create it elevated. Check the parent and path for links or reparse points, and make sure standard users cannot delete children from the parent or change its ownership or permissions. Build dependencies in a separate reviewed administrator-controlled directory from the ZIP, using `npm ci` in `tools\bench`. Use the locked `mssql` and `msnodesqlv8` packages. Verify the x64 native addon and Node executable against their publisher releases. ODBC Driver 18 is installed at system level.
2. From a trusted MSYS2 x64 install, fully update in the MSYS shell with `pacman -Syu` as directed, then install `perl libxcrypt gcc-libs` using `pacman -S --needed perl libxcrypt gcc-libs`. Keep the Perl runtime and its DLLs from the same MSYS2 installation. The verified layout contains `perl.exe`, the versioned `msys-perl*.dll`, `msys-2.0.dll`, `msys-crypt-2.dll`, and `msys-gcc_s-seh-1.dll` from MSYS2's `usr\bin`. Check the matching Perl binary's dependencies with `ldd /usr/bin/perl.exe` in MSYS2 and include any additional non-system dependencies shown by that build. Place these files together under `perl\usr\bin` inside the protected runtime. The issuer uses this absolute sibling path and verifies bcrypt support on startup. [MSYS2 installer](https://www.msys2.org/docs/installer/) · [MSYS2 update procedure](https://www.msys2.org/docs/updating/) · [MSYS2 Perl package](https://packages.msys2.org/packages/perl)
3. Set the runtime owner to Administrators and check its DACL. On a newly created directory under the reviewed protected parent, the following example installs explicit rules and then removes inherited entries. Set the root rules before copying files so child directories inherit them. Use a new directory without explicit entries for other users.

   ```powershell
   $root = 'C:\Program Files\SCMS Classroom'
   $issuer = "$env:COMPUTERNAME\scms_class_issuer"
   $runner = "$env:COMPUTERNAME\scms_class_runner"
   icacls $root /setowner '*S-1-5-32-544'
   icacls $root /grant:r '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' "${issuer}:(OI)(CI)RX" "${runner}:(OI)(CI)RX"
   icacls $root /inheritance:r
   ```

4. After checking each command's exit status, copy `09_Frontend`, `tools\bench\node_modules` and the reviewed Perl files into the runtime, preserving the relative paths specified above. Use an approved absolute Node path such as `C:\Program Files\nodejs\node.exe`. Keep the private account sheet in a private administrator or demonstrator location outside the shared runtime.
5. As each real Windows account, verify read and execute access and that effective access, including group membership, prevents writing, creating, renaming, deleting, replacing files or changing ownership and ACLs. Check the runtime, the parent directories, the approved Node installation, ODBC DLL paths and module-resolution directories. Launch only after both identities pass. [SQL boundary checks](SECURITY-VERIFY.md#verify-the-real-identities)

## Start after access review

Open separate `powershell.exe -NoProfile` sessions as the local runner and issuer accounts. Use the same endpoint and fresh, private 32-byte random key in both shells. Supply the key as 64 hex characters through the secure prompt. Leave `SCMS_VERIFY_SESSION_SECONDS` unset for the normal two-hour session.

```powershell
Set-Location -LiteralPath 'C:\Program Files\SCMS Classroom'
$node = 'C:\Program Files\nodejs\node.exe'
Remove-Item Env:\NODE_OPTIONS,Env:\NODE_PATH,Env:\MSNODESQLV8_PREBUILD,Env:\SCMS_VERIFY_SESSION_SECONDS -ErrorAction SilentlyContinue
Get-ChildItem Env: -ErrorAction Stop | Where-Object Name -like 'npm_config_*' | Remove-Item
$env:Path = "$env:SystemRoot\System32;$env:SystemRoot"
$env:SCMS_SQL_SERVER = 'lpc:localhost\SCMS2022'
$env:SCMS_DATABASE = 'ScmsDB_Classroom'
$env:SCMS_WORKER_PORT = '3182'
$env:SCMS_PORT = '3380'
$secret = Read-Host 'Shared worker key in hex' -AsSecureString
$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
try { $env:SCMS_WORKER_KEY = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr); $secret.Dispose() }
```

In the runner session, run `& $node --no-global-search-paths .\09_Frontend\runner.js`. Wait for the runner identity and database in its output. In the issuer session, run `& $node --no-global-search-paths .\09_Frontend\server.js`. Confirm it prints the issuer identity, the same database and the expected loopback URL. Both processes verify their SQL login, database user and effective bridge grants before listening. Stop the issuer first, then the runner. Clear `Env:\SCMS_WORKER_KEY` in both shells after stopping. Keep administrator-only backups, if made, at a location chosen for this workstation.
