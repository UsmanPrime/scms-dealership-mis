# ERD layout and validation

The source is `01_ERD/ERD.drawio`, and the submission export is `01_ERD/ERD.pdf`. See `01_ERD/ERD_Correction_Report.md` for final reconciliation with the DDL.

## Pages

The export dimensions and full titles are recorded in `tools/diagrams/export_validation.json`. These are the final diagram counts.

| Page | Subject | Complete entities or tables | Reference stubs | Crossings |
|---|---|---|---|---|
| 1 | Main Conceptual ERD | 24 core, key context | 0 | 9 |
| 2 | Detailed conceptual, Organisation and Security | 7 | 0 | 0 |
| 3 | Detailed conceptual, Sales and CRM | 8 | 5 | 1 |
| 4 | Detailed conceptual, Vehicles and Inventory | 15 | 6 | 9 |
| 5 | Detailed conceptual, Workshop | 4 | 7 | 0 |
| 6 | Detailed conceptual, Finance, Approvals and Audit | 12 | 16 | 14 |
| 7 | Logical, Organisation and Security | 8 | 9 | 0 |
| 8 | Logical, Sales and CRM | 9 | 24 | 0 |
| 9 | Logical, Vehicles and Inventory | 16 | 39 | 0 |
| 10 | Logical, Workshop | 5 | 14 | 0 |
| 11 | Logical, Finance, Approvals and Audit | 12 | 31 | 0 |

The five detailed Chen pages contain all 46 complete conceptual entities. The five logical pages contain exactly 50 complete tables. Reference boxes repeat existing entities or keys and do not add schema objects.

## Installation and rebuilding

We installed official draw.io Desktop 32.6.10, x64 portable, at `D:\tools\drawio\draw.io.exe`. Its official release is https://github.com/jgraph/drawio-desktop/releases/tag/v32.6.10. The downloaded Windows ZIP SHA-256 matches the release asset digest:

`ca01af1ebcb8a9cc7383c1c5d6f11ea90ee030e563063b611978584ff70fb4d6`

Archives and installation records stay under `D:\tools\downloads`. The validation environment is `D:\tools\python-venvs\scms-diagrams`. It uses the already installed native Windows Python 3.11 with Pillow and PyMuPDF. Generation and layout checks use Python 3.12.12 and the standard library only. No external tool is stored in this repository.

Run from the repository root in PowerShell:

```powershell
. .\tools\env\Enter-SCMS.ps1
python tools/diagrams/erd_layout.py
python tools/diagrams/check_coverage.py
python tools/diagrams/check_layout.py --verbose
$env:DRAWIO_EXE = 'D:\tools\drawio\draw.io.exe'
python tools/diagrams/export_drawio.py
& 'D:\tools\python-venvs\scms-diagrams\Scripts\python.exe' tools/diagrams/validate_exports.py
```

`export_drawio.py` invokes the desktop exporter for every page. It records the commands in `D:\SCMS_Local\temp\scms-final-erd-review\export_manifest.json`. The installed CLI uses page indexes 1 to 11. The export uses an isolated profile and disables GPU acceleration. The script removes each old page PNG before exporting.

```powershell
& $env:DRAWIO_EXE --disable-gpu --user-data-dir='D:\SCMS_Local\temp\scms-final-erd-review\drawio-profile' --timeout 60 --export --format png --page-index 1 --size page --border 20 --theme light --output 'D:\SCMS_Local\temp\scms-final-erd-review\erd_page_01.png' '01_ERD/ERD.drawio'
& $env:DRAWIO_EXE --disable-gpu --user-data-dir='D:\SCMS_Local\temp\scms-final-erd-review\drawio-profile' --timeout 60 --export --format pdf --all-pages --crop --border 20 --theme light --output '01_ERD/ERD.pdf' '01_ERD/ERD.drawio'
```

`preview.py` is an approximate SVG debugging renderer. The final validation uses exports from draw.io and the actual PDF.

## Layout choices

We retained the six Chen pages and adjusted the main page. `erd_layout.py` holds entity and diamond coordinates. `chen_fans.json` stores attribute fan specifications. `refine_routes.py` tries short detours on crowded connectors. We place participation labels in free space near their entity or role edge.

We kept A0 for Chen pages 1, 4 and 6, A2 for page 2, and A1 for pages 3 and 5. Each detailed Chen entity needs room for its attribute fans and relationship diamonds. The logical pages use custom content-sized sheets. Page 9 is taller because it holds 16 complete tables. Forcing these pages to A3 would reduce text too far. The PDF is vector based and searchable. Digital zoom and tiled printing retain detail. A single fitted A3 print of the larger pages is an overview, not a readable attribute reference.

Each logical page uses two or three columns of independent table panels. A panel contains one complete table and one compact PK-only reference for each FK. Local references are repeated too, so every wire stays inside its panel. This is deliberate: the complete definitions still appear exactly once, and all references are explicitly marked `[ref]`. FK rows have extra vertical room for their reference boxes. The connectors are horizontal and have zero crossings. There are 117 FK constraints, 117 connectors and 117 reference boxes.

`ServiceJob.bay_no` is not a standalone FK. Its connector is labelled `(workshop_id, bay_no)` and targets a ServiceBay stub containing both PK columns. The XML carries both source and referenced column lists. The separate `ServiceJob.workshop_id -> Workshop.workshop_id` constraint is also shown. A compound FK uses one connector, not one independent constraint per component.

## Notation and completeness

We checked 111 documented conceptual relationships. There are 108 detailed diamonds and three specializations. R45 is one specialization with two subclass edges. All detailed relationship diamonds appear once. R97 REVERSES labels both roles of FinancialTransaction. All endpoint cardinalities match the current model, including 296 participation labels across the overview and detailed pages.

Weak entities ServiceBay, ProcurementOrderLine and InvoiceLine have double rectangles. HAS_BAY, CONTAINS and ITEMISES have double diamonds. Their partial keys have dashed underlines. Derived attributes use dashed ovals. Customer phone uses a double oval with its component attributes. Composite attributes expand into component ovals. The `transition_key` oval groups the three natural-key components of StatusTransition. It is a diagram grouping, not an added stored column.

Employee to SalesConsultant and Vehicle to UsedVehicleDetail are disjoint, partial specializations. InventoryItem to Part and Accessory is disjoint and total. All three use a `d` circle. The total superclass link is doubled. Crow's foot pages do not independently express the total and disjoint partition constraint; the Chen page carries it.

We inspected actual draw.io exports. `shape=link;width=4` renders as two clean parallel lines. Endpoints attach to the shapes, and participation labels remain readable. It did not need replacement by separate edges. HAS_BAY, CONTAINS, ITEMISES, the multivalued phone and the specializations were visible in the actual PNGs.

USES now includes `issued_by_user_id` among its relationship attributes. The previous renderer filtered it out because its dictionary kind includes FK. The logical ServiceJobPart AppUser reference remains present. This is a rendering correction, not a schema change.

The overview includes PERFORMS. Page 3 shows HANDS_OVER, page 5 shows ADVISES, and page 6 shows the full audit subject. Logical pages 7 to 11 draw cardinalities from the SQL keys. They show the 15 parent-side minimums that differ from conceptual participation as optional.

No local Chapter 3 or Chapter 4 course reference file was present in the repository. We followed the project's documented Elmasri and Navathe conventions.

## Validation results and limits

`check_coverage.py` verifies entity coverage, attribute trees and symbols, relationship endpoints, min/max labels, total participation, weak notation, specialization constraints, all logical rows and PK/FK markers, target keys, reference labels and the compound bay FK. `coverage_report.json` records the result.

`check_layout.py` reports zero overlapping shapes, edges through unrelated shapes, outside-page shapes or edge points, colour violations and label conflicts. It checks page identifiers, duplicate cell identifiers and the logical-page crossing limit. It counts each total-participation link as one semantic connector, so its two strokes do not inflate crossings.

The checker reports **61 advisory spacing warnings** on the Chen pages. These include close lines inside dense attribute fans, bounding boxes near diamond outlines, and gaps below the 60/120 px layout guidance. The overlap, shape intersection and label checks pass.

All five logical pages have zero crossings, so no logical crossing exception is needed. The Chen pages retain 36 crossings in total. The remaining pairs are listed below. We retained the existing connected subject-area layouts rather than multiplying Chen reference entities. We do not claim that these counts are a mathematical minimum, or that K2,3 forces crossings. The earlier statement about K2,3 was incorrect because K2,3 is planar.

We generated all 11 PNGs with draw.io and visually inspected every page. Programmatic checks verify dimensions, nonblank content, unique image hashes and a clear margin around the ink. Chromium can use coloured subpixel antialiasing on black text. Every source colour is black, white or transparent; pixel-level channel differences are recorded separately.

The PDF is 879876 bytes and has exactly 11 valid pages. Validation opens it without repair, checks every vertex label, page titles and order, text bounds, drawing content and rasterization. It also creates ignored raster previews of every PDF page. The corrected source SHA-256 is:

`e7a9cf47812c2579c4efdd7f76608ca091397a7303854940629be65ba824823b`

The approved consistency corrections are recorded in `phase2a_review.md`. R03 is AppUser (1,1) to Employee (0,N) under OQ2. The final DDL has a nonnullable, nonunique `AppUser.employee_id` FK. The logical connector has a crow's foot at AppUser and exactly one Employee.

## Retained Chen crossings

### Chen page 1

- TestDrive to DRIVEN_IN crosses specialization circle to SalesConsultant (e_21 and e_80).
- Branch to BOOKED_AT crosses VehicleTransfer to MOVES (e_32 and e_40).
- Branch to BOOKED_AT crosses ServiceJob to BILLED_ON (e_32 and e_66).
- Variant to OF_VARIANT crosses Employee to specialization circle (e_36 and e_79).
- Vehicle to LOCATED_AT crosses ServiceJob to BILLED_ON (e_37 and e_66).
- VehicleTransfer to MOVES crosses ServiceJob to BILLED_ON (e_40 and e_66).
- VehicleTransfer to SERVES_BOOKING crosses ServiceJob to BILLED_ON (e_45 and e_66).
- Workshop to HOUSES crosses Employee to specialization circle (e_50 and e_79).
- ServiceJob to PERFORMED_AT crosses Employee to specialization circle (e_55 and e_79).
- ServiceJob to OCCUPIES crosses Employee to specialization circle (e_57 and e_79).
- ServiceJob to BOOKED_FROM crosses Employee to specialization circle (e_59 and e_79).
- ServiceJob to BILLED_ON crosses ApprovalRequest to CONCERNS_BOOKING (e_66 and e_75).

### Chen page 3

- Vehicle to BECOMES crosses Booking to RESULTS_IN (e_214 and e_216).

### Chen page 4

- StockMovement to MOVEMENT_AT crosses InventoryItem to ABOUT_ITEM (e_24 and e_34).
- StockMovement to TRANSFER_PEER crosses InventoryItem to ABOUT_ITEM (e_25 and e_34).
- InventoryItem to STOCKS crosses StockMovement to RECEIVED_UNDER (e_30 and e_44).
- InventoryItem to ABOUT_ITEM crosses StockMovement to RECEIVED_UNDER (e_34 and e_44).
- ProcurementOrderLine to ORDERS_VARIANT crosses Booking to SERVES_BOOKING (e_48 and e_59).
- Variant to ORDERS_VARIANT crosses Vehicle to SUPPLIED_BY (e_49 and e_66).
- ProcurementOrderLine to ORDERS_ITEM crosses Supplier to SUPPLIED_BY (e_50 and e_67).
- VehicleTransfer to SENDS crosses Vehicle to RECEIVED_AS (e_55 and e_64).
- VehicleTransfer to RECEIVES_TRANSFER crosses Vehicle to RECEIVED_AS (e_57 and e_64).

### Chen page 6

- FinancialTransaction to POSTS crosses Booking to ISSUED_ON (e_10 and e_14).
- Payment to REFUND_AUTHORISED_BY crosses FinancialTransaction to POSTED_BY (e_11 and e_55).
- ApprovalRequest to REFUND_AUTHORISED_BY crosses BranchBudget to BUDGETED (e_12 and e_32).
- Booking to ISSUED_ON crosses FinancialTransaction to POSTED_BY (e_14 and e_55).
- Invoice to INVOICED_AT crosses ServiceJob to FOR_JOB (e_17 and e_24).
- VehicleTransfer to FOR_TRANSFER crosses Branch to BUDGETED (e_28 and e_31).
- VehicleTransfer to FOR_TRANSFER crosses Branch to RAISED_AT (e_28 and e_34).
- FinancialTransaction to FOR_ORDER crosses Branch to BUDGETED (e_29 and e_31).
- FinancialTransaction to FOR_ORDER crosses Branch to RAISED_AT (e_29 and e_34).
- ProcurementOrder to FOR_ORDER crosses VehicleTransfer to CONCERNS_TRANSFER (e_30 and e_36).
- BranchBudget to BUDGETED crosses Booking to CONCERNS_BOOKING (e_32 and e_46).
- ApprovalPolicy to GOVERNED_BY crosses AppUser to CREATED_BY (e_40 and e_64).
- ApprovalAction to HAS_ACTION crosses AppUser to CREATED_BY (e_44 and e_64).
- AppUser to REQUESTS crosses AppUser to CREATED_BY (e_59 and e_64).

