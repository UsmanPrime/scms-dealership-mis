'use strict';

const assert = require('node:assert/strict');
const { verifyIdentity, checkInterruptedRunner } = require('./database');

async function main() {
    const identity = await verifyIdentity('runner');
    console.log(`Runner: ${identity.login_name} on ${identity.database_name}`);
    const cancelled = new AbortController();
    const timer = setTimeout(() => cancelled.abort(), 1200);
    try {
        await assert.rejects(checkInterruptedRunner(cancelled.signal),
            error => ['ECANCEL', 'AbortError'].includes(error.code) || error.name === 'AbortError');
    } finally {
        clearTimeout(timer);
    }
    assert.deepEqual(await verifyIdentity('runner'), identity);
    await assert.rejects(checkInterruptedRunner(undefined, 1000),
        error => error.code === 'ETIMEOUT' || /\btimeout\b/i.test(error.message));
    assert.deepEqual(await verifyIdentity('runner'), identity);
    console.log('PASS bounded query cancellation and timeout, followed by restricted reconnects');
}

main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
});
