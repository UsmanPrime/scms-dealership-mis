'use strict';

const { createServer } = require('node:https');
const { run, verifyIdentity, workerSettings } = require('./database');
const { serverOptions } = require('./worker-transport');

function createWorker(key) {
    let inFlight = 0;
    return createServer(serverOptions(key), async (req, res) => {
        function send(status, body) {
            if (res.destroyed) return;
            res.writeHead(status, { 'Content-Type': 'application/json', 'Cache-Control': 'no-store' });
            res.end(JSON.stringify(body));
        }
        if (req.method !== 'POST' || req.url !== '/operation') {
            req.resume();
            return send(403, {});
        }
        if (inFlight >= 4) {
            req.resume();
            return send(503, {});
        }
        inFlight++;
        const cancelled = new AbortController();
        res.once('close', () => { if (!res.writableEnded) cancelled.abort(); });
        try {
            const chunks = [];
            let size = 0;
            for await (const chunk of req) {
                size += chunk.length;
                if (size > 20000) return send(413, {});
                chunks.push(chunk);
            }
            const { role, token, payload } = JSON.parse(Buffer.concat(chunks));
            if (typeof role !== 'string' || typeof token !== 'string' || !/^[0-9a-f]{64}$/i.test(token)
                || typeof payload !== 'string' || payload.length > 8192) return send(400, {});
            const rows = await run(role, token, payload, cancelled.signal);
            send(200, { rows });
        } catch (error) {
            const number = Number(error.number || error.originalError?.info?.number || error.originalError?.number);
            send(503, Number.isInteger(number) && number >= 229 && number <= 50999 ? { number } : {});
        } finally {
            inFlight--;
        }
    });
}

async function main() {
    const { key, port } = workerSettings();
    const identity = await verifyIdentity('runner');
    const server = createWorker(key);
    server.listen(port, '127.0.0.1', () => console.log(`Data worker: ${identity.login_name} on ${identity.database_name}`));
}

if (require.main === module) main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
});

module.exports = { createWorker };
