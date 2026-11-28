# Architecture and workflows

The SQL-backed console uses the same guarded read path for MIS and DSS. Write operations use separately authorized paths. [ERD](../01_ERD/ERD.pdf) · [Design rationale](../10_Design_Rationale/Design_Rationale.pdf) · [Application setup](../09_Frontend/README.md#clone-verification-order)

## Runtime and request path

~~~mermaid
flowchart LR
    U["Browser on loopback"] <-->|"HTTP and JSON"| I["Node issuer"]
    I -->|"Active account and short-lived capability"| Q[("SQL Server")]
    I <-->|"Authenticated local TLS"| R["Separate restricted Node runner"]
    R -->|"Parameter-bound ODBC call"| Q
    Q --> P["Role entry point and branch check"]
    P --> B["Existing read or transaction procedure"]
~~~

[System architecture and integration (.drawio)](diagrams/System_Architecture.drawio)

~~~mermaid
sequenceDiagram
    actor Staff
    participant I as Node issuer
    participant R as Restricted runner
    participant S as SQL Server
    Staff->>I: Sign in
    I->>S: Find active account and credential version
    I->>I: Verify bcrypt and create session
    I-->>Staff: HTTP-only cookie
    Staff->>I: Request a report or action
    I->>S: Recheck identity and issue payload-bound capability
    I->>R: Send capability and payload over local TLS
    R->>S: Call fixed role entry point
    S->>S: Consume capability and check permission and scope
    S-->>R: Rows or business error
    R-->>I: Result
    I-->>Staff: JSON response
~~~

[Authentication and authorization (.drawio)](diagrams/Authentication_and_Authorization.drawio)

## Roles and branch scope

~~~mermaid
flowchart LR
    Auth["Authenticated application actor"] --> Scope["SQL role, permission and resource scope"]
    Scope --> A["Administrator: both DSS reports"]
    Scope --> I["Inventory: replenishment for own branch"]
    Scope --> F["Finance: reconciliation for own branch"]
    Scope --> S["Sales and Workshop: permitted operational areas"]
~~~

[Role-based access and branch scope (.drawio)](diagrams/Role_Based_Access.drawio)

## Sales, trade-in and service

~~~mermaid
flowchart LR
    I["Score inquiry and assign consultant"] --> C["Contact customer"]
    C --> T["Optional test drive or negotiation"]
    C --> B["Book and reserve vehicle"]
    T --> B
    T --> L["Lost with reason"]
    B --> P["Record payment and invoice"]
    P --> D["Deliver settled booking"]
    D --> S["Open a service job"]
~~~

[Inquiry to delivery (.drawio)](diagrams/Inquiry_to_Delivery.drawio)

~~~mermaid
flowchart LR
    I["Trade-in inquiry"] --> V["Sales records offer and expiry"]
    V --> A["Inventory or Administrator accepts eligible offer"]
    A --> S["Register saleable used vehicle"]
    A --> F["Record one trade-in expense"]
~~~

[Trade-in (.drawio)](diagrams/Trade_In.drawio)

~~~mermaid
flowchart LR
    J["Open job and specify a bay type when needed"] --> C{"Matching bay available?"}
    C -->|Yes| B["Assign by capacity and workload"]
    C -->|No| Q["Queue job"]
    Q --> E["Staff escalates urgent or overdue work"]
    E -->|"Matching bay available"| B
    B --> I["Issue parts to job"]
    I --> R["Record consumed and returned quantities"]
    R --> S["Return unused stock; reconcile warranty cost where applicable"]
~~~

[Workshop and parts (.drawio)](diagrams/Workshop_and_Parts.drawio)

## Procurement, financial posting and approvals

~~~mermaid
flowchart LR
    D["Draft parts order"] --> P["Request approval"]
    P --> A{"Different employee decides"}
    A -->|Rejected| X["Record rejection reason"]
    A -->|Approved| O["Order executes"]
    O --> R["Receive ordered units"]
    R --> S["Record purchase movements"]
    S --> F{"All units received?"}
    F -->|No| R
    F -->|Yes| E["Reconcile one final expense"]
~~~

[Procurement and receiving (.drawio)](diagrams/Procurement_and_Receiving.drawio)

~~~mermaid
flowchart TD
    P["Record valid payment"] --> I["Update invoice and payment status"]
    P --> L["Payment trigger posts ledger entry"]
    A["Submit approval request"] --> D["Policy and separate employee decide"]
    D --> X["Execute approved request through its workflow"]
    X --> R["Refund creates receipt and ledger entry"]
    X --> T["Transfer dispatch applies transfer approval"]
    X --> C["Procurement orders move to Ordered"]
~~~

[Financial transactions and approvals (.drawio)](diagrams/Financial_Transactions_and_Approvals.drawio)

## MIS and decision support

~~~mermaid
flowchart LR
    S[("Business tables, views and ledger")] --> R["Guarded SQL report reads"]
    R --> M["MIS: describe activity"]
    R --> D["DSS: compare evidence and suggest action"]
    M --> F["Filters, detail, CSV and print"]
    D --> F
    D --> H["Staff review findings"]
    H --> W["Existing authorized workflows, when needed"]
~~~

[MIS and DSS integration (.drawio)](diagrams/MIS_and_DSS_Integration.drawio)

~~~mermaid
flowchart LR
    S["On hand less reserved, compared with threshold"] --> I["Subtract outstanding ordered units"]
    I --> P["Find active branches above their own thresholds"]
    P --> Q["Rank and cap possible transfers"]
    Q --> R["Wait, transfer, procure, or combine"]
~~~

[Smart inventory replenishment (.drawio)](diagrams/Smart_Inventory_Replenishment.drawio)

~~~mermaid
flowchart LR
    E["Eligible operational event"] --> J["Join to related receipt, movement, delivery or posting"]
    J --> C["Compare count, value, branch and state"]
    C --> M["Reconciled"]
    C --> X["Missing, duplicate or mismatched"]
    X --> H["Open the scoped detail and review"]
~~~

[Financial reconciliation (.drawio)](diagrams/Financial_Reconciliation.drawio)

[DSS procedures, filters and test results](../11_MIS_Reports/Decision_Support.md) · [Demonstration sequence](../12_Demo/Demo_Script.md)
