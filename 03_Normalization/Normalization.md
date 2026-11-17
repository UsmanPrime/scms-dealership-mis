# Normalization of SCMS business records

We normalize business forms, not isolated column lists. We use small projections of the implemented tables so that each dependency is visible. The complete physical definitions remain in 02_Schema/Relational_Schema.md and its companion PDF. We use the corrected conceptual model. The course chapters and normalization slides were not available locally, so we could not cite their page numbers.

A functional dependency X -> Y means that equal X values require equal Y values in every legal state. A candidate key is a minimal determinant of every attribute. A relation is in 2NF when every nonprime attribute depends on each whole candidate key, with no partial dependency. In 3NF, every nontrivial FD has a superkey determinant or a prime dependent attribute. BCNF requires every nontrivial FD determinant to be a superkey. We test declared dependencies, not accidental patterns in two sample rows.

Our examples use identifiers C1, V1 and B1 for readability. The implemented columns use the integer or bigint keys in the dictionary. Sample phones are readable stand-ins for the encrypted number plus its deterministic hash. Encryption does not create a useful equality dependency on ciphertext. NULL-sensitive unique rules are conditional constraints, not unconditional classical candidate keys. Claims about alternate CNIC keys apply to the subset with a known non-NULL hash.

## 1. Customer Registration Form

### UNF

| Customer | CNIC hash | Name | City | Phones (number, type, primary) |
|---|---|---|---|---|
| C1 | H1 | Hamza Siddiqui | Rawalpindi | (0300-1234567, Mobile, 1); (051-1234567, Home, 0) |
| C2 | H2 | Ayesha Khan | Lahore | (0301-7654321, Mobile, 1) |

We cannot search or enforce one primary phone reliably inside a list-valued cell. Removing a phone would require rewriting a larger text value.

### 1NF

We flatten the repeated phones into Registration(C, H, Name, City, P, Type, Primary). P represents phone_hash in the implementation. The candidate key is (C,P). For known distinct CNICs, (H,P) is also a key.

| C | H | Name | City | P | Type | Primary |
|---|---|---|---|---|---|---|
| C1 | H1 | Hamza Siddiqui | Rawalpindi | P1 | Mobile | 1 |
| C1 | H1 | Hamza Siddiqui | Rawalpindi | P2 | Home | 0 |
| C2 | H2 | Ayesha Khan | Lahore | P3 | Mobile | 1 |

FDs: C -> H,Name,City; H -> C on known CNICs; (C,P) -> Type,Primary. Each presented value is atomic; the physical name has separate first_name and last_name columns.

### 2NF

C -> Name,City is a genuine partial dependency on (C,P). We split Customer(C,H,Name,City) and CustomerPhone(C,P,Type,Primary).

| C | H | Name | City |
|---|---|---|---|
| C1 | H1 | Hamza Siddiqui | Rawalpindi |
| C2 | H2 | Ayesha Khan | Lahore |

| C | P | Type | Primary |
|---|---|---|---|
| C1 | P1 | Mobile | 1 |
| C1 | P2 | Home | 0 |
| C2 | P3 | Mobile | 1 |

We can insert a customer without inventing a phone. Updating a city changes one row. Deleting the last phone no longer deletes the customer. The common attribute C determines Customer, so the binary split is lossless. The FDs remain enforceable in their respective relations; H -> C remains a conditional uniqueness rule in Customer.

### 3NF and BCNF

No City -> Name or Name -> C rule exists. Customer is BCNF under C as its unconditional key and the conditional alternate H key. CustomerPhone is BCNF under (C,P). Type and Primary do not determine a customer or a phone. The filtered primary-phone uniqueness is additional conditional enforcement, not a reason to discard the composite PK. No further 3NF decomposition is justified.

## 2. Inquiry and consultant assignment register

### UNF

| Inquiry | Customer | Preferred branch | Assignment history |
|---|---|---|---|
| I1 | C1, Hamza | Islamabad | (A1, E1, Usman, 17 Nov 09:00); (A2, E2, Alishba, 17 Nov 11:00) |

The repeated history prevents individual assignment keys and obscures reassignment. We do not assume one consultant per inquiry over its entire life.

### 1NF and 2NF

| A | I | C | CustomerName | Branch | E | EmployeeName | AssignedAt |
|---|---|---|---|---|---|---|---|
| A1 | I1 | C1 | Hamza | Islamabad | E1 | Usman | 09:00 |
| A2 | I1 | C1 | Hamza | Islamabad | E2 | Alishba | 11:00 |

The candidate keys are A and (I,E,AssignedAt). The form's FDs are A -> I,E,AssignedAt; (I,E,AssignedAt) -> A; I -> C,Branch; C -> CustomerName; E -> EmployeeName. Although A is a single-attribute key, I -> C,Branch and E -> EmployeeName are partial dependencies on the alternate composite candidate key. The form therefore fails 2NF. We first separate Inquiry(I,C,CustomerName,Branch) and Employee(E,EmployeeName), leaving Assignment(A,I,E,AssignedAt). We then remove C -> CustomerName from the inquiry projection in 3NF. We do not impose uniqueness of consultant_id or lifetime uniqueness of inquiry_id.

| I | C | CustomerName | Branch |
|---|---|---|---|
| I1 | C1 | Hamza | Islamabad |

The other 2NF projections are Assignment(A1,I1,E1,09:00), Assignment(A2,I1,E2,11:00), Employee(E1,Usman) and Employee(E2,Alishba). CustomerName is still transitively dependent in the displayed Inquiry row.

### 3NF

We obtain ConsultantAssignment(A,I,E,AssignedAt), Inquiry(I,C,Branch), Customer(C,CustomerName) and Employee(E,EmployeeName).

| A | I | E | AssignedAt |
|---|---|---|---|
| A1 | I1 | E1 | 09:00 |
| A2 | I1 | E2 | 11:00 |

| I | C | Branch |
|---|---|---|
| I1 | C1 | Islamabad |

| E | EmployeeName |
|---|---|
| E1 | Usman |
| E2 | Alishba |

The Customer projection is C1, Hamza. Each decomposition joins on the key of the extracted parent. It is lossless, and each listed FD is preserved. We can insert an employee before assigning a lead, update a customer's name once, and delete a completed assignment without losing the inquiry. In the physical model E references SalesConsultant.employee_id, which in turn references Employee.employee_id. We never add an employee_name column to SalesConsultant.

### BCNF

The projection determinants A, I, C and E are keys of their respective relations. The documented assignment natural triple also determines the assignment row, so it is a superkey. The one-open-assignment filter is a temporal subset rule, not an FD inquiry_id -> consultant_id over the history. For stored Inquiry scores, the derived/cache dependencies discussed in section 8 qualify the normal-form claim.

## 3. Vehicle catalogue and booking vehicle selection form

### UNF

| Branch stock selection | Vehicles |
|---|---|
| Islamabad Blue Area | (V1, VIN1, Corolla Grande, Toyota, 7500000); (V2, VIN2, Corolla Grande, Toyota, 7500000) |

### 1NF

| V | Chassis | Variant | VariantName | Model | ModelName | Make | MakeName | Price |
|---|---|---|---|---|---|---|---|---|
| V1 | VIN1 | Q1 | Grande | M1 | Corolla | K1 | Toyota | 7500000 |
| V2 | VIN2 | Q1 | Grande | M1 | Corolla | K1 | Toyota | 7500000 |

FDs: V -> Chassis,Variant; Chassis -> V; Variant -> VariantName,Model,Price; Model -> ModelName,Make; Make -> MakeName. V and Chassis are candidate keys. We do not claim model_name alone or variant_name alone is unique.

### 2NF and 3NF

The displayed candidate keys are single attributes, so there is no partial dependency. Transitive dependencies repeat catalogue facts in every car. We split Vehicle(V,Chassis,Variant), Variant(Variant,VariantName,Model,Price), VehicleModel(Model,ModelName,Make), and Make(Make,MakeName).

| V | Chassis | Variant |
|---|---|---|
| V1 | VIN1 | Q1 |
| V2 | VIN2 | Q1 |

| Variant | VariantName | Model | Price |
|---|---|---|---|
| Q1 | Grande | M1 | 7500000 |

| Model | ModelName | Make |
|---|---|---|
| M1 | Corolla | K1 |

| Make | MakeName |
|---|---|
| K1 | Toyota |

Each extracted key determines its parent row, so successive binary joins are lossless. All listed FDs are preserved. A price update changes one variant row; we can announce a variant before receiving a car; deleting V2 does not delete Toyota or Corolla.

### BCNF

Within these projections each listed determinant is a key. In the full model, Make.name and Vehicle.chassis_no/engine_no are additional keys. (make_id,model_name) is an alternate key of VehicleModel, and (model_id,variant_name) is an alternate key of Variant. They are superkeys, not violations. Vehicle purchase_cost and asking_price describe a physical vehicle; they are not determined by Variant. The catalogue price is a current price, not the historical price agreed in a Booking.

## 4. Vehicle Booking Form and Vehicle Sale and Payment Form

### UNF

| Booking | Customer | Vehicle | Agreed PKR | Invoice | Payments |
|---|---|---|---|---|---|
| B1 | C1, Hamza | V1, VIN1 | 7500000 | N1 | (P1,R1,1000000); (P2,R2,6500000) |

### 1NF

| P | Receipt | Invoice | Booking | Inquiry | Customer | Vehicle | Chassis | Agreed | Amount |
|---|---|---|---|---|---|---|---|---|---|
| P1 | R1 | N1 | B1 | I1 | C1 | V1 | VIN1 | 7500000 | 1000000 |
| P2 | R2 | N1 | B1 | I1 | C1 | V1 | VIN1 | 7500000 | 6500000 |

FDs: P -> Receipt,Invoice,Amount; Receipt -> P; Invoice -> Booking for the booking-invoice subset; Booking -> Inquiry,Vehicle,Agreed; Inquiry -> Customer; Vehicle -> Chassis. Candidate keys are P and Receipt. Amount does not determine a payment. A booking can have many payments.

### 2NF and 3NF

Both displayed candidate keys have one attribute, so 2NF already holds. We remove transitive dependencies into Payment(P,Receipt,Invoice,Amount), Invoice(Invoice,Booking), Booking(Booking,Inquiry,Vehicle,Agreed), Inquiry(Inquiry,Customer), and Vehicle(Vehicle,Chassis).

| P | Receipt | Invoice | Amount |
|---|---|---|---|
| P1 | R1 | N1 | 1000000 |
| P2 | R2 | N1 | 6500000 |

| Invoice | Booking |
|---|---|
| N1 | B1 |

| Booking | Inquiry | Vehicle | Agreed |
|---|---|---|---|
| B1 | I1 | V1 | 7500000 |

The other projections are Inquiry(I1,C1) and Vehicle(V1,VIN1). Each common parent identifier determines the removed facts, proving lossless joins. All displayed FDs are preserved. We can insert a booking before receiving payment, correct vehicle facts once, and delete a mistaken payment without losing the booking.

### BCNF

Payment payment_id and receipt_no are keys; Invoice invoice_id and invoice_no are keys. Booking booking_id and booking_no are keys. On the non-NULL booking-invoice subset, booking_id is also an Invoice alternate key. Service invoices instead identify a ServiceJob. We do not infer a global FD NULL -> invoice_id from a filtered unique index. Booking.inquiry_id is not unique because a cancelled inquiry can book again. Shared customer_id is deliberately absent from Booking because inquiry_id already determines the customer. Invoice totals are stored aggregate caches, addressed separately below.

## 5. Workshop Job Card

### UNF

| Job | Vehicle | Workshop | Parts |
|---|---|---|---|
| J1 | CV1, LEA-1234 | W1, Lahore | (T1, OilFilter, 2, 1200); (T2, BrakePad, 1, 8000) |

### 1NF

| J | CV | Registration | W | WorkshopName | T | PartName | Issued | Price |
|---|---|---|---|---|---|---|---|---|
| J1 | CV1 | LEA-1234 | W1 | Lahore | T1 | OilFilter | 2 | 1200 |
| J1 | CV1 | LEA-1234 | W1 | Lahore | T2 | BrakePad | 1 | 8000 |

Candidate key: (J,T). FDs: J -> CV,W; CV -> Registration in this example's registered-vehicle subset; W -> WorkshopName; T -> PartName; (J,T) -> Issued,Price. The job-specific price is a historical charge and need not equal the current item catalogue price.

### 2NF

J -> CV,W and T -> PartName are partial dependencies. We obtain JobHeader(J,CV,Registration,W,WorkshopName), PartDescription(T,PartName) and JobPart(J,T,Issued,Price).

| J | T | Issued | Price |
|---|---|---|---|
| J1 | T1 | 2 | 1200 |
| J1 | T2 | 1 | 8000 |

The header projection is J1,CV1,LEA-1234,W1,Lahore. The part projections are T1,OilFilter and T2,BrakePad. Joining on J and T is lossless because each is a key of the extracted parent. These dependencies are preserved. We can register a part before using it, edit its name once, and delete a job part without deleting the job.

### 3NF

CV -> Registration and W -> WorkshopName are transitive dependencies in JobHeader. We split ServiceJob(J,CV,W), CustomerVehicle(CV,Registration), Workshop(W,WorkshopName) and retain ServiceJobPart(J,T,Issued,Price). PartName is stored on InventoryItem, with Part(T) sharing the item key; PartDescription is a teaching projection of that join, not an extra implemented table.

| J | CV | W |
|---|---|---|
| J1 | CV1 | W1 |

| CV | Registration |
|---|---|
| CV1 | LEA-1234 |

| W | WorkshopName |
|---|---|
| W1 | Lahore |

Each shared identifier determines the extracted parent, so the joins are lossless and preserve the displayed FDs. Deleting the last job no longer removes workshop information. The customer vehicle can exist before its next job.

### BCNF

Under these FDs, determinants J, CV, W, T and (J,T) are keys of their respective final projections. We do not assert W -> bay_no or bay_no -> W. ServiceBay is keyed by (workshop_id,bay_no), and ServiceJob references that whole pair when a bay is assigned. ServiceJobPart quantities depend on the full (service_job_id,item_id) pair. Extra stored bay_status is a controlled operational state/cache and requires maintenance.

## 6. Branch Stock Sheet

### UNF and 1NF

| Branch | Items |
|---|---|
| ISB | (T1, OilFilter, 8, reorder 3); (T2, BrakePad, 4, reorder 2) |
| LHR | (T1, OilFilter, 20, reorder 5) |

The atomic sheet is Stock(B,BranchName,T,ItemName,Qty,Reorder).

| B | BranchName | T | ItemName | Qty | Reorder |
|---|---|---|---|---|---|
| B1 | Islamabad | T1 | OilFilter | 8 | 3 |
| B1 | Islamabad | T2 | BrakePad | 4 | 2 |
| B2 | Lahore | T1 | OilFilter | 20 | 5 |

Candidate key: (B,T). FDs: B -> BranchName; T -> ItemName; (B,T) -> Qty,Reorder. Reorder is branch-specific, so T -> Reorder is false. Quantities also belong to the pair.

### 2NF

Both descriptive names depend on only part of the key. We obtain Branch(B,BranchName), InventoryItem(T,ItemName) and BranchStock(B,T,Qty,Reorder).

| B | BranchName |
|---|---|
| B1 | Islamabad |
| B2 | Lahore |

| T | ItemName |
|---|---|
| T1 | OilFilter |
| T2 | BrakePad |

| B | T | Qty | Reorder |
|---|---|---|---|
| B1 | T1 | 8 | 3 |
| B1 | T2 | 4 | 2 |
| B2 | T1 | 20 | 5 |

Each shared B or T is a key of the extracted relation. The decomposition is lossless and dependency preserving. We can add an item without stock, rename it once, and delete one branch's stock without deleting the catalogue item.

### 3NF and BCNF

There is no further transitive dependency in these projections. All determinants are keys. The full BranchStock PK is (branch_id,item_id); qty_reserved and last_movement_at also describe that pair. qty_available is derived and not stored. The current balance can be recomputed from movement events, but this is an interrelation aggregate invariant rather than a nonkey FD between BranchStock attributes.

## 7. Separate teaching example: 3NF but not BCNF

This example is not an SCMS table and introduces no SCMS business rule. Let R(Student,Course,Tutor) have exactly these FDs: (Student,Course) -> Tutor; Tutor -> Course. A tutor teaches exactly one course, while a course may have several tutors. A student takes a course with only one tutor.

| Student | Course | Tutor |
|---|---|---|
| S1 | Database | T1 |
| S2 | Database | T1 |
| S1 | Networks | T2 |

The candidate keys are (Student,Course) and (Student,Tutor). Their closures contain all attributes, and removing either component loses that property. Every attribute is prime, so R is in 3NF. Tutor -> Course violates BCNF because Tutor does not determine Student and therefore is not a superkey.

We decompose into TutorCourse(Tutor,Course) and StudentTutor(Student,Tutor).

| Tutor | Course |
|---|---|
| T1 | Database |
| T2 | Networks |

| Student | Tutor |
|---|---|
| S1 | T1 |
| S2 | T1 |
| S1 | T2 |

The intersection is Tutor and Tutor -> TutorCourse, so the join is lossless. Tutor -> Course is preserved. (Student,Course) -> Tutor is not preserved by separate local constraints. For example, adding TutorCourse(T3,Database) and StudentTutor(S1,T3) passes local keys but gives S1 two tutors for Database after joining.

BCNF removes repeated Tutor/Course facts. It lets us insert a tutor before an enrolment, change a tutor's course once, and delete the last enrolment without losing the tutor's course. However, a course change can still need business validation against the student's other enrolments. Keeping the original 3NF relation is defensible when enforcing one tutor per student/course locally matters more than eliminating repeated course facts. We would then validate Tutor -> Course as well. We do not retain an invented 3NF-only table inside SCMS to satisfy this teaching requirement.

## 8. Historical facts and deliberate storage

Booking.agreed_price and list_price_at_booking are historical facts. A current Variant.list_price does not determine either past agreement. ServiceJobPart.unit_price and InvoiceLine.unit_price also preserve transaction-time values. Their dependencies have the event or event-line key as determinant. Storing them is not automatically a 3NF violation.

Inquiry.lead_score and priority are stored derived values. The score depends on inquiry type, channel, financing, budget fit and a time-dependent recency factor. In particular the deterministic priority band depends on lead_score. lead_score -> priority is a nonkey dependency, so the full stored Inquiry row is deliberately not claimed to be BCNF or strict 3NF under that FD. Hourly recomputation improves indexed lead-queue reads at the cost of refresh writes and temporary staleness. score_updated_at records the refresh time. Budget fit also depends on a joined variant price, so score freshness is a cross-table maintenance concern.

Invoice.total_amount is a stored aggregate maintained from lines and tax. Its aggregate invariant is across relations, not a direct nonkey FD among a single invoice row's ordinary attributes. Storing it makes payment checks cheap and requires atomic maintenance. ServiceBay.bay_status includes OutOfService, which cannot be computed from jobs alone. Its Occupied/Free component is maintained with job state. These read optimizations need write-side checks.

Status histories and the append-only ledger store separate past events keyed by their own identifiers. A vehicle's current status does not determine its earlier status rows. We correct a ledger error through a reversing event rather than overwriting history. This is temporal modelling, not duplicated master data that normalization requires us to remove.

The claims above concern stated semantic dependencies and projected forms. They do not certify every status-conditioned FD in all 50 full relations. In particular type-dependent NULLs, filtered uniqueness, discriminator constraints and cross-row summaries require the business rules in the model. We retain that distinction during the viva.
