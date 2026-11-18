const fs = require('node:fs');
const path = require('node:path');
const { randomBytes } = require('node:crypto');
const { performance } = require('node:perf_hooks');
const sql = require('mssql/msnodesqlv8');

const instance = 'localhost\\SCMS2022';
const scripts = path.join(__dirname, '..', '..', '05_Transactions', 'sessions');
const sessionOptions = `SET NOCOUNT ON; SET ARITHABORT ON; SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON; SET ANSI_PADDING ON; SET ANSI_WARNINGS ON;
SET CONCAT_NULL_YIELDS_NULL ON; SET NUMERIC_ROUNDABORT OFF;`;

function connect() {
    return new sql.ConnectionPool({
        connectionString: `Driver={ODBC Driver 18 for SQL Server};Server=lpc:${instance};Database=ScmsDB;Trusted_Connection=Yes;Encrypt=Optional;TrustServerCertificate=Yes`,
        connectionTimeout: 20000,
        requestTimeout: 45000,
        pool: { min: 1, max: 1, idleTimeoutMillis: 60000 }
    }).connect();
}

async function runFile(pool, name, tag = null) {
    const source = fs.readFileSync(path.join(scripts, name + '.sql'), 'utf8');
    return pool.request().input('fixture_tag', sql.VarChar(10), tag).query(
        sessionOptions + "\nEXEC sys.sp_set_session_context N'phase6_fixture', @fixture_tag;\n" +
        source.replace(/^GO\s*$/gm, '')
    );
}

async function attempt(pool, fixture, tag, number) {
    const start = new Date().toISOString();
    const timer = performance.now();
    let errorNumber = null;
    let message = null;
    let booking = null;
    try {
        const response = await pool.request()
            .input('actor', sql.Int, fixture.actor)
            .input('inquiry', sql.BigInt, fixture.inquiry)
            .input('vehicle', sql.Int, fixture.vehicle)
            .input('branch', sql.Int, fixture.branch)
            .input('price', sql.Decimal(14, 2), fixture.price)
            .input('booking_no', sql.VarChar(20), `BK-2026-${tag}-${number}`)
            .query(sessionOptions + `
                DECLARE @booking int;
                EXEC sys.sp_set_session_context N'app_user_id', @actor;
                BEGIN TRY
                    EXEC dbo.usp_BookVehicle @inquiry,@vehicle,@branch,@booking_no,@price,@booking_id=@booking OUTPUT;
                    SELECT @booking AS booking;
                END TRY
                BEGIN CATCH
                    SELECT ERROR_NUMBER() AS error_number,LEFT(ERROR_MESSAGE(),140) AS message;
                END CATCH;
                EXEC sys.sp_set_session_context N'app_user_id',NULL;`);
        const row = response.recordset[0];
        booking = row.booking ?? null;
        errorNumber = row.error_number ?? null;
        message = row.message ?? null;
    } catch (error) {
        errorNumber = error.number ?? error.code ?? 'CLIENT';
        message = 'Database request failed outside the business procedure.';
    }
    return {
        attempt: number, start, finish: new Date().toISOString(), success: booking !== null,
        booking, errorNumber, message, elapsedMs: Math.round(performance.now() - timer)
    };
}

async function stress(control, clients, spids) {
    const tag = randomBytes(4).toString('hex').toUpperCase();
    const fixture = (await runFile(control, 'T5_Fixture_Setup', tag)).recordset[0];
    console.log(JSON.stringify({ instance, tag, fixture, clientSpids: spids }));
    try {
        const results = await Promise.all(clients.map((client, index) => attempt(client, fixture, tag, index + 1)));
        for (const result of results) console.log(JSON.stringify(result));
        const result = await control.request().input('vehicle', sql.Int, fixture.vehicle).query(`
            SELECT v.status, COUNT(b.booking_id) AS bookings,
                COUNT(CASE WHEN b.status IN ('Pending','Confirmed') THEN 1 END) AS active,
                COUNT(p.payment_id) AS payments, COUNT(f.txn_id) AS ledger
            FROM dbo.Vehicle v LEFT JOIN dbo.Booking b ON b.vehicle_id=v.vehicle_id
            LEFT JOIN dbo.Invoice i ON i.booking_id=b.booking_id
            LEFT JOIN dbo.Payment p ON p.invoice_id=i.invoice_id
            LEFT JOIN dbo.FinancialTransaction f ON f.payment_id=p.payment_id
            WHERE v.vehicle_id=@vehicle GROUP BY v.status;`);
        const state = result.recordset[0];
        const successes = results.filter(row => row.success).length;
        const rejected = results.filter(row => row.errorNumber === 50010).length;
        console.log(JSON.stringify({ tag, successes, rejected, state }));
        if (successes !== 1 || rejected !== 49 || state.bookings !== 1 || state.active !== 1 ||
            state.status !== 'Reserved' || state.payments !== 0 || state.ledger !== 0) {
            throw new Error('Stress test assertions failed.');
        }
    } finally {
        console.log(JSON.stringify((await runFile(control, 'T5_Fixture_Cleanup', tag)).recordset[0]));
    }
}

async function main() {
    const control = await connect();
    const clients = [];
    try {
        const results = await Promise.allSettled(Array.from({ length: 50 }, async () => {
            const pool = await connect();
            clients.push(pool);
            return (await pool.request().query('SELECT @@SPID AS spid')).recordset[0].spid;
        }));
        const spids = results.map(result => {
            if (result.status === 'rejected') throw result.reason;
            return result.value;
        });
        if (new Set(spids).size !== 50) throw new Error('Expected 50 independent SQL Server sessions.');
        await stress(control, clients, spids);
        await stress(control, clients, spids);
    } finally {
        await Promise.all([...clients, control].map(pool => pool.close()));
    }
}

module.exports = { connect, runFile };

if (require.main === module) {
    main().catch(error => {
        console.error(error.message);
        process.exitCode = 1;
    });
}
