'use strict';

const admin = 'Administrator';
const sales = 'SalesConsultant';
const inventory = 'InventoryManager';
const workshop = 'WorkshopManager';
const finance = 'FinanceOfficer';
const all = [admin, sales, inventory, workshop, finance];

function field(name, label, type = 'id', options = {}) {
    return { name, label, type, ...options };
}
const id = field;
const big = (name, label) => field(name, label, 'big');
const text = (name, label, max, optional = false) => field(name, label, 'text', { max, optional });
const choice = (name, label, values) => field(name, label, 'choice', { values });
const money = (name, label, value) => field(name, label, 'money', { value });
const optional = (name, label) => field(name, label, 'id', { optional: true });
const branch = (name = 'branch_id', label = 'Branch') => field(name, label, 'branch');
const date = (name, label) => field(name, label, 'date');
const bit = (name, label) => field(name, label, 'bit');
const inquiry = big('inquiry_id', 'Inquiry ID');
const vehicle = id('vehicle_id', 'Vehicle ID');
const booking = id('booking_id', 'Booking ID');
const transfer = id('transfer_id', 'Vehicle transfer ID');
const approval = id('approval_request_id', 'Approval ID');
const job = id('service_job_id', 'Service job ID');
const odometer = field('odometer_km', 'Odometer (km)', 'whole', { value: 0 });
const item = id('item_id', 'Item ID');
const quantity = id('quantity', 'Quantity');
const order = id('procurement_order_id', 'Order ID');
const receiptLine = [order, id('line_no', 'Line number'), field('expected_received', 'Already received', 'whole')];

function action(title, roles, proc, fields, output = [], fixed = {}) {
    return { title, roles, proc, fields, output, fixed };
}

const actions = {
    'tradein-valuation': action('Record trade-in valuation', [admin, sales], 'RecordTradeInValuation', [
        inquiry, text('registration_no', 'Registration number (e.g. ABC-1234)', 15), text('chassis_no', 'Chassis number (11 to 17 characters)', 17),
        id('model_year', 'Model year'), odometer, choice('condition_grade', 'Condition grade', ['A','B','C','D']),
        money('offered_price', 'Offered price (PKR)'), money('internal_market_value', 'Internal valuation (PKR)'),
        date('valid_until', 'Offer expiry')
    ], [['valuation_id', 'id']]),
    'tradein-accept': action('Accept trade-in into stock', [admin, inventory], 'AcceptTradeIn', [
        id('valuation_id', 'Valuation ID'), text('engine_no', 'Engine number', 20), text('colour', 'Colour', 30),
        text('registration_city', 'Registration city', 40), money('asking_price', 'Asking price (PKR)')
    ], [['vehicle_id', 'id']]),
    negotiate: action('Start negotiation', [admin, sales], 'UpdateInquiryStatus', [inquiry]),
    'lose-lead': action('Mark inquiry lost', [admin, sales], 'UpdateInquiryStatus', [
        inquiry, choice('lost_reason', 'Lost reason', ['PriceTooHigh','BoughtElsewhere','FinancingRejected','NoResponse','ChangedMind','StockUnavailable','Other'])
    ]),
    'reconcile-part': action('Record consumed and returned parts', [admin, workshop], 'ReconcileJobPart', [
        job, item, field('consumed', 'Consumed quantity', 'whole', {value: 0}), field('returned', 'Returned quantity', 'whole', {value: 0})
    ]),
    'edit-branch': action('Edit branch name', [admin], 'WebEditProfile', [
        id('profile_id', 'Branch ID'), text('name', 'Branch name', 100)
    ]),
    'edit-employee': action('Edit employee name', [admin], 'WebEditProfile', [
        id('profile_id', 'Employee ID'), text('name', 'First name', 50), text('last_name', 'Last name', 50)
    ]),
    inquiry: action('New inquiry', [admin, sales, workshop], 'CreateInquiry', [
        id('customer_id', 'Customer ID'), branch(), optional('variant_id', 'Variant ID (required for sales)'),
        choice('inquiry_type', 'Inquiry type', ['Purchase', 'TestDrive', 'TradeIn', 'Service']),
        choice('channel', 'Channel', ['WalkIn', 'Website', 'MobileApp', 'CallCentre']),
        choice('payment_preference', 'Payment preference', ['Undecided', 'Cash', 'BankLease', 'Installment']),
        field('budget_pkr', 'Budget (PKR)', 'money', { optional: true })
    ], [['inquiry_id', 'big']]),
    assign: action('Assign sales consultant', [admin], 'AssignConsultant', [inquiry, branch()], [['assignment_id', 'id']]),
    contact: action('Mark inquiry contacted', [admin, sales, workshop], 'WebContactInquiry', [inquiry]),
    schedule: action('Schedule test drive', [admin, sales], 'WebScheduleTestDrive', [
        inquiry, vehicle, date('scheduled_at', 'Scheduled time')
    ], [['test_drive_id', 'id']]),
    start: action('Start test drive', [admin, sales], 'WebUpdateTestDrive', [
        id('test_drive_id', 'Test drive ID'), odometer, field('licence', 'Driving licence number', 'secret', { max: 40 })
    ], [], { start: true }),
    complete: action('Complete test drive', [admin, sales], 'WebUpdateTestDrive', [
        id('test_drive_id', 'Test drive ID'), odometer
    ], [], { start: false }),
    booking: action('Book vehicle', [admin, sales], 'BookVehicle', [
        inquiry, vehicle, branch('branch_id', 'Selling branch'), text('booking_no', 'Booking reference (BK-YYYY-…)', 20),
        money('agreed_price', 'Offer price (PKR)'), money('discount_amount', 'Discount (PKR)', 0),
        choice('payment_mode', 'Payment mode', ['Cash', 'BankLease', 'Installment']),
        field('lease_bank', 'Lease bank', 'choice', { optional: true, values: ['Meezan', 'HBL', 'MCB', 'BankAlfalah', 'UBL'] })
    ], [['booking_id', 'id']]),
    delivery: action('Deliver vehicle', [admin, sales], 'WebDeliverBooking', [
        booking, bit('documents_handed', 'Documents handed over'), odometer, text('registration_no', 'Registration number (e.g. ABC-1234)', 15, true)
    ], [['delivery_id', 'id'], ['customer_vehicle_id', 'id']]),
    discount: action('Request a discount', [admin, sales], 'RequestDiscount', [
        booking, money('discount_amount', 'Discount (PKR)'), text('reason', 'Reason', 500)
    ], [['approval_request_id', 'id']]),
    refund: action('Cancel booking or request refund', [admin, sales, finance], 'CancelBooking', [
        booking, choice('reason', 'Reason', ['CustomerRequest', 'FinancingRejected', 'DiscountRejected', 'Other'])
    ], [['approval_request_id', 'id']]),
    'vehicle-transfer': action('Request vehicle transfer', [admin, sales, inventory], 'RequestTransfer', [
        vehicle, branch('from_branch_id', 'Origin branch'), branch('to_branch_id', 'Destination branch'),
        optional('booking_id', 'Linked booking ID'), money('transport_cost', 'Transport cost (PKR)', 0), text('reason', 'Reason', 200)
    ], [['transfer_id', 'id']]),
    dispatch: action('Dispatch vehicle transfer', [admin, inventory], 'DispatchTransfer', [transfer, text('carrier', 'Carrier', 60)]),
    receive: action('Receive vehicle transfer', [admin, inventory], 'ReceiveTransfer', [transfer]),
    'parts-transfer': action('Transfer parts or accessories', [admin, inventory], 'WebTransferParts', [
        item, branch('from_branch_id', 'Origin branch'), branch('to_branch_id', 'Destination branch'), quantity,
        field('transfer_ref', 'Transfer reference', 'uuid')
    ]),
    'parts-draft': action('Draft parts order', [admin, inventory], 'WebCreatePartsOrder', [
        text('po_no', 'Order reference (PO-…)', 20), id('supplier_id', 'Supplier ID'), branch(), item, quantity,
        money('unit_cost', 'Unit cost (PKR)')
    ], [['procurement_order_id', 'id']]),
    'parts-request': action('Submit parts request for approval', [admin, inventory], 'WebRequestPartsOrder', [
        order, text('reason', 'Reason', 500)
    ], [['approval_request_id', 'id']]),
    'parts-receive': action('Receive stock', [admin, inventory], 'ReceiveProcurement', [
        ...receiptLine, quantity
    ]),
    'vehicle-receive': action('Receive vehicle', [admin, inventory], 'ReceiveProcurement', [
        ...receiptLine, text('chassis_no', 'Chassis or VIN', 17), text('engine_no', 'Engine number', 20),
        text('colour', 'Colour', 30), id('model_year', 'Model year')
    ]),
    'service-job': action('Open service job', [admin, workshop], 'OpenServiceJob', [
        id('customer_vehicle_id', 'Customer vehicle ID'), branch('branch_id', 'Preferred branch'),
        text('job_no', 'Job reference (JC-…)', 20), choice('job_type', 'Job type', ['Periodic', 'Repair', 'Warranty', 'Accident']),
        choice('priority', 'Priority', ['Normal', 'Urgent']), odometer, date('promised_at', 'Promised time'), text('complaint', 'Complaint or work needed', 500),
        field('inquiry_id', 'Service inquiry ID', 'big', { optional: true })
    ], [['service_job_id', 'id']]),
    'issue-part': action('Issue a part to a service job', [admin, workshop], 'IssuePart', [
        job, item, quantity, money('unit_price', 'Unit price (PKR)')
    ]),
    escalate: action('Escalate overdue service job', [admin, workshop], 'EscalateOverdueJobs', [job]),
    payment: action('Record payment', [admin, finance], 'RecordPayment', [
        text('receipt_no', 'Receipt reference (RCP-…)', 25), optional('booking_id', 'Booking ID'), optional('service_job_id', 'Service job ID'),
        choice('payment_type', 'Payment type', ['Advance', 'Full', 'Installment', 'LeaseDisbursement', 'ServiceBill']),
        choice('method', 'Method', ['Cash', 'BankTransfer', 'Card', 'Cheque', 'PayOrder', 'BankLease']),
        money('amount', 'Amount (PKR)'), text('instrument_ref', 'Instrument reference', 30, true), optional('installment_no', 'Installment number'),
        field('lease_reference', 'Lease reference', 'secret', { max: 100, optional: true })
    ], [['payment_id', 'id']]),
    expense: action('Record expense', [admin, finance], 'RecordExpense', [
        branch(), choice('category', 'Category', ['Other', 'Transport', 'WorkshopCost', 'Commission']),
        money('amount', 'Amount (PKR)'), text('description', 'Description', 200), optional('employee_id', 'Commission recipient employee ID')
    ], [['txn_id', 'big']]),
    approve: action('Approve request', [admin, finance, inventory], 'DecideApproval', [approval, text('comment', 'Comment', 500, true)], [], { approve: true }),
    reject: action('Reject request', [admin, finance, inventory], 'DecideApproval', [approval, text('comment', 'Reason for rejection', 500)], [], { approve: false }),
    execute: action('Execute approved request', [admin, finance, inventory], 'ExecuteApproval', [approval])
};

const areas = {
    'mis-replenish': { title: 'Inventory replenishment', roles: [admin, inventory], group: 'Decision Support Centre' },
    'mis-reconcile': { title: 'Financial reconciliation', roles: [admin, finance], group: 'Decision Support Centre' },
    tradeins: { title: 'Trade-in valuations', roles: [admin, sales, inventory], group: 'Sales' },
    'job-parts': { title: 'Job parts', roles: [admin, workshop], group: 'Service' },
    vehicles: { title: 'Available vehicles', roles: all, group: 'Inventory', live: true },
    stock: { title: 'Parts and accessories', roles: [admin, inventory, workshop], group: 'Inventory', live: true, chart: 'available_qty' },
    'stock-movements': { title: 'Stock movements', roles: [admin, inventory], group: 'Inventory' },
    'stock-alerts': { title: 'Reorder alerts', roles: [admin, inventory], group: 'Inventory' },
    transfers: { title: 'Vehicle transfers', roles: [admin, sales, inventory], group: 'Inventory' },
    procurement: { title: 'Procurement orders', roles: [admin, finance, inventory], group: 'Inventory' },
    suppliers: { title: 'Parts suppliers', roles: [admin, finance, inventory], group: 'Inventory' },
    leads: { title: 'Open inquiries', roles: [admin, sales, workshop], group: 'Sales' },
    bookings: { title: 'Bookings', roles: [admin, sales, inventory, finance], group: 'Sales' },
    drives: { title: 'Test drives', roles: [admin, sales], group: 'Sales' },
    jobs: { title: 'Workshop board', roles: [admin, workshop], group: 'Service', live: true },
    bays: { title: 'Service bays', roles: [admin, workshop], group: 'Service', live: true },
    invoices: { title: 'Invoices', roles: [admin, sales, workshop, finance], group: 'Finance' },
    'invoice-lines': { title: 'Invoice details', roles: [admin, sales, workshop, finance], group: 'Finance' },
    ledger: { title: 'Monthly ledger', roles: [admin, finance], group: 'Finance', chart: 'inflow_pkr' },
    'sales-report': { title: 'Sales by branch and model', roles: [admin, finance], group: 'Sales', chart: 'delivered_sales' },
    'mis-sales': { title: 'Sales performance', roles: [admin, finance], group: 'MIS reports' },
    'mis-inventory': { title: 'Inventory and ageing', roles: [admin, finance, inventory], group: 'MIS reports' },
    'mis-leads': { title: 'Lead response and delivery', roles: [admin, finance], group: 'MIS reports' },
    'mis-finance': { title: 'Financial management', roles: [admin, finance], group: 'MIS reports' },
    'mis-approvals': { title: 'Approval workflow', roles: [admin, finance, inventory], group: 'MIS reports' },
    'my-sales': { title: 'My sales', roles: [sales], group: 'Sales', chart: 'delivered_sales' },
    approvals: { title: 'Approval queue', roles: all, group: 'Approvals' },
    'approval-history': { title: 'Approval history', roles: all, group: 'Approvals' },
    variants: { title: 'Variant catalogue', roles: all, group: 'Inventory' },
    staff: { title: 'Staff accounts', roles: [admin], group: 'Administration' },
    employees: { title: 'Employee register', roles: [admin], group: 'Administration' },
    'branch-register': { title: 'Branch register', roles: [admin], group: 'Administration' },
    audit: { title: 'Audit history', roles: [admin], group: 'Administration' }
};

const home = { [admin]: 'sales-report', [sales]: 'leads', [inventory]: 'stock', [workshop]: 'jobs', [finance]: 'ledger' };
const actionGroups = {
    Administration: ['edit-branch','edit-employee'],
    Sales: ['inquiry','assign','contact','schedule','start','complete','booking','delivery','discount','refund','negotiate','lose-lead','tradein-valuation','tradein-accept'],
    Inventory: ['vehicle-transfer','dispatch','receive','parts-transfer','parts-draft','parts-request','parts-receive','vehicle-receive'],
    Service: ['service-job','issue-part','reconcile-part','escalate'],
    Finance: ['payment','expense'],
    Approvals: ['approve','reject','execute']
};

function navigation(role) {
    const visible = (entries) => Object.entries(entries).filter(([, entry]) => entry.roles.includes(role));
    return {
        home: home[role],
        areas: visible(areas).map(([key, { title, group, live, chart }]) => ({ key, title, group, live, chart })),
        actions: Object.entries(actionGroups).flatMap(([group, keys]) => keys
            .filter(key => actions[key].roles.includes(role))
            .map(key => ({ key, group, title: actions[key].title, fields: actions[key].fields })))
    };
}

module.exports = { actions, areas, navigation };
