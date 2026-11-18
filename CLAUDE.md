# CLAUDE.md

Smart Car Showroom MIS, our Database Systems semester project. Group: Usman Ibrahim (24i-2038) and Alishba Inam (24i-2036). Deadline 28 November 2026, and late work gets zero.
The full plan is docs/PLAN.md and the course handout is docs/requirements.md. Read the parts a task needs.
Both of us must explain every object in the viva, so prefer simple solutions we can defend over clever ones.

## Where we are

Current phase: 6 implemented and verified on SQL Server 2022 Developer. Phase 7 is next. Push 5 remains pending for Alishba.

- [x] 0 Repository skeleton and CLAUDE.md
- [x] 1 Conceptual model and data dictionary
- [x] 2a ERD in draw.io
- [x] 2b Mapping, relational schema, normalization
- [x] 3 DDL
- [x] 4 Data generation (DML)
- [x] 5 Queries
- [x] 6 Transactions and concurrency
- [ ] 7 Triggers
- [ ] 8 Views and latency comparison
- [ ] 9 Indexing
- [ ] 10 Backend API
- [ ] 11 Frontend design system
- [ ] 12 Role dashboards and forms (groups A to D)
- [ ] 13 MIS dashboards
- [ ] 14 Integration, end to end flow, README
- [ ] 15 Design rationale
- [ ] 16 Packaging and final check

## Workflow

- Never run any git command. We add, commit and push ourselves.
- Ask before adding any new library, package or tool dependency.
- Prefer editing existing files over rewriting them.
- docs/design/conceptual_model.md is the single source of truth for entities, attributes, relationships and business rules. If a later phase changes the schema, update that file in the same session.
- The repository is inside a OneDrive folder. Never create deeply nested temp folders here; use the session scratch directory. Before any npm install, remind us to pause OneDrive sync.


## SCMS Storage Policy

The repository and final submission stay on E:. Use D:\SCMS_Local for supported local downloads, caches, database backups, scratch data and temporary output. Reuse tools already installed under D:\tools. Check the storage policy before installing dependencies or generating large artifacts. Run tools/env/Enter-SCMS.ps1 in the shell that will launch project tools. Keep backups and secrets outside Git. Move SQL Server files only with supported SQL Server procedures. Small OS and application files may remain on C:. Preserve installed applications and system files.
## Database

- SQL Server 2022, database ScmsDB, T-SQL only.
- db/ holds the numbered scripts we actually run (NN_name.sql). db/run_all.cmd and db/run_all.sh run schema scripts 00 to 05 in numeric order and stop at the first error. Use db/load_data.cmd for the opt-in demo or bulk data load. Use db/deploy_procedures.cmd to deploy Phase 6 separately. db/tests/ holds validation scripts.
- The SQL files in the submission folders (04_SQL to 08_Indexing) are copies built from db/. Change db/ first, then rebuild the copy.
- Every script runs top to bottom in SSMS and in sqlcmd without errors, and can be run again safely. Use DROP ... IF EXISTS and CREATE OR ALTER.
- Every script after 00 starts with `USE ScmsDB;` and `GO`, because run_all connects to master.
- No sqlcmd only syntax (:setvar, $(var)) in scripts, because SSMS runs them without SQLCMD mode.
- run_all passes -I, so QUOTED_IDENTIFIER is ON as in SSMS. Filtered indexes and indexed views need it.
- Custom error numbers are 50000 to 50999. Every number used is listed in db/errors.md (number, name, raised by, message) before the code that raises it is finished.

## Naming

- Tables: PascalCase, singular (Vehicle, ServiceJob). Columns: snake_case (vehicle_id, chassis_no). Schema dbo.
- Constraints: PK_Table, FK_Child_Parent, CK_Table_rule, UQ_Table_cols, DF_Table_col.
- Indexes: IX_Table_cols, and UX_Table_cols for unique indexes.
- Triggers trg_Table_Purpose, procedures usp_Verb_Noun, views vw_Audience_Subject, functions fn_Name.

## Stored procedures

Every procedure follows this shape:

```sql
CREATE OR ALTER PROCEDURE dbo.usp_Verb_Noun
    @some_id int
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRAN;
        -- work
        COMMIT;
    END TRY
    BEGIN CATCH
        IF XACT_STATE() <> 0 ROLLBACK;
        -- log after the rollback, otherwise the log row is rolled back too
        INSERT INTO dbo.TransactionLog (...) VALUES (...);
        THROW;
    END CATCH
END;
```

Business errors use THROW with a number from db/errors.md.

## Triggers

- Every trigger is multi row safe and set based on inserted and deleted. Never assign a scalar variable from inserted or deleted.
- SET NOCOUNT ON at the start, and return early when no rows are affected.

## Session context

- SESSION_CONTEXT key 'app_user_id' carries the logged in application user. The backend sets it with sp_set_session_context on the same connection before calling a procedure. Procedures and audit triggers read it from there and never take the user from a column the client sent.

## Writing rules (reports, markdown, README)

- Plain natural English and short sentences, written as two careful students in first person plural ("we chose", "we measured").
- No em dashes, no en dashes, and no dash used as a sentence break. Use a full stop, a comma or "to" for ranges.
- No marketing words (seamless, robust, powerful, cutting edge, leverage and similar). No emoji.

## Code style

- Comments only where the reason is not obvious from the code.
- No banner comments, no decorative headers, no section divider lines.

## Diagrams (PLAN.md section B2)

- Black and white only: 1 px black stroke, white fill, black text. No colour, no shadows, no gradients, no rounded corners, no icons.
- One font (Helvetica, 11 or 12 pt), 10 px grid, orthogonal connectors, no crossing lines where avoidable, generous whitespace, A3 landscape.
- ERD in Chen notation as in Elmasri and Navathe: rectangle entity, diamond relationship, oval attribute, key underlined, weak entity as double rectangle with double diamond, partial key with dashed underline, multivalued as double oval, derived as dashed oval, (min,max) on every edge, specialization circle with d or o.
- ERD pages: overview, one page per subject area with all attributes, and a crow's foot logical page with PK and FK markers.
- Relational schema in the textbook style: each relation as a row of attribute cells, PK underlined, an arrow from each FK to the PK it references.
- Diagram sources (.drawio) are generated by scripts in tools/diagrams/ and saved with their PDFs in 01_ERD/ and 02_Schema/.

## UI

- Before any frontend work, read PLAN.md section B6 and follow it, including its list of AI design tells to avoid.
