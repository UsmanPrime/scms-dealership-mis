'use strict';

const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { randomUUID } = require('node:crypto');
const sql = require('../tools/bench/node_modules/mssql/msnodesqlv8');

const database = 'ScmsDB_WebVerify';
const instance = 'localhost\\SCMS2022';
const origin = 'http://127.0.0.1:3080';
const accounts = Object.fromEntries([...readFileSync(join(__dirname, '../docs/credentials.md'), 'utf8')
    .matchAll(/^\| `(demo[.\w]+)` \| (\w+) \| `([\w-]+)` \|/gm)]
    .map(([, username, role, password]) => [username, { role, password }]));
const forbidden = /password_hash|purchase_cost|unit_cost|profit_margin|cnic|phone|address|driving_licence|lease_reference|instrument_ref/i;

async function request(path, { cookie, body, originHeader = origin, status = 200 } = {}) {
    const headers = {};
    if (cookie) headers.Cookie = cookie;
    if (body) Object.assign(headers, { 'Content-Type': 'application/json', Origin: originHeader });
    const response = await fetch(origin + path, { headers, ...(body ? { method: 'POST', body: JSON.stringify(body) } : {}) });
    const data = await response.json();
    const code = Number.isInteger(data.code) ? ' (SQL ' + data.code + ')' : '';
    assert.equal(response.status, status, path + ' returned HTTP ' + response.status + code + ', expected ' + status + '.');
    if (path !== '/api/me') assert.ok(!forbidden.test(JSON.stringify(data)), path + ' exposed a restricted field.');
    return { data, cookie: response.headers.get('set-cookie') };
}

async function login(username) {
    const result = await request('/api/login', { body: { username, password: accounts[username].password } });
    assert.ok(result.cookie && /HttpOnly; SameSite=Strict/.test(result.cookie), 'Missing session cookie protections.');
    const cookie = result.cookie.split(';')[0];
    const { data } = await request('/api/me', { cookie });
    assert.equal(data.role, accounts[username].role);
    return { cookie, me: data };
}

function act(actor, key, body, status = 200) {
    return request('/api/actions/' + key, { cookie: actor.cookie, body, status });
}

async function rows(actor, key, query = '') {
    return (await request('/api/data/' + key + query, { cookie: actor.cookie })).data.rows;
}

async function verify() {
    const inspection = await new sql.ConnectionPool({
        connectionString: `Driver={ODBC Driver 18 for SQL Server};Server=lpc:${instance};Database=${database};Trusted_Connection=Yes;Encrypt=Yes;TrustServerCertificate=Yes`,
        pool: { min: 0, max: 1 }
    }).connect();
    const query = async (source, bind) => {
        const statement = inspection.request();
        bind?.(statement);
        return (await statement.query(source)).recordset;
    };
    async function withFixtureLogin(template, employee, run) {
        const alias = 'verify.' + randomUUID().replaceAll('-', '');
        const bindAlias = statement => statement.input('alias', sql.VarChar(40), alias);
        await query(`
            INSERT dbo.AppUser (username,password_hash,employee_id,role_id)
            SELECT @alias,password_hash,COALESCE(@employee,employee_id),role_id FROM dbo.AppUser WHERE username=@template;
        `, statement => bindAlias(statement).input('employee', sql.Int, employee).input('template', sql.VarChar(40), template));
        accounts[alias] = accounts[template];
        try {
            const account = await login(alias);
            assert.equal(account.me.username, alias);
            await run(account);
            await request('/api/logout', { cookie: account.cookie, body: {} });
        } finally {
            delete accounts[alias];
            // Keep the disabled actor for any audit or transaction log references.
            await query('UPDATE dbo.AppUser SET is_active=0 WHERE username=@alias;', bindAlias);
        }
    }
    try {
        const [target] = await query('SELECT DB_NAME() AS database_name;');
        assert.equal(target.database_name, database);
        const document = await fetch(origin);
        assert.equal(document.status, 200);
        assert.match(await document.text(), /Staff sign in/);
        await request('/api/data/vehicles', { status: 401 });
        await request('/api/login', { body: { username: 'demo.admin', password: 'wrong password' }, status: 401 });
        await request('/api/login', { body: { username: 'demo.unknown', password: 'wrong password' }, status: 401 });

        const admin = await login('demo.admin');
        const sales = await login('demo.sales');
        const stock = await login('demo.inventory');
        const finance = await login('demo.finance');
        const workshop = await login('demo.workshop');
        const otherWorkshop = await login('demo.workshop.peshawar');
        for (const username of ['demo.sales.training', 'demo.sales.lahore', 'demo.sales.rawalpindi']) await login(username);
        assert.equal(Object.keys(accounts).length, 9);
        assert.ok(sales.me.areas.some(area => area.key === 'leads'));
        assert.ok(sales.me.actions.every(action => action.key !== 'payment'));
        assert.ok(workshop.me.areas.every(area => area.key !== 'ledger'));
        assert.ok(finance.me.actions.some(action => action.key === 'payment'));
        assert.ok(stock.me.actions.some(action => action.key === 'parts-transfer'));
        await request('/api/data/ledger', { cookie: sales.cookie, status: 403 });
        await request('/api/data/staff', { cookie: sales.cookie, status: 403 });
        await request('/api/data/audit', { cookie: finance.cookie, status: 403 });
        await act(sales, 'payment', {}, 403);
        await request('/api/actions/inquiry', { cookie: sales.cookie, body: {}, originHeader: 'https://example.com', status: 403 });
        await act(sales, 'inquiry', { role: 'Administrator' }, 422);
        await act(sales, 'booking', { inquiry_id: 'bad-id' }, 422);
        await request('/database.js', { status: 404 });
        console.log('PASS login for nine demo accounts, bad passwords, role navigation, API denials, origin and input validation');

        const firstJobs = await rows(workshop, 'jobs');
        const otherJobs = await rows(otherWorkshop, 'jobs');
        assert.notEqual(workshop.me.branchId, otherWorkshop.me.branchId);
        const counts = await query(`SELECT w.branch_id,COUNT(*) AS total FROM dbo.ServiceJob j JOIN dbo.Workshop w
            ON w.workshop_id=j.workshop_id WHERE j.status IN ('Queued','InProgress','WaitingParts') GROUP BY w.branch_id;`);
        assert.ok(firstJobs.length === Math.min(50, counts.find(row => row.branch_id === workshop.me.branchId)?.total || 0)
            && firstJobs.every(job => job.branch_id === workshop.me.branchId),
            `Workshop ${workshop.me.branchId}. API branches ${firstJobs.map(job => job.branch_id)}. SQL counts ${JSON.stringify(counts)}.`);
        assert.ok(otherJobs.length && otherJobs.every(job => job.branch_id === otherWorkshop.me.branchId),
            `Workshop ${otherWorkshop.me.branchId}. API branches ${otherJobs.map(job => job.branch_id)}. SQL counts ${JSON.stringify(counts)}.`);
        assert.deepEqual(await rows(workshop, 'jobs', '?branch=' + otherWorkshop.me.branchId), []);
        assert.deepEqual(await rows(otherWorkshop, 'jobs', '?branch=' + workshop.me.branchId), []);
        assert.deepEqual(await rows(workshop, 'jobs'), firstJobs);
        assert.ok((await rows(finance, 'ledger')).length);
        assert.ok((await rows(admin, 'sales-report')).length);
        assert.ok((await rows(stock, 'stock')).length);
        assert.ok((await rows(admin, 'staff')).length);
        assert.ok((await rows(admin, 'branch-register')).length);
        await rows(admin, 'audit');
        await rows(sales, 'my-sales');
        assert.ok((await rows(otherWorkshop, 'bays')).every(bay => bay.branch_id === otherWorkshop.me.branchId));
        assert.deepEqual(await rows(otherWorkshop, 'bays', '?branch=' + workshop.me.branchId), []);
        assert.ok((await rows(stock, 'stock-alerts')).every(alert => ['LowStock', 'LowVehicleStock'].includes(alert.alert_type)));
        await rows(stock, 'stock-movements');
        console.log('PASS sequential workshop branch isolation and SQL-backed dashboard data through HTTP');

        const [fixture] = await query(`
            SELECT TOP (1) v.vehicle_id,v.variant_id,v.current_branch_id AS branch_id,
                CONVERT(varchar(30),COALESCE(v.asking_price,va.list_price)) AS price,
                (SELECT MIN(customer_id) FROM dbo.Customer WHERE cnic_hash IS NOT NULL) AS customer_id
            FROM dbo.Vehicle v JOIN dbo.Variant va ON va.variant_id=v.variant_id
            JOIN dbo.Branch b ON b.branch_id=v.current_branch_id AND b.branch_type='Showroom' AND b.is_active=1
            WHERE v.status='Available' AND COALESCE(v.asking_price,va.list_price)>=500000
              AND EXISTS (
                SELECT 1 FROM dbo.SalesConsultant s JOIN dbo.Employee e ON e.employee_id=s.employee_id
                WHERE e.branch_id=b.branch_id AND e.is_active=1 AND s.availability_status IN ('Available','Completed','Assigned')
                  AND (SELECT COUNT(*) FROM dbo.ConsultantAssignment a WHERE a.consultant_id=s.employee_id AND a.ended_at IS NULL)<s.max_open_leads
              )
              AND NOT EXISTS (SELECT 1 FROM dbo.VehicleTransfer t WHERE t.vehicle_id=v.vehicle_id AND t.status IN ('Requested','Approved','Dispatched'))
            ORDER BY CASE WHEN b.branch_id=${sales.me.branchId} THEN 0 ELSE 1 END,v.vehicle_id;
        `);
        assert.ok(fixture, 'An available vehicle and eligible consultant are required.');
        const string = String;
        const tag = randomUUID().slice(0, 8);
        const inquiryBody = {
            customer_id: string(fixture.customer_id), branch_id: string(fixture.branch_id),
            variant_id: string(fixture.variant_id), inquiry_type: 'Purchase', channel: 'WalkIn', payment_preference: 'BankLease'
        };
        async function createLead(navigateAs) {
            const { data: { result } } = await act(sales, 'inquiry', inquiryBody);
            const inquiry_id = string(result.inquiry_id);
            const assignment = await act(admin, 'assign', { inquiry_id, branch_id: inquiryBody.branch_id });
            assert.ok(assignment.data.result.assignment_id);
            await act(navigateAs, 'contact', { inquiry_id });
            return inquiry_id;
        }
        const inquiry_id = await createLead(admin);
        const { data: { result: drive } } = await act(admin, 'schedule', {
            inquiry_id, vehicle_id: string(fixture.vehicle_id), scheduled_at: new Date(Date.now() + 7200000).toISOString()
        });
        assert.equal((await rows(admin, 'drives', '?search=' + inquiry_id))[0].status, 'Scheduled');
        const test_drive_id = string(drive.test_drive_id);
        await act(admin, 'complete', { test_drive_id, odometer_km: '12' }, 409);
        await act(admin, 'start', { test_drive_id, odometer_km: '10', licence: 'SCMS-TEST-' + tag });
        await act(admin, 'complete', { test_drive_id, odometer_km: '12' });
        assert.equal((await rows(admin, 'drives', '?search=' + inquiry_id))[0].status, 'Completed');
        const { data: { result: booked } } = await act(admin, 'booking', {
            inquiry_id, vehicle_id: string(fixture.vehicle_id), branch_id: inquiryBody.branch_id,
            booking_no: 'BK-2026-' + tag, agreed_price: fixture.price, discount_amount: '0', payment_mode: 'BankLease', lease_bank: 'Meezan'
        });
        const booking_id = string(booked.booking_id);
        assert.ok((await rows(sales, 'vehicles', '?search=' + fixture.vehicle_id)).every(row => row.vehicle_id !== fixture.vehicle_id));
        const anotherInquiry = await createLead(admin);
        const unavailable = await act(admin, 'booking', {
            inquiry_id: anotherInquiry, vehicle_id: string(fixture.vehicle_id), branch_id: inquiryBody.branch_id,
            booking_no: 'BK-2026-' + tag + 'b', agreed_price: fixture.price, discount_amount: '0', payment_mode: 'Cash'
        }, 409);
        assert.equal(unavailable.data.code, 50010);
        await act(admin, 'delivery', { booking_id, documents_handed: true, odometer_km: '12' }, 409);
        const [owner] = await query('SELECT consultant_id FROM dbo.Booking WHERE booking_id=@booking;',
            statement => statement.input('booking', sql.Int, Number(booking_id)));
        const fullCents = Math.round(Number(fixture.price) * 100);
        const discountCents = Math.ceil(fullCents * 16 / 100);
        const pkr = cents => (cents / 100).toFixed(2);
        let discountId;
        await withFixtureLogin('demo.sales', owner.consultant_id, async consultant => {
            discountId = string((await act(consultant, 'discount', {
                booking_id, discount_amount: pkr(discountCents), reason: 'SCMS demo offer reviewed by the sales manager'
            })).data.result.approval_request_id);
        });
        await act(admin, 'approve', { approval_request_id: discountId });
        assert.ok((await rows(admin, 'approval-history', '?search=' + discountId)).some(row => row.action === 'Executed'));
        assert.ok((await rows(admin, 'audit', '?search=ApprovalRequest')).some(row => row.key_value === discountId));
        const net = fullCents - discountCents;
        const advance = Math.max(10000000, Math.ceil(net / 10));
        const advanceBody = { booking_id, receipt_no: 'RCP-' + tag + '-A', payment_type: 'Advance', method: 'Cash', amount: pkr(advance) };
        const advanceId = (await act(finance, 'payment', advanceBody)).data.result.payment_id;
        assert.equal((await rows(finance, 'invoices', '?search=' + booking_id))[0].status, 'PartPaid');
        await act(admin, 'delivery', { booking_id, documents_handed: true, odometer_km: '12' }, 409);
        const pay = { booking_id, receipt_no: 'RCP-' + tag + '-L', payment_type: 'LeaseDisbursement', method: 'BankLease',
            amount: pkr(net - advance), lease_reference: 'SCMS-VERIFY-' + tag };
        const invalidPayment = await act(finance, 'payment', { ...pay, amount: '0' }, 422);
        assert.equal(invalidPayment.data.code, 50013);
        const payment = (await act(finance, 'payment', pay)).data.result.payment_id;
        assert.equal((await act(finance, 'payment', pay)).data.result.payment_id, payment);
        const conflicting = await act(finance, 'payment', { ...pay, amount: pkr(net - advance - 1) }, 409);
        assert.equal(conflicting.data.code, 50022);
        const invoice = (await rows(finance, 'invoices', '?search=' + booking_id))[0];
        assert.equal(invoice.status, 'Paid');
        assert.equal(Math.round(Number(invoice.total_amount) * 100), net);
        const invoiceLines = await rows(finance, 'invoice-lines', '?search=' + invoice.invoice_id);
        assert.equal(invoiceLines.reduce((amount, line) => amount + Math.round(line.line_total_pkr * 100), 0), net);
        const [ledger] = await query(`
            SELECT COUNT(*) AS postings,SUM(amount) AS amount
            FROM dbo.FinancialTransaction WHERE payment_id IN (@advance,@settlement) AND direction='In';
        `, statement => statement.input('advance', sql.Int, Number(advanceId)).input('settlement', sql.Int, Number(payment)));
        assert.equal(ledger.postings, 2);
        assert.equal(Math.round(Number(ledger.amount) * 100), net);
        const { data: { result: delivery } } = await act(admin, 'delivery', { booking_id, documents_handed: true, odometer_km: '12' });
        assert.equal((await rows(admin, 'bookings', '?search=' + booking_id))[0].status, 'Delivered');
        const { data: { result: service } } = await act(otherWorkshop, 'service-job', {
            customer_vehicle_id: string(delivery.customer_vehicle_id), branch_id: string(otherWorkshop.me.branchId),
            job_no: 'JC-' + tag, job_type: 'Periodic', priority: 'Normal', odometer_km: '12',
            promised_at: new Date(Date.now() + 86400000).toISOString(), complaint: 'Delivery follow-up inspection'
        });
        const [serviceLink] = await query(`SELECT j.customer_vehicle_id,cv.vehicle_id FROM dbo.ServiceJob j
            JOIN dbo.CustomerVehicle cv ON cv.customer_vehicle_id=j.customer_vehicle_id
            WHERE j.service_job_id=${Number(service.service_job_id)};`);
        assert.equal(serviceLink.vehicle_id, fixture.vehicle_id);
        assert.equal(serviceLink.customer_vehicle_id, delivery.customer_vehicle_id);
        console.log('PASS inquiry, assignment, test drive, booking, approved discount, advance, lease settlement, delivery and service. Two payments produced two ledger entries.');

        const [activeJob] = await query(`
            SELECT TOP (1) j.service_job_id,j.job_type,w.branch_id FROM dbo.ServiceJob j
            JOIN dbo.Workshop w ON w.workshop_id=j.workshop_id
            WHERE w.branch_id=@branch AND j.status IN ('InProgress','WaitingParts')
              AND (j.service_job_id=@job OR (j.job_no LIKE 'JC-%' AND j.complaint=N'Delivery follow-up inspection'))
            ORDER BY CASE WHEN j.service_job_id=@job THEN 0 ELSE 1 END,j.service_job_id DESC;
        `, statement => statement.input('branch', sql.Int, otherWorkshop.me.branchId).input('job', sql.Int, Number(service.service_job_id)));
        assert.ok(activeJob, 'Expected an active tagged job for the part issue fixture.');
        assert.equal(activeJob.branch_id, otherWorkshop.me.branchId);
        const [issue] = await query(`SELECT TOP (1) s.item_id FROM dbo.BranchStock s
            JOIN dbo.Part p ON p.item_id=s.item_id
            JOIN dbo.InventoryItem i ON i.item_id=s.item_id AND i.is_active=1
            WHERE s.branch_id=@branch AND s.qty_on_hand-s.qty_reserved>=1
              AND NOT EXISTS (SELECT 1 FROM dbo.ServiceJobPart j WHERE j.service_job_id=@job AND j.item_id=s.item_id)
            ORDER BY s.item_id;`, statement => statement.input('branch', sql.Int, otherWorkshop.me.branchId)
            .input('job', sql.Int, Number(activeJob.service_job_id)));
        assert.ok(issue, 'Expected an unused in-stock part for the selected job.');
        const issueBody = { service_job_id: string(activeJob.service_job_id), item_id: string(issue.item_id), quantity: '1', unit_price: '0' };
        const crossBranch = await act(workshop, 'issue-part', issueBody, 403);
        assert.equal(crossBranch.data.code, 50012);
        const issueShort = await act(otherWorkshop, 'issue-part', { ...issueBody, quantity: '2147483647' }, 409);
        assert.equal(issueShort.data.code, 50020);
        await act(otherWorkshop, 'issue-part', issueBody);
        await act(otherWorkshop, 'issue-part', issueBody);
        const [issueHistory] = await query(`SELECT COUNT(*) AS movements FROM dbo.StockMovement
            WHERE service_job_id=${Number(activeJob.service_job_id)} AND item_id=${Number(issue.item_id)} AND movement_type='Issue';`);
        assert.equal(issueHistory.movements, 1);
        console.log('PASS part issue, cross-branch write denial, insufficient stock and one issue movement on retry');

        const [part] = await query(`SELECT TOP (1) s.branch_id,s.item_id,s.qty_on_hand,s.qty_reserved
            FROM dbo.BranchStock s JOIN dbo.InventoryItem i ON i.item_id=s.item_id AND i.is_active=1
            WHERE s.qty_on_hand-s.qty_reserved BETWEEN 2 AND s.reorder_level+1 ORDER BY s.branch_id,s.item_id;`);
        assert.ok(part, 'A transferable stock item near its reorder threshold is required.');
        const [destination] = await query(`SELECT TOP (1) branch_id FROM dbo.Branch WHERE is_active=1 AND branch_id<>${Number(part.branch_id)} ORDER BY branch_id;`);
        const partBody = { item_id: string(part.item_id), from_branch_id: string(part.branch_id),
            to_branch_id: string(destination.branch_id), quantity: '1', transfer_ref: randomUUID() };
        const stockRow = async actor => (await rows(actor, 'stock', `?branch=${part.branch_id}&search=${part.item_id}`))[0];
        const destinationStock = async () => (await rows(stock, 'stock', `?branch=${destination.branch_id}&search=${part.item_id}`))[0]?.qty_on_hand || 0;
        const destinationBefore = await destinationStock();
        assert.equal((await stockRow(stock)).qty_on_hand, part.qty_on_hand);
        const insufficient = await act(stock, 'parts-transfer', { ...partBody, quantity: '2147483647' }, 409);
        assert.equal(insufficient.data.code, 50030);
        await act(stock, 'parts-transfer', partBody);
        await act(stock, 'parts-transfer', partBody);
        assert.equal((await stockRow(stock)).qty_on_hand, part.qty_on_hand - 1);
        assert.equal(await destinationStock(), destinationBefore + 1);
        assert.ok((await rows(stock, 'stock-alerts', `?branch=${part.branch_id}&search=${part.item_id}`))
            .some(alert => alert.alert_type === 'LowStock' && alert.item_id === part.item_id));
        const [movements] = await query(`SELECT COUNT(*) AS movements FROM dbo.StockMovement WHERE transfer_ref='${partBody.transfer_ref}';`);
        assert.equal(movements.movements, 2);
        console.log('PASS paired parts transfer, both branch balances, low-stock alert and exactly two movements after replay');

        const [car] = await query(`SELECT TOP (1) vehicle_id,current_branch_id AS branch_id FROM dbo.Vehicle v
            WHERE status='Available' AND NOT EXISTS (SELECT 1 FROM dbo.VehicleTransfer t
                WHERE t.vehicle_id=v.vehicle_id AND t.status IN ('Requested','Approved','Dispatched'))
            ORDER BY vehicle_id;`);
        const [nextBranch] = await query(`SELECT TOP (1) branch_id FROM dbo.Branch
            WHERE is_active=1 AND branch_id<>${Number(car.branch_id)} ORDER BY branch_id;`);
        const transfer = (await act(stock, 'vehicle-transfer', { vehicle_id: string(car.vehicle_id),
            from_branch_id: string(car.branch_id), to_branch_id: string(nextBranch.branch_id),
            transport_cost: '0', reason: 'Move vehicle to meet branch demand' })).data.result.transfer_id;
        const approvalRow = (await rows(stock, 'approvals', '?search=Pending')).find(row => row.transfer_id === transfer);
        assert.ok(approvalRow, 'Expected transfer approval in the inventory queue.');
        const approval_request_id = string(approvalRow.approval_request_id);
        await act(admin, 'execute', { approval_request_id }, 409);
        await act(sales, 'approve', { approval_request_id }, 403);
        const failedApproval = await act(stock, 'approve', { approval_request_id }, 403);
        assert.equal(failedApproval.data.code, 50019);
        await withFixtureLogin('demo.inventory', null, async sameEmployee => {
            const denied = await act(sameEmployee, 'approve', { approval_request_id }, 403);
            assert.equal(denied.data.code, 50019);
        });
        const [branchProfile] = await query('SELECT TOP (1) branch_id,branch_code,name FROM dbo.Branch WHERE is_active=0 ORDER BY branch_id;');
        const [employeeProfile] = await query(`
            SELECT TOP (1) e.employee_id,e.first_name,e.last_name FROM dbo.Employee e
            WHERE NOT EXISTS (SELECT 1 FROM dbo.AppUser u WHERE u.employee_id=e.employee_id)
            ORDER BY e.is_active,e.employee_id;
        `);
        const [branchEdit] = branchProfile ? [branchProfile] : await query(`
            SELECT TOP (1) b.branch_id,b.branch_code,b.name FROM dbo.Branch b
            WHERE NOT EXISTS (SELECT 1 FROM dbo.Employee e JOIN dbo.AppUser u ON u.employee_id=e.employee_id
                WHERE e.branch_id=b.branch_id AND u.username LIKE 'demo.%')
            ORDER BY b.branch_id;
        `);
        assert.ok(branchEdit && employeeProfile, 'Expected isolated profile fixtures.');
        const profiles = [
            { id: branchEdit.branch_id, search: branchEdit.branch_code, original: branchEdit.name, changed: 'SCMS verification ' + tag,
                screen: 'Branch register', operation: 'edit-branch', idLabel: 'Branch ID', nameLabel: 'Branch name' },
            { id: employeeProfile.employee_id, search: employeeProfile.employee_id, original: employeeProfile.first_name,
                changed: 'SCMS verification ' + tag, screen: 'Employee register', operation: 'edit-employee',
                idLabel: 'Employee ID', nameLabel: 'First name' }
        ];
        const branchArgs = { profile_id: string(branchEdit.branch_id), name: profiles[0].changed };
        const employeeArgs = { profile_id: string(employeeProfile.employee_id), name: profiles[1].changed, last_name: employeeProfile.last_name };
        await act(sales, 'edit-branch', branchArgs, 403);
        await act(sales, 'edit-employee', employeeArgs, 403);
        await act(admin, 'edit-branch', { ...branchArgs, name: 'x' }, 422);
        try {
            if (process.env.SCMS_BROWSER_TEST === '1') {
                await require('./verify-browser').admin(origin, accounts['demo.admin'], approval_request_id, profiles);
            } else {
                await act(admin, 'edit-branch', branchArgs);
                await act(admin, 'edit-employee', employeeArgs);
                await act(admin, 'approve', { approval_request_id });
            }
            const [profileState] = await query(`
                SELECT b.name AS branch_name,e.first_name,e.last_name,
                    (SELECT COUNT(DISTINCT a.table_name) FROM dbo.AuditLog a JOIN dbo.AppUser u ON u.app_user_id=a.app_user_id
                     WHERE u.username='demo.admin' AND a.operation='UPDATE' AND a.logged_at>DATEADD(minute,-5,SYSUTCDATETIME())
                       AND ((a.table_name='Branch' AND a.key_value=CONVERT(varchar(20),@branch))
                         OR (a.table_name='Employee' AND a.key_value=CONVERT(varchar(20),@employee)))) AS audit_count
                FROM dbo.Branch b CROSS JOIN dbo.Employee e WHERE b.branch_id=@branch AND e.employee_id=@employee;
            `, statement => statement.input('branch', sql.Int, branchEdit.branch_id).input('employee', sql.Int, employeeProfile.employee_id));
            assert.deepEqual(profileState, { branch_name: branchArgs.name, first_name: employeeArgs.name,
                last_name: employeeArgs.last_name, audit_count: 2 });
            assert.ok((await rows(admin, 'approval-history', '?search=' + approval_request_id)).some(row => row.action === 'Approved'));
            console.log('PASS Admin edits, invalid name rejection, two unauthorized edit denials and both actor-attributed audits.');
        } finally {
            await act(admin, 'edit-branch', { ...branchArgs, name: branchEdit.name });
            await act(admin, 'edit-employee', { ...employeeArgs, name: employeeProfile.first_name });
        }
        await act(admin, 'dispatch', { transfer_id: string(transfer), carrier: 'SCMS demo carrier' });
        await act(admin, 'receive', { transfer_id: string(transfer) });
        assert.equal((await rows(stock, 'transfers', '?search=' + transfer))[0].status, 'Received');
        assert.ok((await rows(stock, 'approval-history', '?search=' + approval_request_id)).some(row => row.action === 'Executed'));
        const [supplier] = await rows(finance, 'suppliers');
        const orderBody = { po_no: 'PO-' + tag, supplier_id: string(supplier.supplier_id), branch_id: string(part.branch_id),
            item_id: string(part.item_id), quantity: '2', unit_cost: '500' };
        await act(finance, 'parts-draft', orderBody, 403);
        const order = (await act(stock, 'parts-draft', orderBody)).data.result.procurement_order_id;
        assert.equal((await act(stock, 'parts-draft', orderBody)).data.result.procurement_order_id, order);
        const partsRequest = { procurement_order_id: string(order), reason: 'Replenish the branch parts shelf' };
        const orderApproval = (await act(stock, 'parts-request', partsRequest)).data.result.approval_request_id;
        assert.equal((await act(stock, 'parts-request', partsRequest)).data.result.approval_request_id, orderApproval);
        assert.equal((await rows(stock, 'procurement', '?search=' + orderBody.po_no))[0].status, 'PendingApproval');
        await act(finance, 'approve', { approval_request_id: string(orderApproval) });
        assert.equal((await rows(finance, 'procurement', '?search=' + orderBody.po_no))[0].status, 'Ordered');
        console.log('PASS parts draft, request and separate finance approval with idempotent draft and request');
        await request('/api/logout', { cookie: workshop.cookie, body: {} });
        await request('/api/me', { cookie: workshop.cookie, status: 401 });
        console.log('PASS vehicle transfer request, same-account and same-employee rejection, approval, dispatch, receipt, approval history and logout');
        if (process.env.SCMS_BROWSER_TEST === '1') {
            await require('./verify-browser')(origin, accounts, fixture.customer_id, {
                branch: part.branch_id, item: part.item_id, before: part.qty_on_hand - 1,
                transfer: () => act(stock, 'parts-transfer', { ...partBody, transfer_ref: randomUUID() })
            });
        }
    } finally {
        await inspection.close();
    }
}

verify().catch(error => { console.error(error.message); process.exitCode = 1; });
