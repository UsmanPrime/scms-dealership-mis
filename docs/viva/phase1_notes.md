# Phase 1 viva notes: the conceptual model

Read this first, then docs/design/conceptual_model.md when you want the detail.

## The model in one page

We split the system into five subject areas. Each one maps to one page of the ERD.

**Organisation and Security.** A Branch is a showroom or a warehouse in a city. Every Employee works at one branch. A SalesConsultant is a subclass of Employee with extra facts: specialization, availability status, discount limit and how many leads they can hold. An Employee may have zero or many AppUser accounts. A person who needs two roles uses two accounts linked to the same Employee. Each account belongs to exactly one Employee and has exactly one Role. A Role is granted many fine grained Permissions such as booking.create or vehicle.cost.read.

**Sales and CRM.** A Customer places Inquiries. Each inquiry names a preferred branch, a type (test drive, purchase, trade in, service), a channel and usually a car variant. We store a lead score and a Hot, Warm or Cold priority on the inquiry. ConsultantAssignment records which consultant handled which lead and how it ended. An inquiry can lead to TestDrives, TradeInValuations and a Booking. A Booking reserves exactly one Vehicle. When the booking is fully paid the car is Sold, and a Delivery row hands it over.

**Vehicles and Inventory.** The catalogue is Make, VehicleModel, Variant (for example Toyota, Corolla, Altis Grande 1.8 CVT). A Vehicle is one physical car with a unique chassis number, a status and a current branch. Used and trade in cars have an extra UsedVehicleDetail row. Parts and accessories are InventoryItems counted by quantity. The quantity per branch is the STOCKS relationship (it becomes the BranchStock table), and every change to it is a StockMovement row. Low stock raises a SystemAlert.

**Workshop.** A Branch may house one Workshop. A Workshop has numbered ServiceBays. A ServiceJob is a job card for a CustomerVehicle. It sits in a bay or waits in a queue, and it USES parts.

**Finance, Approvals and Audit.** An Invoice bills either one booking or one service job. Payments settle invoices. Every payment, expense and procurement posts one row to FinancialTransaction, our ledger, which is never edited. BranchBudget sets monthly limits. Critical actions (big discounts, vehicle transfers, refunds, large purchase orders) start as a Pending ApprovalRequest, and every step is an ApprovalAction row. AuditLog records every data change with the logged in user. TransactionLog records the outcome of every procedure.

**How the rules are enforced.** Rules about one row are CHECK constraints. Uniqueness rules are UNIQUE constraints or filtered unique indexes (for example one active booking per car). Rules that look at other tables and must hold for every client are triggers (no booking of a Reserved car, no negative stock, ledger is append only). Rules that need the logged in user or a choice between rows are stored procedures (auto assignment of consultants, picking a workshop bay, approvals).

**Nullable uniqueness.** A branch manager, workshop manager, transfer cost or procurement approval request follows its documented 1:1 rule. The nullable foreign key is unique only when it has a value. In Phase 3 we enforce this with a filtered unique index using WHERE column IS NOT NULL, so many rows may still have NULL. AppUser.employee_id has no uniqueness rule because an employee can have several accounts.

**Numbers to remember.** 46 entity types (24 shown on the overview page), 50 tables after mapping, 111 relationships, 43 business rules, 9 status machines, 5 roles.

## Ten likely viva questions

**1. Which weak entity do you have and why is it weak?**
ServiceBay. A bay number like 3 means nothing on its own: every workshop has a bay 3. Its key is the owner's key plus the partial key, (workshop_id, bay_no), and it is linked to Workshop by the identifying relationship HAS_BAY (double diamond). InvoiceLine and ProcurementOrderLine are weak in the same way, with line_no as the partial key.

**2. Explain your specializations.**
Employee to SalesConsultant: disjoint and partial, defined on job_title. Most employees are not consultants. Vehicle to UsedVehicleDetail: partial, defined on condition, because new cars have no mileage or inspection grade. InventoryItem to Part and Accessory: disjoint and total, defined on item_type, because every stocked item is exactly one of the two. Disjoint means an instance can be in at most one subclass; total means every superclass instance must be in some subclass.

**3. What does (min,max) mean, and how is it different from 1:N?**
(min,max) next to an entity says in how many relationship instances one entity instance takes part, at least and at most. Booking (1,1) RESERVES Vehicle (0,N) reads: every booking reserves exactly one vehicle, and a vehicle can be reserved by zero or many bookings over its life. A min of 0 means partial participation and a min of 1 means total participation. The ratio 1:N only gives the maximums; (min,max) also gives the minimums.

**4. Why do you have a FinancialTransaction ledger when you already have Payment?**
Payment only covers money from customers. Expenses, procurement, transport and commissions have no payment. The ledger puts every money event in one table with a category (Sale, Expense, Procurement, Refund), so budgets, financial summaries and the audit trail read one place. It is append only: a mistake is fixed by a reversing row, never by an update.

**5. Why surrogate keys instead of chassis number or CNIC?**
The chassis number is a 17 character string and would make every foreign key and index wide. CNIC is sensitive and is often not known when the inquiry arrives. Codes like branch_code can be renamed. A small integer key is stable and fast. We still keep every natural key UNIQUE, so duplicates are impossible. StatusTransition is our one natural key table, because nothing references it and the trigger searches by those values.

**6. lead_score is derived. Why do you store it?**
The lead queue is filtered and sorted by priority all day. Computing the score for 300,000 inquiries on every read would be slow and could not use an index. We store it at insert and refresh it every hour, because the recency part changes with time. This is a read over write trade off.

**7. How do you stop two people booking the same car at the same time?**
Three layers. usp_BookVehicle locks the vehicle row WITH (UPDLOCK, HOLDLOCK), so the second session waits. trg_Booking_BlockDoubleSale rejects a booking for a car that is not Available. The filtered unique index on Booking(vehicle_id) for Pending and Confirmed bookings is the last line of defence, even for a direct insert in SSMS.

**8. Why is the no negative stock rule in a trigger and also a CHECK?**
The triggers on StockMovement and ServiceJobPart are where the change starts, so they can give a clear message with the item, branch, available and requested quantities. The CHECK on BranchStock is a safety net for any write that bypasses them. A trigger on BranchStock itself would not work, because the CHECK on that table fails before any AFTER trigger on it can run.

**9. Why can a CHECK not stop someone approving their own request?**
A CHECK only sees the row being written. The requester is stored in ApprovalRequest, a different table. So trg_ApprovalAction_NoSelfApproval joins the new ApprovalAction rows to ApprovalRequest and throws an error if the same user requested and decided. usp_DecideApproval checks first so the user gets a friendly message.

**10. Why encrypt CNIC and also store a hash?**
Encryption (AES_256 with a symmetric key) lets authorised roles read the CNIC back. But we cannot search or enforce uniqueness on ciphertext, because encrypting the same value twice gives different bytes. The SHA2_256 hash is the same every time, so we can find a customer by CNIC and put a UNIQUE constraint on it without decrypting anything. Passwords are different: they are only hashed with bcrypt and never decrypted.
