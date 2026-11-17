# ERD layout and validation

We repaired the existing generator for Phase 2a. The source is `01_ERD/ERD.drawio`, and the submission export is `01_ERD/ERD.pdf`. The conceptual model now includes the approved account and nullable-uniqueness corrections. It must be re-uploaded to ChatGPT project sources. Push 2 has not happened.

## Pages

Dimensions below are draw.io page units, before cropping the PDF. The exported PNGs include a 20 px border and draw.io's outline allowance. PDF dimensions after cropping are recorded in `tools/diagrams/export_validation.json`.

| Page | Title | Dimensions | Complete entities or tables | Reference stubs | Crossings | Validation |
|---|---|---|---|---|---|---|
| 1 | Conceptual ERD Overview | 4494 x 3179 | 24 core, keys only | 0 | 12 | Pass |
| 2 | Chen: Organisation and Security | 2245 x 1587 | 7 | 0 | 0 | Pass |
| 3 | Chen: Sales and CRM | 3179 x 2245 | 8 | 5 | 1 | Pass |
| 4 | Chen: Vehicles and Inventory | 4494 x 3179 | 15 | 6 | 9 | Pass |
| 5 | Chen: Workshop | 3179 x 2245 | 4 | 7 | 0 | Pass |
| 6 | Chen: Finance, Approvals and Audit | 4494 x 3179 | 12 | 16 | 14 | Pass |
| 7 | Logical: Organisation and Security | 2610 x 1330 | 8 | 9 | 0 | Pass |
| 8 | Logical: Sales and CRM | 2610 x 2070 | 9 | 24 | 0 | Pass |
| 9 | Logical: Vehicles and Inventory | 2610 x 3070 | 16 | 39 | 0 | Pass |
| 10 | Logical: Workshop | 1760 x 1610 | 5 | 14 | 0 | Pass |
| 11 | Logical: Finance, Approvals and Audit | 2610 x 2420 | 12 | 31 | 0 | Pass |

The five detailed Chen pages contain all 46 complete conceptual entities. The five logical pages contain exactly 50 complete tables. Reference boxes repeat existing entities or keys and do not add schema objects.

## Installation and rebuilding

We installed official draw.io Desktop 32.6.10, x64 portable, at `D:\tools\drawio\draw.io.exe`. Its official release is https://github.com/jgraph/drawio-desktop/releases/tag/v32.6.10. The downloaded Windows ZIP SHA-256 matches the release asset digest:

`ca01af1ebcb8a9cc7383c1c5d6f11ea90ee030e563063b611978584ff70fb4d6`

Archives and installation records stay under `D:\tools\downloads`. The validation environment is `D:\tools\python-venvs\scms-diagrams`. It uses the already installed native Windows Python 3.11 with Pillow and PyMuPDF. Generation and layout checks use Python 3.12.12 and the standard library only. No external tool is stored in this repository.

Run from the repository root in PowerShell:

```powershell
python tools/diagrams/erd_layout.py
python tools/diagrams/check_coverage.py
python tools/diagrams/check_layout.py --verbose
$env:DRAWIO_EXE = 'D:\tools\drawio\draw.io.exe'
python tools/diagrams/export_drawio.py
& 'D:\tools\python-venvs\scms-diagrams\Scripts\python.exe' tools/diagrams/validate_exports.py
```

`export_drawio.py` invokes the actual desktop exporter for every page. Its exact invocation is recorded in `tools/diagrams/preview/export_manifest.json`. The installed `--help` states that `--page-index` is **1-based**, so the script uses 1 to 11. After an export stalled with the shared desktop profile, we verified and adopted an isolated `D:\tools\drawio\scms-export-profile`, disabled GPU acceleration and set a 60 second exporter timeout. `--profile` or DRAWIO_PROFILE can override the profile path. The script removes each old PNG before exporting so a stale image cannot pass as a fresh output:

```powershell
& $env:DRAWIO_EXE --disable-gpu --user-data-dir='D:\tools\drawio\scms-export-profile' --timeout 60 --export --format png --page-index 1 --size page --border 20 --theme light --output 'tools/diagrams/preview/erd_page_01.png' '01_ERD/ERD.drawio'
& $env:DRAWIO_EXE --disable-gpu --user-data-dir='D:\tools\drawio\scms-export-profile' --timeout 60 --export --format pdf --all-pages --crop --border 20 --theme light --output '01_ERD/ERD.pdf' '01_ERD/ERD.drawio'
```

The preview folder is ignored. `preview.py` remains an approximate SVG debugging renderer. It is not used as evidence for the final deliverables.

## Layout choices

We preserved the six Chen pages and their entity positions. `erd_layout.py` holds entity and diamond coordinates. `chen_fans.json` stores explicit attribute fan specifications recovered from the original layout. This replaces repeated expensive searches and makes regeneration stable. `refine_routes.py` tries short deterministic detours on crowded relationship connectors. It reduced page 4 from 12 crossings to 9 and page 6 from 15 to 14. Participation labels are placed in free space, close to their entity ends, with explicit offsets when necessary.

We kept A0 for Chen pages 1, 4 and 6, A2 for page 2, and A1 for pages 3 and 5. Each detailed Chen entity needs room for its attribute fans and relationship diamonds. The logical pages use custom content-sized sheets. Page 9 is taller because it holds 16 complete tables. Forcing these pages to A3 would reduce text too far. The PDF is vector based and searchable. Digital zoom and tiled printing retain detail. A single fitted A3 print of the larger pages is an overview, not a readable attribute reference.

Each logical page uses two or three columns of independent table panels. A panel contains one complete table and one compact PK-only reference for each FK. Local references are repeated too, so every wire stays inside its panel. This is deliberate: the complete definitions still appear exactly once, and all references are explicitly marked `[ref]`. FK rows have extra vertical room for their reference boxes. The connectors are horizontal and have zero crossings. There are 117 FK constraints, 117 connectors and 117 reference boxes.

`ServiceJob.bay_no` is not a standalone FK. Its connector is labelled `(workshop_id, bay_no)` and targets a ServiceBay stub containing both PK columns. The XML carries both source and referenced column lists. The separate `ServiceJob.workshop_id -> Workshop.workshop_id` constraint is also shown. A compound FK uses one connector, not one independent constraint per component.

## Notation and completeness

We checked 111 documented conceptual relationships. There are 108 diamonds and three specialization representations. R45 is one specialization with two subclass edges. All detailed relationship diamonds appear once. R97 REVERSES has two role edges to FinancialTransaction. All endpoint cardinalities match the current model, including 294 participation labels across the overview and detailed pages.

Weak entities ServiceBay, ProcurementOrderLine and InvoiceLine have double rectangles. HAS_BAY, CONTAINS and ITEMISES have double diamonds. Their partial keys have dashed underlines. Derived attributes use dashed ovals. Customer phone uses a double oval with its component attributes. Composite attributes expand into component ovals. The `transition_key` oval groups the three natural-key components of StatusTransition. It is a diagram grouping, not an added stored column.

Employee to SalesConsultant and Vehicle to UsedVehicleDetail are disjoint, partial specializations. InventoryItem to Part and Accessory is disjoint and total. All three use a `d` circle. The total superclass link is doubled. Crow's foot pages do not independently express the total and disjoint partition constraint; the Chen page carries it.

We inspected actual draw.io exports. `shape=link;width=4` renders as two clean parallel lines. Endpoints attach to the shapes, and participation labels remain readable. It did not need replacement by separate edges. HAS_BAY, CONTAINS, ITEMISES, the multivalued phone and the specializations were visible in the actual PNGs.

USES now includes `issued_by_user_id` among its relationship attributes. The previous renderer filtered it out because its dictionary kind includes FK. The logical ServiceJobPart AppUser reference remains present. This is a rendering correction, not a schema change.

The overview annotation now places HANDS_OVER on Chen page 3, ADVISES on Chen page 5, and AppUser ownership links on Chen page 6. Logical pages 7 to 11 show the corresponding foreign keys.

No local Chapter 3 or Chapter 4 course reference file was present in the repository. We followed the project's documented Elmasri and Navathe conventions.

## Validation results and limits

`check_coverage.py` verifies entity coverage, attribute trees and symbols, relationship endpoints, min/max labels, total participation, weak notation, specialization constraints, all logical rows and PK/FK markers, target keys, reference labels and the compound bay FK. `coverage_report.json` records the result.

`check_layout.py` reports zero overlapping shapes, edges through unrelated shapes, outside-page shapes or edge points, colour violations and label conflicts. It checks page identifiers, duplicate cell identifiers and the logical-page crossing limit. It counts each total-participation link as one semantic connector, so its two strokes do not inflate crossings.

The checker still reports **59 advisory spacing warnings** on the Chen pages. These include close lines inside dense attribute fans, bounding boxes near diamond outlines, and gaps below the older 60/120 px guidance. Examples include Invoice attributes 50 px from SETTLES and a StatusTransition component 24 px from ACKNOWLEDGED_BY. These are not suppressed. The separate overlap, shape-intersection and label checks pass, and we inspected all actual PNGs. We do not claim that every original spacing recommendation is met.

All five logical pages have zero crossings, so no logical crossing exception is needed. The Chen pages retain 36 crossings in total. The remaining pairs are listed below. We retained the existing connected subject-area layouts rather than multiplying Chen reference entities. We do not claim that these counts are a mathematical minimum, or that K2,3 forces crossings. The earlier statement about K2,3 was incorrect because K2,3 is planar.

We generated all 11 PNGs with draw.io and visually inspected every page. Programmatic checks verify dimensions, nonblank content, unique image hashes and a clear margin around the ink. Chromium can use coloured subpixel antialiasing on black text. Every source colour is black, white or transparent; pixel-level channel differences are recorded separately.

The PDF is 879876 bytes and has exactly 11 valid pages. Validation opens it without repair, checks every vertex label, page titles and order, text bounds, drawing content and rasterization. It also creates ignored raster previews of every PDF page. The corrected source SHA-256 is:

`e7a9cf47812c2579c4efdd7f76608ca091397a7303854940629be65ba824823b`

The approved consistency corrections are recorded in `phase2a_review.md`. R03 now represents AppUser (1,1) to Employee (0,N), N:1. AppUser.employee_id is not UNIQUE. The four missing nullable 1:1 declarations are now UNIQUE where not NULL, and all 19 remaining 1:1 relationships pass a uniqueness audit. Phase 3 must use filtered unique indexes for nullable uniqueness. Future mapping, DDL, account seeding and authentication assumptions must use the corrected conceptual model. Re-upload `conceptual_model.md` to ChatGPT project sources. Phase 2b has not started. We visually rechecked the corrected R03 account relationship in actual exports of pages 1, 2 and 7. Employee shows (0,N), AppUser shows (1,1), and the logical connector has a crow's foot at AppUser and exactly one Employee.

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

