'use strict';

const $ = id => document.getElementById(id);
const number = new Intl.NumberFormat('en-PK', { maximumFractionDigits: 2 });
const timestamp = new Intl.DateTimeFormat('en-PK', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Karachi' });
const statusTone = {
    Approved: 'positive', Paid: 'positive', Completed: 'positive', Delivered: 'positive', Received: 'positive', Executed: 'positive',
    Pending: 'waiting', Queued: 'waiting', Requested: 'waiting', WaitingParts: 'waiting', Urgent: 'waiting',
    Rejected: 'negative', Cancelled: 'negative', Lost: 'negative'
};
const state = { me: null, area: null, rows: [], offset: 0, branch: '', search: '', sort: null, active: null, selected: null, load: null, mis: {} };

function node(tag, content, className) {
    const element = document.createElement(tag);
    if (content != null) element.textContent = content;
    if (className) element.className = className;
    return element;
}

function option(value, label) {
    return new Option(label, value);
}

function label(key) {
    return key.replaceAll('_', ' ').replace(/\b(pkr|id|sku)\b/gi, word => word.toUpperCase())
        .replace(/^./, first => first.toUpperCase());
}

function message(id, content, tone) {
    const element = $(id);
    element.textContent = content;
    element.dataset.tone = tone || '';
    if (id === 'notice') element.hidden = !content;
}

async function api(url, { body, signal } = {}) {
    const response = await fetch(url, body ? {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body)
    } : { signal });
    if (response.status === 401 && state.me) showLogin('Your session ended. Sign in to continue.');
    if (!response.ok) {
        const data = await response.json().catch(() => null);
        throw new Error(data?.error || 'The request failed. Try again.');
    }
    return response.json();
}

function showLogin(content = '') {
    state.load?.abort();
    state.me = null;
    state.area = null;
    state.rows = [];
    state.selected = null;
    state.active = null;
    state.branches = [];
    state.mis = {};
    state.catalogue = null;
    $('operation').close();
    $('fields').replaceChildren();
    $('results').replaceChildren();
    $('summary').replaceChildren();
    $('navigation').replaceChildren();
    $('console').hidden = true;
    $('login').hidden = false;
    message('login-message', content, 'error');
}

async function showConsole() {
    const me = await api('/api/me');
    const branches = await api('/api/branches');
    state.me = me;
    state.branches = branches;
    $('user').textContent = me.username;
    $('branch').textContent = me.role.replace(/([a-z])([A-Z])/g, '$1 $2') + ' · ' + me.branch;
    $('branch-filter').replaceChildren(option('', 'All branches'), ...branches.map(branch => option(branch.branch_id, branch.branch_code + ' · ' + branch.city)));
    const groups = Map.groupBy(me.areas, area => area.group);
    $('navigation').replaceChildren(...Array.from(groups, ([group, areas]) => {
        const list = node('div', null, 'nav-group');
        list.append(node('p', group));
        for (const area of areas) {
            const button = node('button', area.title);
            button.dataset.area = area.key;
            button.addEventListener('click', () => openArea(area.key));
            list.append(button);
        }
        return list;
    }));
    $('login').hidden = true;
    $('console').hidden = false;
    message('notice', '');
    await openArea(me.home);
}

function openArea(key, search = '') {
    const area = state.me.areas.find(area => area.key === key);
    state.area = area;
    state.offset = 0;
    state.sort = null;
    state.search = search;
    state.branch = '';
    state.selected = null;
    state.rows = [];
    $('branch-filter').value = state.branch;
    $('branch-filter').parentElement.hidden = ['approval-history', 'invoice-lines', 'variants', 'suppliers', 'audit'].includes(key) ||
        (['jobs', 'bays'].includes(key) && state.me.role === 'WorkshopManager');
    $('search').value = search;
    $('search').placeholder = { 'approval-history': 'Approval ID', 'invoice-lines': 'Invoice ID', 'my-sales': 'YYYY-MM' }[key] || 'ID, status or name';
    $('search').parentElement.hidden = key === 'variants';
    $('group').textContent = area.group;
    $('title').textContent = area.title;
    for (const button of $('navigation').querySelectorAll('button')) {
        if (button.dataset.area === key) button.setAttribute('aria-current', 'page');
        else button.removeAttribute('aria-current');
    }
    fillActions();
    setupMis(area);
    document.dispatchEvent(new CustomEvent('scms:area', {detail: key}));
    return loadData();
}

const receiptActions = ['parts-receive', 'vehicle-receive'];

function fillActions() {
    const actions = state.me.actions.filter(action => !receiptActions.includes(action.key));
    const groups = Map.groupBy(actions, action => action.group);
    const all = Array.from(groups, ([group, actions]) => {
        const choices = node('optgroup');
        choices.label = group;
        for (const action of actions) choices.append(option(action.key, action.title));
        return choices;
    });
    $('actions').replaceChildren(option('', 'Choose an operation'), ...all);
}

function display(key, value) {
    if (value == null) return '—';
    if (/_at$/.test(key)) return timestamp.format(new Date(value));
    if (key === 'transaction_date') return String(value).slice(0, 10);
    if (key === 'month_start') return String(value).slice(0, 7);
    if (typeof value === 'number' && !/_id$/.test(key)) return number.format(value);
    return String(value);
}

function filterBy(branch, search) {
    state.branch = branch;
    state.search = search;
    state.offset = 0;
    $('search').value = search;
    $('branch-filter').value = branch;
    loadData();
}

function renderSummary() {
    const { rows, area } = state;
    if (misReports[area.key]) return renderMisSummary();
    const section = $('summary');
    const hasStatus = rows.some(row => row.status);
    if (!rows.length || (!area.chart && !hasStatus)) {
        section.hidden = true;
        return;
    }
    const buckets = new Map();
    for (const row of rows) {
        const group = area.chart ? row.branch_code : row.status;
        const bucket = buckets.get(group) || { amount: 0, branch: String(row.branch_id ?? '') };
        bucket.amount += area.chart ? Number(row[area.chart]) : 1;
        buckets.set(group, bucket);
    }
    const top = [...buckets].sort((left, right) => right[1].amount - left[1].amount).slice(0, 6);
    const maximum = Math.max(1, ...top.map(([, bucket]) => bucket.amount));
    const bars = node('div', null, 'bars');
    for (const [key, bucket] of top) {
        const bar = node('button', null, 'bar');
        const meter = node('meter');
        meter.max = maximum;
        meter.value = bucket.amount;
        const tip = key + ': ' + number.format(bucket.amount);
        meter.setAttribute('aria-label', tip);
        bar.dataset.tooltip = tip;
        bar.title = tip;
        bar.append(node('span', key), meter, node('span', number.format(bucket.amount), 'number'));
        bar.addEventListener('click', () => area.chart ? filterBy(bucket.branch, state.search) : filterBy(state.branch, key));
        bars.append(bar);
    }
    const overview = node('div', null, 'summary-overview');
    const metric = node('div', null, 'page-metric');
    metric.append(node('strong', number.format(rows.length)), node('span', 'Records on this page'));
    overview.append(metric, bars);
    section.replaceChildren(node('h2', area.chart ? label(area.chart) + ' by branch' : 'Records by status'), overview);
    section.hidden = false;
}

function renderTable() {
    const { area, rows, sort } = state;
    const isMis = !!misReports[area.key];
    const misDetail = isMis && state.mis[area.key].detail !== '0';
    if (!rows.length) {
        const prompts = {
            'mis-reconcile': 'No exceptions or eligible records match these filters.',
            'mis-replenish': 'No shortages or source proposals match this view.',
            'approval-history': 'Enter an approval ID to see its history.',
            'invoice-lines': 'Choose an invoice from the invoice list or enter its ID.'
        };
        $('results').replaceChildren(node('p', (!state.search && prompts[area.key]) || 'No records match the filters.', 'empty'));
    } else {
        const table = node('table');
        const columns = Object.keys(rows[0]).filter(key => key !== 'can_receive');
        const showReceipt = area.key === 'procurement' && state.me.actions.some(action => receiptActions.includes(action.key));
        const header = table.createTHead().insertRow();
        for (const key of columns) {
            const cell = node('th');
            cell.scope = 'col';
            if (sort?.key === key) cell.setAttribute('aria-sort', sort.direction === 1 ? 'ascending' : 'descending');
            const button = node('button', (isMis ? misCaption(key) : label(key)) + (sort?.key === key ? (sort.direction === 1 ? ' ↑' : ' ↓') : ''));
            button.addEventListener('click', () => {
                state.sort = { key, direction: sort?.key === key ? -sort.direction : 1 };
                renderTable();
            });
            cell.append(button);
            header.append(cell);
        }
        if (showReceipt) {
            const cell = node('th', 'Receipt');
            cell.scope = 'col';
            header.append(cell);
        }
        const sorted = sort ? [...rows].sort((left, right) => {
            const a = left[sort.key];
            const b = right[sort.key];
            const compare = typeof a === 'number' && typeof b === 'number' ? a - b :
                String(a ?? '').localeCompare(String(b ?? ''), undefined, { numeric: true });
            return sort.direction * compare;
        }) : rows;
        const body = table.createTBody();
        for (const row of sorted) {
            const tr = body.insertRow();
            tr.classList.toggle('is-selected', state.selected === row);
            for (const key of columns) {
                const cell = tr.insertCell();
                const value = display(key, row[key]);
                if (isMis && key === 'label' && row.section === 'Branch') {
                    const detail = node('button', value, 'item-link');
                    detail.addEventListener('click', () => {
                        const branch = state.branches.find(item => item.branch_code === row.label);
                        if (!branch) return;
                        $('branch-filter').value = branch.branch_id;
                        $('mis-detail').value = '1';
                        $('mis-detail').dispatchEvent(new Event('change'));
                    });
                    cell.append(detail);
                } else if (isMis && key === 'approval_request_id') {
                    const history = node('button', value, 'item-link number');
                    history.addEventListener('click', () => openArea('approval-history', String(row[key])));
                    cell.append(history);
                } else if (area.key === 'mis-reconcile' && key === 'reference') {
                    const detail = node('details');
                    detail.append(node('summary', value));
                    const context = node('p', row.related + ' · ' + row.branch_code);
                    detail.append(context);
                    const linked = {
                        'Procurement expense': ['procurement', row.reference],
                        'Procurement stock': ['procurement', row.reference],
                        'Executed refund': ['approval-history', row.reference.replace('Approval ', '')],
                        'Vehicle delivery': ['bookings', row.reference]
                    }[row.category];
                    if (linked && !row.reference.startsWith('Vehicle ') && state.me.areas.some(a => a.key === linked[0])) {
                        const link = node('button', 'Open related record', 'item-link');
                        link.type = 'button';
                        link.addEventListener('click', () => openArea(linked[0], linked[1]));
                        detail.append(link);
                    }
                    cell.append(detail);
                } else if (area.key === 'mis-replenish' && key === 'sku') {
                    const link = node('button', value, 'item-link number');
                    link.type = 'button';
                    link.addEventListener('click', () => openArea('stock', value));
                    cell.append(link);
                } else if (key === 'status' || key === 'priority' || key === 'recommendation') {
                    const badge = node('span', value, 'status');
                    const decisionTone = {
                        'Reconciled': 'positive', 'Missing': 'negative', 'Duplicate': 'negative', 'Mismatch': 'negative',
                        'Wait for ordered stock': 'waiting', 'Transfer stock': 'positive',
                        'Transfer and procure': 'waiting', 'Procure stock': 'waiting'
                    };
                    badge.dataset.state = statusTone[value] || decisionTone[value] || '';
                    if (value === 'Urgent' || value === 'Overdue') badge.classList.add('attention');
                    cell.append(badge);
                } else if (key === columns[0] && key.endsWith('_id') && (key !== 'branch_id' || area.key === 'branch-register')) {
                    const item = node('button', value, 'item-link number');
                    const verb = { approvals: 'View approval ', invoices: 'View invoice ' }[area.key] || 'Select record ';
                    item.setAttribute('aria-label', verb + value);
                    item.addEventListener('click', () => {
                        if (area.key === 'approvals') return openArea('approval-history', String(row[key]));
                        if (area.key === 'invoices') return openArea('invoice-lines', String(row[key]));
                        state.selected = row;
                        table.querySelector('.is-selected')?.classList.remove('is-selected');
                        tr.classList.add('is-selected');
                        message('notice', `Selected ${label(key).toLowerCase()} ${value}. Matching fields will be filled in the next operation.`, 'success');
                    });
                    cell.append(item);
                } else {
                    if (typeof row[key] === 'number' || key.endsWith('_id') || key.endsWith('_no')) cell.classList.add('number');
                    cell.textContent = value;
                }
            }
            if (showReceipt) {
                const cell = tr.insertCell();
                const key = row.order_type === 'Vehicle' ? 'vehicle-receive' : 'parts-receive';
                const action = state.me.actions.find(candidate => candidate.key === key);
                if (row.can_receive && action) {
                    const receive = node('button', action.title, 'item-link');
                    receive.addEventListener('click', () => openOperation(action, row));
                    cell.append(receive);
                }
            }
        }
        $('results').replaceChildren(table);
    }
    const unpaged = ['approval-history', 'variants'].includes(area.key) || isMis && !misDetail;
    $('page-info').textContent = rows.length ? `${state.offset + 1}–${state.offset + rows.length} · sort applies to this page` : '0 records on this page';
    $('previous').disabled = unpaged || state.offset === 0;
    $('next').disabled = unpaged || rows.length < 50;
    if (isMis) {
        $('page-info').textContent = misDetail ? $('page-info').textContent : rows.length + ' summary rows';
        $('mis-csv').disabled = !rows.length;
        $('mis-print').disabled = !rows.length;
    }
}

async function loadData(background = false) {
    if (!state.area || (background && state.load)) return;
    state.load?.abort();
    const controller = new AbortController();
    const area = state.area;
    state.load = controller;
    if (!background) {
        $('results').setAttribute('aria-busy', 'true');
        $('freshness').textContent = 'Loading data…';
        const frame = node('div', null, 'table-skeleton');
        frame.setAttribute('aria-hidden', 'true');
        frame.append(...Array.from({length: 4}, () => node('span')));
        $('results').replaceChildren(node('p', 'Loading records…', 'sr-only'), frame);
        if (misReports[area.key]) {
            $('summary').hidden = true;
            $('mis-csv').disabled = true;
            $('mis-print').disabled = true;
            $('previous').disabled = true;
            $('next').disabled = true;
        }
    }
    try {
        const query = new URLSearchParams({ branch: state.branch, offset: state.offset, search: state.search });
        if (misReports[area.key]) {
            for (const [name, value] of Object.entries(state.mis[area.key])) query.set(name, value);
            $('mis-print-filters').textContent = Array.from($('filters').querySelectorAll('input, select'))
                .filter(field => field.value && field.name !== 'search')
                .map(field => label(field.name) + ' ' + (field.selectedOptions?.[0]?.textContent || field.value))
                .join(' · ') || 'All dates and branches';
        }
        const { rows } = await api('/api/data/' + area.key + '?' + query, { signal: controller.signal });
        if (controller.signal.aborted) return;
        if (!background || JSON.stringify(rows) !== JSON.stringify(state.rows)) {
            state.rows = rows;
            renderSummary();
            renderTable();
            document.dispatchEvent(new CustomEvent('scms:records', {detail: {area, rows, background}}));
        }
        $('freshness').textContent = (area.live ? 'Refreshes every 8 s · ' : 'Updated ') +
            new Date().toLocaleTimeString('en-PK', { timeZone: 'Asia/Karachi' });
    } catch (error) {
        if (controller.signal.aborted || !state.me) return;
        $('freshness').textContent = 'Could not refresh';
        if (!background) {
            $('summary').hidden = true;
            $('results').replaceChildren(node('p', error.message, 'empty'));
        }
    } finally {
        if (state.load === controller) {
            state.load = null;
            $('results').setAttribute('aria-busy', 'false');
        }
    }
}

function inputFor(field, action, receiptLine) {
    let input;
    if (field.type === 'choice' || field.type === 'branch') {
        input = node('select');
        if (field.type === 'branch') {
            input.append(option('', 'Choose a branch'), ...state.branches.map(branch => option(branch.branch_id, branch.branch_code + ' · ' + branch.city)));
        } else {
            const values = state.me.role === 'WorkshopManager' && field.name === 'inquiry_type' ? ['Service'] : field.values;
            if (field.optional) input.append(option('', 'None'));
            input.append(...values.map(value => option(value, value.replace(/([a-z])([A-Z])/g, '$1 $2'))));
        }
    } else {
        input = node('input');
        if (field.type === 'date') input.type = 'datetime-local';
        if (field.type === 'bit') input.type = 'checkbox';
        if (field.type === 'secret') input.type = 'password';
        if (field.type === 'uuid') input.type = 'hidden';
        if (['id', 'big', 'whole', 'money'].includes(field.type)) {
            input.inputMode = field.type === 'money' ? 'decimal' : 'numeric';
            input.pattern = field.type === 'money' ? '[0-9]+(\\.[0-9]{1,2})?' : '[0-9]+';
        }
        if (field.max) input.maxLength = field.max;
    }
    const selected = receiptLine ? { procurement_order_id: receiptLine.procurement_order_id,
        line_no: receiptLine.line_no, expected_received: receiptLine.received_quantity } : state.selected;
    if (receiptLine && Object.hasOwn(selected, field.name)) input.readOnly = true;
    if (receiptLine && field.name === 'quantity') {
        input.type = 'number';
        input.min = '1';
        input.max = String(receiptLine.outstanding_quantity);
        input.step = '1';
    }
    const profileArea = { 'edit-branch': 'branch-register', 'edit-employee': 'employees' }[action.key];
    const profileFields = action.key === 'edit-branch' ? { profile_id: 'branch_id' }
        : { profile_id: 'employee_id', name: 'first_name' };
    const selectedValue = (profileArea ? (state.area.key === profileArea ? selected?.[profileFields[field.name] ?? field.name] : undefined)
        : selected?.[field.name]) ??
        (field.name === 'agreed_price' ? selected?.offer_price_pkr : undefined) ??
        (field.name === 'from_branch_id' ? selected?.branch_id : undefined);
    if (field.type === 'uuid') input.value = crypto.randomUUID();
    else if (selectedValue != null && field.name !== 'status' && field.name !== 'priority') input.value = selectedValue;
    else if (field.type === 'branch' && field.name === 'branch_id') input.value = state.me.branchId;
    else if (field.value != null) input.value = field.value;
    if (field.name === 'approval_request_id' && state.area.key === 'approval-history' && /^\d+$/.test(state.search)) input.value = state.search;
    if (action.key === 'inquiry' && state.me.role === 'WorkshopManager' && field.type === 'branch') {
        input.value = state.me.branchId;
        input.disabled = true;
    }
    input.name = field.name;
    input.required = !field.optional && field.type !== 'bit' && field.type !== 'uuid';
    if (field.type === 'uuid') return input;
    const caption = node('label', field.label + (field.optional ? ' (optional)' : ''));
    caption.append(input);
    return caption;
}

function openOperation(action, receiptLine) {
    state.active = action;
    $('operation-title').textContent = action.title;
    $('fields').replaceChildren(...action.fields.map(field => inputFor(field, action, receiptLine)));
    message('operation-message', receiptLine ? 'Outstanding quantity: ' + receiptLine.outstanding_quantity : '');
    $('operation').showModal();
}

$('actions').addEventListener('change', event => {
    const action = state.me.actions.find(candidate => candidate.key === event.target.value);
    event.target.value = '';
    if (action) openOperation(action);
});

$('close-operation').addEventListener('click', () => $('operation').close());
$('operation').addEventListener('close', () => $('fields').replaceChildren());
$('operation-form').addEventListener('submit', async event => {
    event.preventDefault();
    const action = state.active;
    const form = event.currentTarget;
    const save = form.querySelector('button[type=submit]');
    save.disabled = true;
    message('operation-message', 'Saving…');
    try {
        const body = Object.fromEntries(action.fields.map(field => {
            const input = form.elements.namedItem(field.name);
            const value = field.type === 'bit' ? input.checked : field.type === 'date' && input.value
                ? new Date(input.value).toISOString() : input.value;
            return [field.name, value];
        }));
        const { result } = await api('/api/actions/' + action.key, { body });
        if (!state.me) return;
        const ids = Object.entries(result).filter(([, value]) => value != null).map(([key, value]) => label(key) + ' ' + value);
        const success = action.key === 'assign' && !result.assignment_id ? 'No consultant was available. The database raised an unassigned lead alert.'
            : `${action.title} saved${ids.length ? ' · ' + ids.join(' · ') : ''}.`;
        if (state.active === action) $('operation').close();
        message('notice', success, 'success');
        $('notice').classList.remove('toast-in');
        requestAnimationFrame(() => $('notice').classList.add('toast-in'));
        await loadData();
    } catch (error) {
        if (state.active === action) message('operation-message', error.message, 'error');
    } finally {
        save.disabled = false;
    }
});

const loginPassword = $('login-password');
const passwordToggle = $('password-toggle');
function showLoginPassword(visible) {
    loginPassword.type = visible ? 'text' : 'password';
    passwordToggle.setAttribute('aria-pressed', String(visible));
    passwordToggle.textContent = visible ? 'Hide' : 'Show';
}
passwordToggle.addEventListener('click', () => showLoginPassword(loginPassword.type === 'password'));

$('login-form').addEventListener('submit', async event => {
    event.preventDefault();
    const form = event.currentTarget;
    const button = form.querySelector('button[type=submit]');
    button.disabled = true;
    message('login-message', 'Signing in…');
    try {
        await api('/api/login', { body: Object.fromEntries(new FormData(form)) });
        form.reset();
        showLoginPassword(false);
        await showConsole();
    } catch (error) {
        message('login-message', error.message, 'error');
    } finally {
        button.disabled = false;
    }
});

$('logout').addEventListener('click', async () => {
    try {
        await api('/api/logout', { body: {} });
        showLogin();
    } catch (error) {
        message('notice', error.message, 'error');
    }
});
$('filters').addEventListener('submit', event => {
    event.preventDefault();
    if (misReports[state.area.key]) return applyMisFilters();
    filterBy($('branch-filter').value, $('search').value.trim());
});
$('refresh').addEventListener('click', () => loadData());
$('previous').addEventListener('click', () => { state.offset = Math.max(0, state.offset - 50); loadData(); });
$('next').addEventListener('click', () => { state.offset += 50; loadData(); });
setInterval(() => {
    if (state.area?.live && document.visibilityState === 'visible' && !$('operation').open) loadData(true);
}, 8000);
document.addEventListener('DOMContentLoaded', () => {
    showConsole().catch(error => showLogin(error.message === 'Sign in to continue.' ? '' : error.message));
});


const navToggle = $('nav-toggle');
const sidebar = navToggle.closest('aside');
function setNavigation(open) {
    sidebar.classList.toggle('nav-open', open);
    navToggle.setAttribute('aria-expanded', String(open));
}
navToggle.addEventListener('click', () => setNavigation(!sidebar.classList.contains('nav-open')));
$('navigation').addEventListener('click', event => {
    if (event.target.closest('button') && getComputedStyle(navToggle).display !== 'none') {
        setNavigation(false);
        navToggle.focus();
    }
});
