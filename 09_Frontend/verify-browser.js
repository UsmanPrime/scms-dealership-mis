'use strict';

const assert = require('node:assert/strict');
const { join } = require('node:path');

function launchEdge() {
    const { chromium } = require(process.env.SCMS_PLAYWRIGHT || 'D:/tools/codex-mcp/node_modules/playwright-core');
    return chromium.launch({
        executablePath: process.env.SCMS_EDGE || 'C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe',
        chromiumSandbox: true,
        headless: true
    });
}

module.exports = async function verifyBrowser(origin, accounts, customerId, stock) {
    const browser = await launchEdge();
    try {
        const page = await browser.newPage({ viewport: { width: 1440, height: 960 } });
        const errors = [];
        const signedIn = new Set();
        const homes = {
            Administrator: 'Sales by branch and model', SalesConsultant: 'Open inquiries',
            InventoryManager: 'Parts and accessories', WorkshopManager: 'Workshop board', FinanceOfficer: 'Monthly ledger'
        };
        page.on('pageerror', error => errors.push(error.message));
        const login = async username => {
            await page.getByLabel('Username').fill(username);
            await page.getByLabel('Password').fill(accounts[username].password);
            await page.getByRole('button', { name: 'Sign in' }).click();
            await page.getByRole('heading', { name: homes[accounts[username].role] }).waitFor();
            await page.getByText(username, { exact: true }).waitFor();
            signedIn.add(username);
        };
        const logout = async () => {
            await page.getByRole('button', { name: 'Sign out' }).click();
            await page.getByRole('heading', { name: 'Staff sign in' }).waitFor();
        };
        const screenshot = async name => {
            if (process.env.SCMS_SCREENSHOT_DIR) {
                await page.screenshot({ path: join(process.env.SCMS_SCREENSHOT_DIR, name + '.png') });
            }
        };
        await page.goto(origin);
        await page.getByRole('heading', { name: 'Staff sign in' }).waitFor();
        await screenshot('login');
        await login('demo.workshop.peshawar');
        await page.getByRole('heading', { name: 'Workshop board' }).waitFor();
        await page.getByRole('table').waitFor();
        assert.equal(await page.getByRole('button', { name: 'Monthly ledger' }).count(), 0);
        await screenshot('workshop');
        await page.getByLabel('New operation').selectOption('inquiry');
        await page.getByRole('dialog').getByLabel('Customer ID').fill(String(customerId));
        await page.getByRole('button', { name: 'Save operation' }).click();
        await page.getByText(/New inquiry saved/).waitFor();
        const notice = await page.getByText(/New inquiry saved/).textContent();
        const id = notice.match(/Inquiry ID (\d+)/i)[1];
        await page.getByRole('button', { name: 'Open inquiries' }).click();
        await page.getByLabel('Search').fill(id);
        await page.getByRole('button', { name: 'Apply filters' }).click();
        await page.getByRole('button', { name: 'Select record ' + id }).waitFor();
        await logout();
        await login('demo.admin');
        await page.getByRole('heading', { name: 'Sales by branch and model' }).waitFor();
        await page.getByRole('table').waitFor();
        await screenshot('sales-dashboard');
        await page.locator('.bar').first().click();
        assert.ok(await page.locator('#branch-filter').inputValue());
        await logout();
        await login('demo.inventory');
        await page.getByRole('heading', { name: 'Parts and accessories' }).waitFor();
        await page.locator('#branch-filter').selectOption(String(stock.branch));
        await page.getByLabel('Search').fill(String(stock.item));
        await page.getByRole('button', { name: 'Apply filters' }).click();
        const stockRow = page.getByRole('row').filter({ has: page.getByRole('cell', { name: String(stock.item), exact: true }) });
        const quantity = stockRow.getByRole('cell').nth(6);
        await quantity.waitFor();
        const format = new Intl.NumberFormat('en-PK');
        assert.equal(await quantity.textContent(), format.format(stock.before));
        await stock.transfer();
        await page.waitForFunction(expected => document.querySelector('tbody td:nth-child(7)')?.textContent === expected,
            format.format(stock.before - 1), { timeout: 15000 });
        await screenshot('inventory-stock');
        await logout();
        await page.setViewportSize({ width: 1280, height: 720 });
        for (const username of Object.keys(accounts)) {
            if (signedIn.has(username)) continue;
            await login(username);
            assert.equal(await page.evaluate(() => document.documentElement.scrollWidth > innerWidth), false);
            if (accounts[username].role === 'FinanceOfficer') {
                await page.getByRole('table').waitFor();
                await screenshot('finance-ledger');
            }
            if (username === 'demo.sales') {
                const leads = '**/api/data/leads?*';
                const unavailable = route => route.fulfill({ status: 503, contentType: 'text/plain', body: 'Unavailable' });
                await page.route(leads, unavailable, { times: 1 });
                await page.getByRole('button', { name: 'Refresh', exact: true }).click();
                await page.getByText('The request failed. Try again.', { exact: true }).waitFor();
                await page.getByRole('button', { name: 'Refresh', exact: true }).click();
                await page.getByText(/^Updated /).waitFor();
                const next = page.getByRole('button', { name: 'Next', exact: true });
                if (await next.isEnabled()) {
                    await next.click();
                    await page.getByRole('button', { name: 'Previous', exact: true }).and(page.locator(':enabled')).waitFor();
                }
                await screenshot('consultant-leads');
            }
            await logout();
        }
        assert.equal(signedIn.size, 9);
        assert.deepEqual(errors, []);
        console.log('PASS nine Edge logins, five role homes, inquiry form, sales filter, stock refresh, error recovery and two viewport sizes');
    } finally {
        await browser.close();
    }
};

async function saveEvidence(page, name) {
    if (process.env.SCMS_SCREENSHOT_DIR) {
        await page.screenshot({ path: join(process.env.SCMS_SCREENSHOT_DIR, name + '.png') });
    }
}

module.exports.admin = async function verifyAdminBrowser(origin, admin, approvalId, profiles) {
    const browser = await launchEdge();
    try {
        const page = await browser.newPage({ viewport: { width: 1440, height: 960 } });
        await page.goto(origin);
        await page.getByLabel('Username').fill('demo.admin');
        await page.getByLabel('Password').fill(admin.password);
        await page.getByRole('button', { name: 'Sign in' }).click();
        await page.getByRole('heading', { name: 'Sales by branch and model' }).waitFor();
        async function navigate(name) {
            await page.getByRole('button', { name, exact: true }).click();
            await page.getByRole('heading', { name, exact: true }).waitFor();
        }
        async function search(value) {
            await page.getByLabel('Search').fill(String(value));
            await page.getByRole('button', { name: 'Apply filters' }).click();
        }
        await navigate('Available vehicles');
        await page.locator('#page-info').filter({ hasText: /^1–50/ }).waitFor();
        const ids = () => page.locator('#results tbody tr td:first-child').allTextContents();
        const first = await ids();
        await page.getByRole('button', { name: 'Next', exact: true }).click();
        await page.locator('#page-info').filter({ hasText: /^51–100/ }).waitFor();
        const second = await ids();
        assert.equal(second.length, 50);
        assert.equal(second.some(id => first.includes(id)), false);
        await page.getByRole('button', { name: 'Vehicle ID', exact: true }).click();
        await page.locator('th[aria-sort=ascending]').waitFor();
        assert.deepEqual(await ids(), [...second].sort((a, b) => Number(a) - Number(b)));
        await saveEvidence(page, 'push9-final-pagination');
        await search(second[0]);
        await page.getByRole('button', { name: 'Select record ' + second[0], exact: true }).waitFor();
        assert.deepEqual(await ids(), [second[0]]);
        console.log('PASS browser pagination: rows 1–50 and 51–100 were disjoint; numeric sort and exact-ID filter matched.');

        for (const profile of profiles) {
            await navigate(profile.screen);
            await search(profile.search);
            await page.getByRole('button', { name: 'Select record ' + profile.id, exact: true }).click();
            await page.getByLabel('New operation').selectOption(profile.operation);
            const form = page.getByRole('dialog');
            assert.equal(await form.getByLabel(profile.idLabel).inputValue(), String(profile.id));
            assert.equal(await form.getByLabel(profile.nameLabel).inputValue(), profile.original);
            await form.getByLabel(profile.nameLabel).fill(profile.changed);
            await form.getByRole('button', { name: 'Save operation' }).click();
            await page.getByRole('status').filter({ hasText: /saved/i }).first().waitFor();
            await page.getByRole('cell', { name: profile.changed, exact: true }).waitFor();
            await saveEvidence(page, 'push9-final-' + profile.operation);
        }

        await navigate('Approval queue');
        await search(approvalId);
        await page.getByRole('button', { name: 'View approval ' + approvalId, exact: true }).click();
        await page.getByRole('heading', { name: 'Approval history' }).waitFor();
        await page.getByLabel('New operation').selectOption('approve');
        const dialog = page.getByRole('dialog');
        assert.equal(await dialog.getByLabel('Approval ID').inputValue(), String(approvalId));
        await dialog.getByRole('button', { name: 'Save operation' }).click();
        await page.getByRole('status').filter({ hasText: /Approve request saved/ }).waitFor();
        await page.getByRole('cell', { name: 'Approved', exact: true }).waitFor();
        await saveEvidence(page, 'push9-final-approval');
        console.log('PASS browser edits and separate Administrator approval confirmation.');
    } finally {
        await browser.close();
    }
};

module.exports.expiry = async function verifyExpiry(origin, account) {
    const browser = await launchEdge();
    try {
        const page = await browser.newPage();
        await page.goto(origin);
        async function login() {
            await page.getByLabel('Username').fill('demo.admin');
            await page.getByLabel('Password').fill(account.password);
            await page.getByRole('button', { name: 'Sign in' }).click();
            await page.getByRole('heading', { name: 'Sales by branch and model' }).waitFor();
        }
        await login();
        const session = (await page.context().cookies()).find(cookie => cookie.name === 'scms');
        assert.ok(session, 'Expected application session cookie.');
        assert.equal((await page.request.get(origin + '/api/me')).status(), 200);
        await page.waitForFunction(() => !document.getElementById('console').hidden);
        await new Promise(resolve => setTimeout(resolve, 11000));
        // Present the original cookie explicitly so server expiry is verified even after Edge drops it.
        const expired = await fetch(origin + '/api/me', { headers: { cookie: session.name + '=' + session.value } });
        assert.equal(expired.status, 401);
        await page.getByRole('button', { name: 'Refresh', exact: true }).click();
        await page.getByRole('heading', { name: 'Staff sign in' }).waitFor();
        await login();
        console.log('PASS natural short-session expiry: server returned 401, Edge returned to sign-in, fresh login worked.');
    } finally {
        await browser.close();
    }
};
