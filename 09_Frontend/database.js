'use strict';

const path = require('node:path');
const sql = require(path.join(__dirname, '../tools/bench/node_modules/mssql/msnodesqlv8'));
const { callWorker } = require('./worker-transport');

const entry = {
    Administrator: 'usp_WebRunAdmin',
    SalesConsultant: 'usp_WebRunSales',
    InventoryManager: 'usp_WebRunInventory',
    WorkshopManager: 'usp_WebRunWorkshop',
    FinanceOfficer: 'usp_WebRunFinance'
};
const expected = {
    issuer: 'scms_web_issuer_test',
    runner: 'scms_web_runner_test'
};

async function connection(kind, run, signal, timeout = 25000) {
    const name = expected[kind];
    if (!name) throw new Error('Unknown database identity.');
    signal?.throwIfAborted();
    const pool = new sql.ConnectionPool({
        connectionString: 'Driver={ODBC Driver 18 for SQL Server};Server=lpc:localhost\\SCMS2022;' +
            'Database=ScmsDB_WebVerify;Trusted_Connection=Yes;Encrypt=Yes;TrustServerCertificate=Yes',
        connectionTimeout: 8000,
        requestTimeout: timeout,
        pool: { min: 0, max: 1 }
    });
    pool.on('error', () => console.error('SQL connection failed.'));
    try {
        await pool.connect();
        signal?.throwIfAborted();
        const request = pool.request();
        const cancel = () => request.cancel();
        signal?.addEventListener('abort', cancel, { once: true });
        try {
            signal?.throwIfAborted();
            return await run(request, name);
        } finally {
            signal?.removeEventListener('abort', cancel);
        }
    } finally {
        // No request may borrow this pool again, including after a timeout or failed cancel.
        await pool.close();
    }
}

function query(kind, sqlBody, bind, signal, timeout) {
    return connection(kind, async (request, name) => {
        request.input('expected_user', sql.NVarChar(128), name)
            .input('expected_login', sql.NVarChar(128), 'USMAN-PC\\' + name);
        bind?.(request);
        const result = await request.query(`
            SET NOCOUNT ON;
            IF DB_NAME()<>N'ScmsDB_WebVerify' OR USER_NAME()<>@expected_user OR ORIGINAL_LOGIN()<>@expected_login
               OR ISNULL(IS_SRVROLEMEMBER(N'sysadmin'),1)<>0 OR ISNULL(IS_MEMBER(N'db_owner'),1)<>0
               OR ISNULL(IS_MEMBER(N'db_securityadmin'),1)<>0 OR ISNULL(HAS_DBACCESS(N'ScmsDB'),0)<>0
               OR ISNULL(HAS_PERMS_BY_NAME(NULL,NULL,N'CONTROL SERVER'),1)<>0
               OR ISNULL(HAS_PERMS_BY_NAME(DB_NAME(),N'DATABASE',N'CONTROL'),1)<>0
                THROW 50012,'Unexpected SQL connection identity or permissions.',1;
            ${sqlBody}
        `);
        return result.recordset || [];
    }, signal, timeout);
}

function verifyIdentity(kind) {
    const issuer = kind === 'issuer' ? 1 : 0;
    return query(kind, `
        IF ISNULL(HAS_PERMS_BY_NAME(N'dbo.usp_WebIssueCapability',N'OBJECT',N'EXECUTE'),0)<> ${issuer}
           OR ISNULL(HAS_PERMS_BY_NAME(N'dbo.usp_WebRunAdmin',N'OBJECT',N'EXECUTE'),0)<> ${1 - issuer}
           OR ISNULL(HAS_PERMS_BY_NAME(N'dbo.AppUser',N'OBJECT',N'SELECT'),0)<>0
           OR ISNULL(HAS_PERMS_BY_NAME(N'scms_web_admin',N'USER',N'IMPERSONATE'),0)<>0
            THROW 50012,'The bridge grants do not match this process.',1;
        SELECT ORIGINAL_LOGIN() AS login_name, USER_NAME() AS database_user, DB_NAME() AS database_name;
    `).then(rows => rows[0]);
}

async function identify(username, userId) {
    const [user] = await query('issuer', 'EXEC dbo.usp_WebIdentity @username,@user_id;', request => request
        .input('username', sql.VarChar(40), username)
        .input('user_id', sql.Int, userId));
    return user;
}

async function issue(user, payload, signal) {
    const [credential] = await query('issuer', 'EXEC dbo.usp_WebIssueCapability @actor,@version,@role,@payload;', request => request
        .input('actor', sql.Int, user.app_user_id)
        .input('version', sql.VarChar(23), user.credential_version)
        .input('role', sql.VarChar(30), user.role_name)
        .input('payload', sql.NVarChar(sql.MAX), payload), signal);
    return credential.token;
}

function run(role, token, payload, signal) {
    if (!Object.hasOwn(entry, role)) throw new Error('Unexpected application role.');
    return query('runner', `
        EXEC dbo.${entry[role]} @token,@payload;
        IF @@TRANCOUNT<>0 OR SESSION_CONTEXT(N'app_user_id') IS NOT NULL
           OR SESSION_CONTEXT(N'scms_approval_comment') IS NOT NULL OR USER_NAME()<>@expected_user
            THROW 50012,'Unexpected SQL state after the operation.',1;
    `, request => request.input('token', sql.VarChar(64), token)
        .input('payload', sql.NVarChar(sql.MAX), payload), signal);
}

function workerSettings() {
    const key = process.env.SCMS_WORKER_KEY || '';
    const port = Number(process.env.SCMS_WORKER_PORT || 3082);
    delete process.env.SCMS_WORKER_KEY;
    if (!/^[0-9a-f]{64}$/i.test(key) || !Number.isInteger(port) || port < 1024 || port > 65535) {
        throw new Error('Set a 32-byte random SCMS_WORKER_KEY and a valid SCMS_WORKER_PORT.');
    }
    return { key, port };
}

function issuerClient({ key, port }) {
    async function execute(user, operation, args, signal) {
        const payload = JSON.stringify({ operation, args });
        const token = await issue(user, payload, signal);
        const result = await callWorker({ key, port }, { role: user.role_name, token, payload }, signal);
        if (result.status !== 200) throw Object.assign(new Error('The data worker rejected the operation.'), { number: result.number });
        return result.rows;
    }
    return {
        identify,
        auditAuth: (event, user) => query('issuer', 'EXEC dbo.usp_WebAuditAuth @event,@actor,@version;', request => request
            .input('event', sql.VarChar(12), event)
            .input('actor', sql.Int, user?.app_user_id ?? null)
            .input('version', sql.VarChar(23), user?.credential_version ?? null)),
        webRead: (user, area, branch, offset, search, signal) => execute(user, 'read', { area, branch, offset, search }, signal),
        mutate: (user, key, values, signal) => execute(user, key, values, signal)
    };
}

function checkInterruptedRunner(signal, timeout) {
    return query('runner', "WAITFOR DELAY '00:00:05'; SELECT 1 AS completed;", null, signal, timeout);
}

module.exports = { verifyIdentity, identify, issue, run, workerSettings, issuerClient, checkInterruptedRunner };
