# Classroom launch and verification

Use the nine accounts in the private [classroom sign-in sheet](../docs/credentials.md). On the team machine the authorized receipt-test console is at http://127.0.0.1:3380/. The issuer and runner authenticate as separate restricted Windows users and connect to ScmsDB_ReceiptTest. The earlier academic console on port 3080 is a separate installation. Verify the target before signing in.

If the disposable classroom accounts need to be synchronized, the approved SQL operator can run this from the extracted submission root. The command targets the receipt-test database directly and changes only the named synthetic accounts. The passwords remain in the private classroom sheet.

~~~powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\sql\Sync-ReceiptDemoLogins.ps1 -Apply
~~~

If both isolated processes are already serving the site, open the URL. Otherwise start the runner first and then open the separate issuer window. Enter Windows passwords only at the local prompt. The commands below use the existing reviewed test runtime.

~~~text
runas /user:USMAN-PC\scms_web_runner_test "powershell.exe -NoProfile -NoExit -ExecutionPolicy Bypass -File D:\SCMS-ReceiptTestRuntime\Launch-ReceiptTest.ps1 -Process runner"
runas /user:USMAN-PC\scms_web_issuer_test "powershell.exe -NoProfile -NoExit -ExecutionPolicy Bypass -File D:\SCMS-GapReviewRuntime\Launch-GapReview.ps1 -Process issuer"
~~~

The separate 3380 issuer is configured with the new frontend sources and connects only to ScmsDB_ReceiptTest. Leave the previous two issuer installations unchanged. On another computer, prepare a separate reviewed runtime and adjust the machine-specific paths and existing Windows account names using the [protected runtime procedure](PROTECTED-RUNTIME.md).

All nine classroom sign-ins across five roles passed on the 3380 issuer. We verified the new workflows against the disposable SQL database. See [final acceptance](../10_Design_Rationale/Browser_Acceptance.md).
