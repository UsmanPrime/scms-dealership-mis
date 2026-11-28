# SCMS dealership console

The Windows issuer serves the loopback browser and JSON API. A separate Windows runner executes SQL under restricted permissions. Both processes check the configured database and their mapped security identities.

## Classroom setup

For a fresh workstation, follow [Classroom installation and launch](Classroom_Launch.md) and the [protected runtime instructions](PROTECTED-RUNTIME.md). The newly seeded database is `ScmsDB_Classroom` and the normal console port is 3380. The [recorded verification](SECURITY-VERIFY.md) and historical probe scripts describe the earlier clone. The acceptance evidence identifies the configuration used for each capture.

## Demo accounts and workflows

Use the nine classroom accounts from the separately supplied private credentials sheet.

- Administrator. `demo.admin`
- Sales. `demo.sales`, `demo.sales.training`, `demo.sales.lahore`, `demo.sales.rawalpindi`
- Inventory. `demo.inventory`
- Workshop. `demo.workshop`, `demo.workshop.peshawar`
- Finance. `demo.finance`

| Role | Main screens and operations |
| --- | --- |
| Administrator | Sales summary, branch and employee registers, staff account status, audit history, inquiry assignment and approval decisions. |
| Sales Consultant | Available vehicles, scoped lead and booking lists, own sales, test drives, booking, and transfer and discount requests. |
| Inventory Manager | Vehicle and part stock, movement history, reorder alerts, vehicle transfers, paired parts transfers and parts orders. |
| Workshop Manager | Branch-scoped jobs and bays, warranty expiry, job opening, part issues and overdue escalation. Use `demo.workshop.peshawar` for the seeded board. The other workshop account belongs to a branch with an empty job board. |
| Finance Officer | Monthly ledger, sales summary, invoice lines, advance and lease payments, expenses, refund requests and financial approvals. |

For a lifecycle demonstration, create an inquiry for a demo customer with an existing verified identity. Assign a consultant from the Administrator console and mark the inquiry contacted. Schedule, start and complete a test drive with a matching vehicle. Book it at the displayed offer price. The assigned consultant can request an above-limit discount for Administrator review. Finance records the advance, checks the part-paid invoice, then records the exact outstanding settlement. Open the invoice to see its line amounts. Deliver the vehicle after settlement and use the returned customer vehicle ID to open a service job and issue a part.

To demonstrate a vehicle transfer, let Inventory request it and let Administrator approve it. Dispatch and receive it with the correct branch roles or with Administrator. Parts transfers post a paired movement through the stock trigger. Inventory drafts a one-line parts order and submits the request. Finance can then approve it. Parts issued to an active job go through the existing issue procedure. The parts, vehicle and workshop tables refresh about every eight seconds while visible. Sales, ledger, stock and status charts filter the current data when a bar is selected.

## Receive procurement stock

In **Inventory**, open **Procurement orders** and filter by the branch or the Ordered status. Each line shows the ordered, received and outstanding quantities. Administrator and the receiving branch's Inventory Manager can open the receipt action on an eligible line. Finance can inspect orders and make approval decisions. Approving a procurement request executes it and moves the order to Ordered.

- For parts or accessories, select **Receive stock** and enter the quantity delivered for that line. Use a fresh line view after every receipt.
- For an existing vehicle order, select **Receive vehicle** and enter the chassis or VIN, engine number, colour and model year for one unit. The variant and cost come from the order line. The vehicle appears in branch vehicle stock after receipt.
- Partial receipts leave the order Ordered. After the last outstanding line is filled, the order is Received and its receipt actions disappear. Inspect purchases in **Stock movements** and the completed posting in the Finance ledger. If a quantity changed while the drawer was open, close it and refresh before recording a new delivery.

Deploy the numbered core procedures with the reviewed trigger bundle before deploying the web bridge in an approved environment. The bridge uses its existing restricted entry points. See the [procurement walkthrough](../12_Demo/Procurement_Receiving.md) and [transaction notes](../05_Transactions/Procurement_Receiving.md). We validated receipt behavior with the separate restricted issuer and runner on a disposable SQL Server 2022 database. See the [receipt evidence](../05_Transactions/Procurement_Receiving_Evidence.md).

## Reports and decision support

The fresh installation deploys the guarded bridge and MIS definitions. The bridge installs both DSS procedures. [MIS reports](../11_MIS_Reports/README.md) · [DSS design and evidence](../11_MIS_Reports/Decision_Support.md) · [Architecture](../docs/Architecture_and_Workflows.md)

To edit a branch display name or an employee's first and last names, select the row in the relevant register. Choose the matching edit in **New operation**, confirm the record ID, and save. **Audit history** records the changed ID and signed-in Administrator. Staff accounts remain an inspection screen.
