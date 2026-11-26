# SCMS contributor notes

Usman Ibrahim and Alishba Inam maintain this FAST-NUCES Database Systems project. Both explain the full design in the viva.

- The students run all Git commands. Ask the students before adding dependencies. Keep private fixtures, database backups and deployment secrets outside shared artifacts.
- Keep the repository and final submission on E:. Follow docs/SCMS_Storage_Policy.md for caches, tools and scratch output. Pause OneDrive sync before an npm install inside OneDrive.
- Update docs/design/conceptual_model.md with any schema changes. Use db/ as the SQL source and rebuild its deliverable copies. Use SQL Server 2022 syntax and the documented execution order.
- Use PascalCase singular table names, snake_case column names and the existing PK, FK, CK, UQ and IX prefixes. Procedures use TRY/CATCH and roll back on failure. Triggers handle inserted and deleted as rowsets. Keep the application actor and roles in the trusted authorization flow.
- Preserve role scope, audit semantics and the two restricted application identities. Use a disposable approved environment for write tests.
- Keep the diagram layout on an A3 landscape page with a white fill, 1 px black strokes, Helvetica and orthogonal connectors. Use the existing Chen and logical views and keep primary and foreign keys visible.
- For UI changes, use the existing console style. Keep the warm neutral palette, one action accent, semantic status colours, dense tables and monospace identifiers and amounts. Use motion to communicate changes. Avoid decorative labels, gradients, glows, glass effects and decorative animation.
- Explain choices in plain English. See docs/requirements.md for course requirements. The students keep the original design plan in their private archive.
