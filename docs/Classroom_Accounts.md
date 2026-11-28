# Classroom accounts and startup

Use the private synthetic account sheet shipped with the Classroom archive. The separately supplied file is docs/credentials.md. The repository keeps the file outside Git. The nine accounts cover Administrator, Sales Consultant, Inventory Manager, Workshop Manager and Finance Officer.

1. Install the database and locked dependencies using the [database guide](database_setup.md) and [console setup](../09_Frontend/README.md#clone-verification-order). Provision the two restricted Windows identities and keep their runtime configuration private.
2. Start the runner first and the issuer second in their separate approved sessions. Verify that both startup messages name the same disposable database. Use the issuer's reported loopback URL. [Protected runtime instructions](../09_Frontend/PROTECTED-RUNTIME.md)
3. The final team-machine build used the DSS-enabled receipt-test environment on port 3380. If the synthetic accounts in that approved environment need synchronization, the authorized operator can run the script below from the extracted Classroom archive. The script checks the target and updates only the named synthetic accounts.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\sql\Sync-ReceiptDemoLogins.ps1 -Apply
~~~

For the demonstration, sign in privately and open the role home page. Use the retained evidence if the local service is unavailable. [Classroom launch](../09_Frontend/Classroom_Launch.md) · [Demo checklist](../12_Demo/Demo_Checklist.md)
