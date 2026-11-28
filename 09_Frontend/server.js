'use strict';

const { createServer } = require('node:http');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { randomBytes, timingSafeEqual } = require('node:crypto');
const { execFile } = require('node:child_process');
const { issuerClient, verifyIdentity, workerSettings } = require('./database');
const { actions, areas, navigation } = require('./catalog');

const sessionLifetime = 2 * 60 * 60 * 1000;
const dummyHash = '$2b$12$abcdefghijklmnopqrstuuAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
const messages = {
    50010: [409, 'This vehicle is no longer available. Refresh stock and choose another vehicle.'],
    50011: [401, 'Sign in again to continue.'],
    50012: [403, 'This action or record is outside your role or assignment.'],
    50013: [422, 'Check the values for this operation. Rejections require a reason.'],
    50014: [404, 'A required record is missing or unavailable. Check the IDs and branch.'],
    50015: [409, 'The record is in the wrong state for this action. Refresh its status first.'],
    50017: [422, 'The amount does not match the outstanding balance.'],
    50018: [409, 'This operation requires a valid approval.'],
    50019: [403, 'A different employee must decide this request.'],
    50020: [409, 'Available part stock is insufficient.'],
    50021: [409, 'The branch budget is missing or insufficient.'],
    50022: [409, 'That reference is already in use. Use the same details for a retry or enter a new reference.'],
    50023: [503, 'The record is busy. Retry in a moment.'],
    50026: [409, 'This status transition is not allowed. Refresh the record first.'],
    50027: [409, 'The booking discount requires approval before confirmation.'],
    50028: [409, 'Delivery requires a settled booking at the selling branch.'],
    50029: [409, 'The workshop bay is no longer free.'],
    50030: [409, 'The movement would exceed available stock or its limit.'],
    50037: [409, 'The received quantity changed. Close the form and refresh the order before trying again.'],
    50038: [422, 'Enter a quantity no greater than the outstanding amount.'],
    50039: [409, 'The order ledger does not reconcile. Ask Finance to review it.'],
    229: [403, 'Your database role cannot perform this operation.'],
    1205: [503, 'The record is busy. Retry in a moment.'],
    2601: [409, 'A record already uses this reference.'],
    2627: [409, 'A record already uses this reference.'],
    547: [422, 'The chosen values conflict with an existing record or business rule.']
};

class HttpError extends Error {
    constructor(status, message) {
        super(message);
        this.status = status;
    }
}

function verifyPassword(perl, password, hash) {
    return new Promise((resolve, reject) => {
        const child = execFile(perl, ['-e', 'local $/; my ($hash,$password)=split /\n/, <STDIN>, 2; print crypt($password,$hash);'],
            { timeout: 6000, maxBuffer: 128, windowsHide: true, cwd: __dirname,
                env: { SystemRoot: process.env.SystemRoot, PATH: join(process.env.SystemRoot, 'System32') } }, (error, output) => {
                if (error || output.length !== 60) return reject(new Error('bcrypt verification unavailable.'));
                resolve(timingSafeEqual(Buffer.from(output), Buffer.from(hash)));
            });
        child.stdin.on('error', () => {});
        child.stdin.end(Buffer.from(hash + '\n' + password));
    });
}

async function readJson(req) {
    if (req.headers['content-type'] !== 'application/json') throw new HttpError(415, 'Send JSON for this operation.');
    if (!/^\d+$/.test(req.headers['content-length'] || '') || Number(req.headers['content-length']) > 8192) {
        req.resume();
        throw new HttpError(413, 'The submitted form is too large.');
    }
    try {
        const chunks = [];
        for await (const chunk of req) chunks.push(chunk);
        const body = JSON.parse(Buffer.concat(chunks));
        if (!body || typeof body !== 'object' || Array.isArray(body)) throw new Error();
        return body;
    } catch {
        throw new HttpError(400, 'The submitted form is invalid.');
    }
}

function validate(field, value, role) {
    const { label, type, optional, max, values, name } = field;
    if (value == null || value === '') {
        if (optional) return null;
        throw new HttpError(422, `Enter ${label.toLowerCase()}.`);
    }
    const text = typeof value === 'string' ? value.trim() : '';
    let result;
    switch (type) {
        case 'id':
        case 'big':
        case 'branch':
        case 'whole':
            if (/^\d{1,16}$/.test(text) && Number.isSafeInteger(Number(text))
                && (type === 'whole' || Number(text) > 0)
                && (type === 'big' || Number(text) <= (name === 'installment_no' ? 255 : 2147483647))) result = Number(text);
            break;
        case 'money':
            if (/^\d{1,12}(\.\d{1,2})?$/.test(text)) result = Number(text);
            break;
        case 'text':
        case 'secret':
            if (text && text.length <= max && !/[\u0000-\u001f]/.test(text)) result = text;
            break;
        case 'choice':
            if (values.includes(text) && !(role === 'WorkshopManager' && name === 'inquiry_type' && text !== 'Service')) result = text;
            break;
        case 'uuid':
            if (/^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$/i.test(text)) result = text;
            break;
        case 'date':
            if (/^20\d{2}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z$/.test(text) && Number.isFinite(Date.parse(text))
                && new Date(text).toISOString() === text) result = new Date(text);
            break;
        case 'bit':
            if (typeof value === 'boolean') result = value;
            break;
    }
    if (result === undefined) throw new HttpError(422, `Check ${label.toLowerCase()}.`);
    return result;
}

function createApp(db, { origin, perl, secure, sessionMs = sessionLifetime }) {
    const sessions = new Map();
    const attempts = new Map();
    let pendingLogins = 0;
    const cookie = secure ? '__Host-scms' : 'scms';
    const assets = new Map([
        ['/', ['index.html', 'text/html']],
        ['/app.js', ['app.js', 'text/javascript']],
        ['/mis.js', ['mis.js', 'text/javascript']],
        ['/styles.css', ['styles.css', 'text/css']],
        ['/showroom.webp', ['showroom.webp', 'image/webp']],
        ['/showroom-red.webp', ['showroom-red.webp', 'image/webp']],
        ['/experience.js', ['experience.js', 'text/javascript']],
        ['/mark.svg', ['mark.svg', 'image/svg+xml']]
    ].map(([url, [filename, type]]) => [url, [readFileSync(join(__dirname, filename)), type]]));

    function setCookie(res, value, seconds) {
        res.setHeader('Set-Cookie', `${cookie}=${value}; Max-Age=${seconds}; Path=/; HttpOnly; SameSite=Strict${secure ? '; Secure' : ''}`);
    }
    function token(req) {
        return req.headers.cookie?.split('; ').find(value => value.startsWith(cookie + '='))?.slice(cookie.length + 1);
    }
    function send(res, status, value) {
        res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify(value));
    }
    async function login(req, res) {
        const body = await readJson(req);
        const username = typeof body.username === 'string' ? body.username.trim().toLowerCase() : '';
        const password = body.password;
        if (!/^[a-z0-9_.@-]{1,40}$/.test(username) || typeof password !== 'string' || !password
            || Buffer.byteLength(password) > 72 || password.includes('\0')) {
            throw new HttpError(401, 'The username or password is incorrect.');
        }
        const now = Date.now();
        for (const [key, attempt] of attempts) if (attempt.until <= now) attempts.delete(key);
        const peer = 'peer:' + req.socket.remoteAddress;
        const account = 'user:' + username;
        if (pendingLogins >= 2 || attempts.size >= 2000 || attempts.get(peer)?.count >= 25 || attempts.get(account)?.count >= 5) {
            throw new HttpError(429, 'Too many sign-in attempts. Try again shortly.');
        }
        for (const key of [peer, account]) {
            const attempt = attempts.get(key) || { count: 0, until: now + 5 * 60 * 1000 };
            attempt.count++;
            attempts.set(key, attempt);
        }
        pendingLogins++;
        let user;
        try {
            user = await db.identify(username, null);
            const hash = user?.password_hash;
            const usableHash = typeof hash === 'string' && /^\$2[aby]\$12\$[./A-Za-z0-9]{53}$/.test(hash);
            const valid = await verifyPassword(perl, password, usableHash ? hash : dummyHash);
            if (!user || !usableHash || !valid) {
                await db.auditAuth('LOGIN_FAILED');
                throw new HttpError(401, 'The username or password is incorrect.');
            }
            await db.auditAuth('LOGIN', user);
        } finally {
            pendingLogins--;
        }
        for (const [key, session] of sessions) if (session.until <= now) sessions.delete(key);
        if (sessions.size >= 500) throw new HttpError(503, 'The console is at capacity. Try again shortly.');
        sessions.delete(token(req));
        attempts.delete(account);
        const sessionId = randomBytes(32).toString('hex');
        sessions.set(sessionId, { id: user.app_user_id, credential: user.credential_version, until: now + sessionMs });
        setCookie(res, sessionId, sessionMs / 1000);
        send(res, 200, { signedIn: true });
    }

    return createServer(async (req, res) => {
        const cancelled = new AbortController();
        res.once('close', () => { if (!res.writableEnded) cancelled.abort(); });
        res.setHeader('Cache-Control', 'no-store');
        res.setHeader('X-Content-Type-Options', 'nosniff');
        res.setHeader('Referrer-Policy', 'no-referrer');
        res.setHeader('Content-Security-Policy', "default-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'");
        try {
            const url = new URL(req.url, origin);
            if (req.method === 'POST' && req.headers.origin !== origin) throw new HttpError(403, 'Request origin is not allowed.');
            if (req.method === 'GET' && assets.has(url.pathname)) {
                const [body, type] = assets.get(url.pathname);
                res.writeHead(200, { 'Content-Type': type + '; charset=utf-8' });
                return res.end(body);
            }
            if (!url.pathname.startsWith('/api/')) throw new HttpError(404, 'Page not found.');
            if (url.pathname === '/api/login' && req.method === 'POST') return await login(req, res);
            const sessionId = token(req);
            if (url.pathname === '/api/logout' && req.method === 'POST') {
                const ending = sessions.get(sessionId);
                sessions.delete(sessionId);
                setCookie(res, '', 0);
                if (ending && ending.until > Date.now()) {
                    const user = await db.identify(null, ending.id);
                    if (user?.credential_version === ending.credential) await db.auditAuth('LOGOUT', user);
                }
                return send(res, 200, { signedOut: true });
            }
            const session = sessions.get(sessionId);
            if (!session || session.until <= Date.now()) throw new HttpError(401, 'Sign in to continue.');
            const user = await db.identify(null, session.id);
            if (!user || user.credential_version !== session.credential) {
                sessions.delete(sessionId);
                throw new HttpError(401, 'Sign in again to continue.');
            }
            if (url.pathname === '/api/me' && req.method === 'GET') {
                return send(res, 200, {
                    username: user.username, role: user.role_name, branch: user.branch_code, branchId: user.branch_id,
                    ...navigation(user.role_name)
                });
            }
            const key = url.pathname.split('/').pop();
            if (url.pathname === '/api/branches' && req.method === 'GET') {
                return send(res, 200, await db.webRead(user, 'branches', null, 0, null, cancelled.signal));
            }
            if (url.pathname === '/api/data/' + key && req.method === 'GET' && Object.hasOwn(areas, key)) {
                if (!areas[key].roles.includes(user.role_name)) throw new HttpError(403, 'This dashboard is restricted.');
                const query = url.searchParams;
                const branch = validate({ label: 'branch', type: 'branch', optional: true }, query.get('branch'));
                const offset = validate({ label: 'page offset', type: 'whole' }, query.get('offset') ?? '0');
                if (key.startsWith('mis-')) {
                    const date = name => {
                        const value = query.get(name);
                        if (!value) return null;
                        const parsed = new Date(value + 'T00:00:00Z');
                        if (!/^\d{4}-\d{2}-\d{2}$/.test(value) || !Number.isFinite(+parsed) ||
                            parsed.toISOString().slice(0, 10) !== value || value < '1900-01-01' || value > '9999-12-30') {
                            throw new HttpError(422, 'Enter a valid report date.');
                        }
                        return Number(value.replaceAll('-', ''));
                    };
                    const id = name => validate({ label: name, type: 'branch', optional: true }, query.get(name));
                    const from = date('from');
                    const to = date('to');
                    const detail = query.get('detail') || '0';
                    if ((from && to && from > to) || !/^[0-3]$/.test(detail) || offset > 1000000) {
                        throw new HttpError(422, 'Check the date range and report detail selection.');
                    }
                    const selected = [from, to, id('make'), id('model'), id('consultant'), Number(detail)];
                    if (key === 'mis-reconcile') {
                        selected.splice(2, 3, null, null, null);
                        selected.push(id('category'));
                    }
                    const filters = JSON.stringify(selected);
                    return send(res, 200, { rows: await db.webRead(user, key, branch, offset, filters, cancelled.signal) });
                }
                const search = validate({ label: 'search', type: 'text', max: 60, optional: true }, query.get('search')?.trim());
                return send(res, 200, { rows: await db.webRead(user, key, branch, offset, search, cancelled.signal) });
            }
            if (url.pathname === '/api/actions/' + key && req.method === 'POST' && Object.hasOwn(actions, key)) {
                const action = actions[key];
                if (!action.roles.includes(user.role_name)) throw new HttpError(403, 'Your role cannot perform this action.');
                const body = await readJson(req);
                if (Object.keys(body).some(name => !action.fields.some(field => field.name === name))) {
                    throw new HttpError(422, 'The form contains an unsupported field.');
                }
                const values = Object.fromEntries(action.fields.map(field => [field.name, validate(field, body[field.name], user.role_name)]));
                const [result] = await db.mutate(user, key, values, cancelled.signal);
                return send(res, 200, { result: result || {} });
            }
            throw new HttpError(404, 'This operation is unavailable.');
        } catch (error) {
            if (res.destroyed) return;
            const number = Number(error.number || error.originalError?.info?.number ||
                error.originalError?.number || error.originalError?.code);
            const [status, message] = error instanceof HttpError ? [error.status, error.message]
                : messages[number] || [503, 'The request could not be completed. Try again shortly.'];
            if (!(error instanceof HttpError) && !messages[number]) {
                console.error('Request failed', { code: error.code, number: Number.isFinite(number) ? number : undefined });
            }
            send(res, status, { error: message, ...(messages[number] ? { code: number } : {}) });
        }
    });
}

async function main() {
    const port = Number(process.env.SCMS_PORT || (process.env.SCMS_DATABASE === 'ScmsDB_WebVerify' ? 3080 : 3380));
    if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error('Invalid SCMS_PORT.');
    const host = '127.0.0.1';
    const origin = `http://${host}:${port}`;
    const verifySeconds = process.env.SCMS_VERIFY_SESSION_SECONDS;
    if (verifySeconds != null && (port !== 3081 || !/^(?:[5-9]|[12][0-9]|30)$/.test(verifySeconds))) {
        throw new Error('Short verification sessions require port 3081 and a lifetime from 5 to 30 seconds.');
    }
    const perl = join(__dirname, '../perl/usr/bin/perl.exe');
    const worker = workerSettings();
    await verifyPassword(perl, 'startup check', dummyHash);
    const identity = await verifyIdentity('issuer');
    const server = createApp(issuerClient(worker), {
        origin, perl, secure: false, sessionMs: verifySeconds == null ? sessionLifetime : Number(verifySeconds) * 1000
    });
    server.listen(port, host, () => console.log(`SCMS listening at ${origin} as ${identity.login_name} on ${identity.database_name}`));
    for (const signal of ['SIGINT', 'SIGTERM']) process.once(signal, () => {
        server.close(() => process.exit(0));
    });
}

if (require.main === module) main().catch(error => {
    console.error(error.message);
    process.exitCode = 1;
});

module.exports = { createApp, verifyPassword, validate };
