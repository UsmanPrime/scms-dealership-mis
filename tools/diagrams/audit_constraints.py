"""Inventory every dictionary condition and assign its enforcement layer."""
from pathlib import Path
import json
from relational_model import load,ROOT

def main():
    m,tables=load(); rows=[]
    for name,t in tables.items():
        for c in t['columns']:
            rule=c['check']
            if not rule:continue
            layer='Same-row CHECK'
            note='Use literal domains/ranges or same-row expressions. '
            if c['null']=='Y':note+='Optional values use IS NULL OR valid_value; a conditional required value also needs an explicit IS NOT NULL arm. '
            if rule=='as above':note+='Expand the paired rule, never seed this phrase as SQL. '
            if 'status list' in rule or 'same list' in rule:note+='Copy the literal allowed status list from the referenced model definition; no lookup subquery in CHECK. '
            if any(x in rule for x in ['no sensitive values','no sensitive']):
                layer='CHECK plus procedure/trigger';note+='ISJSON validates syntax only; the trusted writer must whitelist fields and remove sensitive values.'
            if name=='TestDrive' and c['name']=='driving_licence_enc':
                layer='CHECK plus workflow procedure';note='Row CHECK requires the value in InProgress. The once-started retention rule needs the workflow guard to compare old/new state. Validate the licence input before encryption.'
            if name=='ApprovalAction' and c['name']=='acted_by_user_id':
                layer='FK plus trusted procedure';note='Validate referenced AppUser and authenticated/system provenance. NULL is not proof of a system action.'
            if (name,c['name']) in [('Payment','instrument_ref'),('StatusTransition','performed_by')]:
                layer='Descriptive/procedure input';note='This describes content, not an enforceable CHECK expression. Validate against the trusted operation and do not build dynamic SQL from it.'
            if name=='FinancialTransaction' and c['name']=='direction':
                layer='CHECK plus reversal trigger';note='CHECK allowed directions and base category/direction when reverses_txn_id IS NULL. Reversal direction and amount require reading the original row in a trigger/procedure.'
            if c['name'] in ('cnic_hash','lease_reference_hash'):
                note+='Length/hex formatting is a row check; ciphertext/hash agreement and plaintext format require the encrypting procedure.'
            if c['name'] in ('ended_at','received_at','completed_at','closed_at','executed_at'):
                note+='If the event time exists, explicitly require its nullable predecessor before comparing dates. State-dependent event presence is checked by workflow procedures/guards.'
            rows.append(dict(table=name,column=c['name'],declared_rule=rule,layer=layer,implementation=note.strip()))
    out='''# BR43 and attribute constraint audit

We reviewed every nonempty physical-column condition in the dictionary. This inventory is implementation guidance, not executed DDL. Bare descriptions such as as above, same status list, name of a procedure, and copied from another row must never be emitted as SQL expressions without expansion. We retain the same tables, columns, types, keys and FK structure.

## SQL Server NULL semantics

A CHECK rejects FALSE; TRUE and UNKNOWN pass. Therefore CHECK(end >= start) alone allows end to be present while a nullable start is NULL. A required-when condition must use IS NOT NULL explicitly. Enum and positivity checks on optional values permit NULL deliberately unless a separate presence rule requires a value. Foreign keys also permit NULL deliberately; a nullable compound FK is not proof that every component is present.

The following are predicate specifications for future DDL, not statements executed in this phase:

| Rule family | Explicit same-row predicate or required expansion |
|---|---|
| Optional numeric or enum | x IS NULL OR x > 0, x >= 0, or x IN (literal domain), as the field requires. Do not replace each field's actual threshold with a generic positive rule. |
| Required when condition P | NOT P OR x IS NOT NULL. Use a non-NULL discriminator or explicitly define its NULL case. |
| Present only when P | x IS NULL OR P. This alone does not require x when P is true. |
| Present exactly when P | (P AND x IS NOT NULL) OR (NOT P AND x IS NULL). Add the literal value-domain check separately. |
| Optional end after nullable start | end IS NULL OR (start IS NOT NULL AND end >= start). Keep > instead of >= where specified. |
| Exactly one source | (a IS NOT NULL AND b IS NULL) OR (a IS NULL AND b IS NOT NULL). Reject both NULL and both non-NULL. Applies to Invoice booking/job and procurement line item/variant. |
| CustomerVehicle source | Exactly one of vehicle_id and variant_id is present; chassis_no is NULL when vehicle_id is present. It is not an independent FK. |
| Inquiry | variant_id IS NOT NULL OR inquiry_type = 'Service'; lease_preapproved = 0 OR payment_preference = 'BankLease'. lost_reason is present exactly when Lost and belongs to the allowed list. |
| Assignment | Manual requires assigned_by_user_id. outcome is present exactly when ended_at is present and belongs to its allowed list. ended_at cannot precede assigned_at. |
| Booking | cancelled_at and cancel_reason are present exactly when Cancelled. fully_paid_at is allowed only when Confirmed/Delivered; Confirmed need not already be fully paid. Payment sums and delivery readiness are cross-row rules. (trade_in_credit >= 0) AND (trade_in_valuation_id IS NOT NULL OR trade_in_credit = 0). BankLease requires a non-NULL lease_bank in the bank domain. |
| Vehicle and valuation | A non-New vehicle requires asking_price > 0. resulting_vehicle_id is permitted only when valuation status is Accepted; the transaction enforces completion of accepted trade-in intake. |
| TestDrive and job dates | ended_at requires started_at when present; odometer_end_km requires odometer_start_km and cannot be lower. ServiceJob completed_at requires started_at; closed_at requires completed_at. InProgress/WaitingParts require bay_no. Escalation > 0 requires escalated_at. |
| Transfer and procurement chronology | received_at requires dispatched_at or ordered_at respectively, and cannot precede it. Both branch IDs on a transfer differ. |
| StockMovement | Nonzero quantity; negative allowed only for Adjustment. Issue/Return require service_job_id; Purchase requires procurement_order_id; Sale requires invoice_id; transfer movements require counterpart_branch_id and transfer_ref; Adjustment requires remarks. Meaning of those references needs a trigger/procedure. |
| Alerts | Each applicable type requires its corresponding item/variant/job/inquiry reference. acknowledged_by_user_id is present exactly when acknowledged_at is present. Acknowledge time cannot precede raised_at. System actions must use a valid documented actor path too. |
| InvoiceLine | Vehicle iff vehicle_id present, Part/Accessory iff item_id present. unit_price < 0 for Discount/TradeInCredit, otherwise >= 0. quantity > 0. Never use an unconditional nonnegative-money CHECK here. |
| Payment | installment_no >= 1 when present and present exactly for Installment; approval_request_id present exactly for Refund. BankLease method iff LeaseDisbursement. LeaseDisbursement requires bank and encrypted reference; encrypted reference/hash are both present or both absent. Refund amount stays positive. |
| ApprovalRequest | Each type requires exactly its target FK. Discount requires requested_discount_pct in range and non-NULL; non-Discount requires NULL. Discount/Refund/Procurement require requested_amount > 0. Executed requires executed_at and decided_at; executed_at is absent otherwise. Cross-row policy, matching target and history are separate. |
| ApprovalAction | Rejected/Commented require comment IS NOT NULL AND LEN(LTRIM(RTRIM(comment))) > 0. The actor FK alone cannot prove an authenticated decision or block self approval. |
| Logs and JSON | RolledBack iff error_number present. ISJSON validates JSON syntax only. Old/new values and parameters may be NULL where declared; payload is NOT NULL. Trusted writers exclude secret fields. |
| Stock quantities | BranchStock quantities >= 0 and reserved <= on_hand. ServiceJobPart issued > 0, consumed >= 0, returned >= 0, consumed + returned <= issued. The nonnegative consumed guard prevents negative consumption from defeating the sum bound. |
| Customer sensitive pair | cnic_enc and cnic_hash are both NULL or both non-NULL. Validate the plaintext before producing either. Required Employee CNIC columns are both NOT NULL. |
| Reversal | reverses_txn_id IS NULL OR reverses_txn_id <> txn_id. FK checks existence, filtered unique index limits one reversal; reading original amounts/direction is cross-row enforcement. |

Do not infer new iff conditions from a one-way when or only when statement. The explicit stronger conditions above come from existing discriminator/exclusive-source rules. Workflow minimum child participation is not a CHECK, and SQL Server does not provide deferred general assertions at commit. Procedures must insert related rows in a safe order; set based triggers enforce feasible statement-level cross-row guards. Avoid requiring a parent's child to exist in an AFTER INSERT guard before its later insert in the same procedure.

## Keys, references and conditional uniqueness

All 50 primary keys and 117 FK constraints remain as reconciled in mapping.md. UNIQUE belongs in a key constraint or unique index, not a CHECK. All UNIQUE where not NULL declarations use filtered unique indexes, including the four corrected nullable 1:1 FKs. Compound natural keys remain unique as documented. AppUser.employee_id is deliberately not unique. The ServiceJob bay FK is (workshop_id,bay_no); bay_no may be NULL only outside the required active states.

Filtered unique indexes enforce one active booking per vehicle, one open assignment per inquiry, one active job per bay, one primary phone per customer, one open alert per applicable target, and pending/approved approval limits. Transfer/order approval lifetime uniqueness remains stricter than a pending-only rule. These need concurrent write tests during the transaction/trigger phases, not a cross-table CHECK.

## Deferred enforcement and encrypted input

Phase 3 implements types, NOT NULL, valid same-row CHECKs, keys, FKs and business unique indexes. Phases 6 and 7 implement and test status transitions, cross-row payment/refund totals, budget totals, stock movements and paired transfers, approval role/target matching, self approval, discriminator membership, total specialization, invoice aggregation, delivery readiness, mandatory child counts and audit/outbox propagation. Triggers must be set based and concurrency safe. Code must not claim those deferred rules are enforced merely because DDL exists.

CNIC format, mobile format, supported sensitive input shape and canonicalization are validated by trusted procedures before encryption/hash generation. A ciphertext CHECK cannot validate a plaintext CNIC or phone. Hash width/hex shape and ciphertext/hash co-presence can be checked on the stored row; matching hash to actual plaintext needs the encrypting path. Grant access to decrypting views/procedures only under the scoped PII action. Password bcrypt calculation stays in the backend with stored format checks only. No decrypting UDF or table-reading UDF is used to disguise a cross-table CHECK.

## Complete dictionary condition inventory

Each row below is one nonempty dictionary condition. FK existence and uniqueness are in the separate key inventory and are additional to a row's condition, not replaced by it.

| Table.column | Original condition | Layer | Implementation detail |
|---|---|---|---|
'''
    for r in rows:out+='| '+r['table']+'.'+r['column']+' | '+r['declared_rule']+' | '+r['layer']+' | '+r['implementation']+' |\n'
    out+='\n## Derived conceptual attributes\n\nThese are formulas, not physical CHECK constraints. The dictionary identifies which derived values are stored and therefore need refresh logic. Unstored formulas are evaluated in reads.\n\n'
    for n,e in m.entities.items():
        derived=[a.name for a in e.attrs if a.is_derived and not a.is_stored]
        if derived:out+='- '+n+': '+', '.join(derived)+'.\n'
    out+='\n## Every declared unique attribute\n\n'
    for n,t in tables.items():
        for c in t['columns']:
            if 'UNIQUE' in c['kind']:out+='- '+n+'.'+c['name']+': '+c['kind']+('. Filtered unique index WHERE '+c['name']+' IS NOT NULL.' if c['null']=='Y' else '. UNIQUE or compound UNIQUE as indicated.')+'\n'
    (ROOT/'docs/design/constraint_audit.md').write_text(out,encoding='utf-8')
    (ROOT/'docs/design/constraint_audit.json').write_text(json.dumps(rows,indent=2)+'\n',encoding='utf-8')
    print('Audited',len(rows),'nonempty dictionary conditions')
if __name__=='__main__':main()
