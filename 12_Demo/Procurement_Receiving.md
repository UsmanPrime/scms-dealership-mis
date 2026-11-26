# Procurement receiving demonstration

We validated this workflow using the approved disposable build. Use a separately approved target for a new demonstration. The current protected academic runtime still runs the previous release.

1. As Inventory Manager, note the starting on-hand quantity for a seeded item at your branch. Draft a parts order for five units and submit it for approval. Record the order and approval IDs.
2. As a different employee with Finance approval permission, approve the request. Show the Approved and Executed entries in Approval history and the Ordered state in Procurement orders. The existing procurement approve action executes automatically.
3. As the branch Inventory Manager, open the line and receive two units. Show received two, outstanding three and status Ordered. In Parts and accessories, confirm the on-hand balance increased by two.
4. Refresh the order and receive the remaining three. Show Received and the completion timestamp. The receipt button should disappear. In Stock movements, show the two Purchase movements with the same order ID. Show the final stock increase of five.
5. As an authorized reviewer show the two line audit entries, order completion audit, transaction outcomes and one procurement posting for the order total. If showing a rejected case, use the saved disposable test evidence for stale receipt, another branch or the controlled rollback. Use the original inquiry-to-workshop demonstration for the remaining flows.

For a vehicle receipt on an eligible test order, use a synthetic unique chassis and engine number. Show the individual Available vehicle and its history. The vehicle path uses Vehicle rather than a quantity balance for the chassis.

[Original demo](Demo_Script.md) ? [Receipt transaction notes](../05_Transactions/Procurement_Receiving.md)
