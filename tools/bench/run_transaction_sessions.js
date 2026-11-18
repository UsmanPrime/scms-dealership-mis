const { connect, runFile } = require('./concurrent_booking');

async function run(control, filename) {
    const result = await runFile(control, filename);
    console.log(filename);
    for (const set of result.recordsets) console.log(JSON.stringify(set));
}

async function pair(windowA, windowB, name) {
    const left = run(windowA, name + '_A');
    await new Promise(resolve => setTimeout(resolve, 250));
    const results = await Promise.allSettled([left, run(windowB, name + '_B')]);
    for (const result of results) if (result.status === 'rejected') throw result.reason;
}

async function main() {
    const connections = [];
    try {
        for (let index = 0; index < 3; index++) connections.push(await connect());
        const [control, windowA, windowB] = connections;
        await run(control, 'T4_Setup');
        try {
            for (const level of ['ReadUncommitted', 'ReadCommitted', 'RepeatableRead', 'Serializable', 'Snapshot']) {
                await pair(windowA, windowB, 'T4_' + level);
            }
        } finally {
            await run(control, 'T4_Cleanup');
        }
        await run(control, 'T5_Unsafe_Setup');
        try {
            await pair(windowA, windowB, 'T5_Unsafe');
        } finally {
            await run(control, 'T5_Unsafe_Cleanup');
        }
        await run(control, 'T5_Fixture_Setup');
        try {
            await pair(windowA, windowB, 'T5_Safe');
            await run(control, 'T5_Index');
        } finally {
            await run(control, 'T5_Fixture_Cleanup');
        }
    } finally {
        await Promise.all(connections.map(pool => pool.close()));
    }
}

main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
});
