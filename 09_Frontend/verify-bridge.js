'use strict';

const assert = require('node:assert/strict');
const { randomBytes } = require('node:crypto');
const { setTimeout: wait } = require('node:timers/promises');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { verifyPassword } = require('./server');
const { identify, issue, verifyIdentity, workerSettings } = require('./database');
const { callWorker } = require('./worker-transport');

async function main() {
    const { key, port } = workerSettings();
    const identity = await verifyIdentity('issuer');
    console.log(`Issuer: ${identity.login_name} on ${identity.database_name}`);
    const credentials = new Map([...readFileSync(join(__dirname, '../docs/credentials.md'), 'utf8')
        .matchAll(/^\| `(demo[.\w]+)` \| \w+ \| `([\w-]+)` \|/gm)].map(([, name, password]) => [name, password]));
    async function actor(username) {
        const user = await identify(username, null);
        assert.ok(user && await verifyPassword(join(__dirname, '../perl/usr/bin/perl.exe'),
            credentials.get(username), user.password_hash));
        return user;
    }
    const redeem = (token, payload, role, signal) => callWorker({ key, port }, { token, payload, role }, signal);
    const read = (area, branch = null) => JSON.stringify({ operation: 'read', args: { area, branch, offset: 0, search: null } });
    const sales = await actor('demo.sales');
    const payload = read('variants');
    const expired = await issue(sales, payload);
    const valid = await issue(sales, payload);
    assert.equal((await redeem(randomBytes(32).toString('hex'), payload, sales.role_name)).number, 50012);
    assert.equal((await redeem(valid, payload.replace('variants', 'ledger'), sales.role_name)).number, 50012);
    assert.equal((await redeem(valid, payload, 'Administrator')).number, 50012);
    assert.equal((await redeem(valid, payload, 'FinanceOfficer')).number, 50012);
    assert.equal((await redeem(valid, payload, sales.role_name)).status, 200);
    assert.equal((await redeem(valid, payload, sales.role_name)).number, 50012);
    const raced = await issue(sales, payload);
    const race = await Promise.all([redeem(raced, payload, sales.role_name), redeem(raced, payload, sales.role_name)]);
    assert.deepEqual(race.map(result => result.status).sort(), [200, 503]);
    assert.equal(race.find(result => result.status === 503).number, 50012);
    assert.equal((await redeem(await issue(sales, read('ledger')), read('ledger'), sales.role_name)).number, 50012);
    await assert.rejects(issue({ ...sales, credential_version: '2000-01-01 00:00:00.000' }, payload));

    const invalid = JSON.stringify({ operation: 'booking', args: {} });
    const consumed = await issue(sales, invalid);
    const rejected = await redeem(consumed, invalid, sales.role_name);
    assert.equal(rejected.status, 503);
    assert.ok(rejected.number && rejected.number !== 50012, 'Expected the business procedure to reject the booking.');
    assert.equal((await redeem(consumed, invalid, sales.role_name)).number, 50012);
    const workshop = await actor('demo.workshop');
    const peshawar = await actor('demo.workshop.peshawar');
    for (const user of [workshop, peshawar, workshop]) {
        const board = read('jobs');
        const result = await redeem(await issue(user, board), board, user.role_name);
        assert.equal(result.status, 200);
        assert.ok(result.rows.every(row => row.branch_id === user.branch_id));
        if (user === peshawar) assert.ok(result.rows.length);
    }
    const cross = read('jobs', peshawar.branch_id);
    const deniedRows = await redeem(await issue(workshop, cross), cross, workshop.role_name);
    assert.equal(deniedRows.status, 200);
    assert.deepEqual(deniedRows.rows, []);
    await wait(31000);
    assert.equal((await redeem(expired, payload, sales.role_name)).number, 50012);
    console.log('PASS token forgery, tampering, Admin and Finance denial, expiry, replay, concurrent reuse, business-failure burn and workshop isolation');
}

main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
});
