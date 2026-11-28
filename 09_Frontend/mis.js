'use strict';

const misReports = {
    'mis-replenish': {
        dates: 'Current branch stock', noDates: true, homeBranch: true,
        kpis: ['shortage_lines', 'covered_by_incoming', 'transfer_lines', 'procurement_lines'],
        details: ['Recommendations', 'Suggested source branches'],
        note: 'Compare each branch and item independently. Different destinations can rely on the same surplus. Confirm current stock at the source before submitting an existing transfer or procurement operation.'
    },
    'mis-reconcile': {
        dates: 'Business event dates', homeBranch: true,
        categories: ['Payment ledger', 'Procurement expense', 'Executed refund', 'Trade-in expense',
            'Warranty postings', 'Procurement stock', 'Vehicle delivery', 'Paired stock transfer'],
        kpis: ['eligible_checks', 'reconciled', 'exceptions'],
        details: ['Exceptions', 'All eligible checks'],
        note: 'Checks compare linked records with the posting rule. An event can participate in more than one check. Review exceptions before taking corrective action.'
    },
    'mis-sales': {
        dates: 'Booking and inquiry dates', catalogue: true, consultant: true,
        kpis: ['bookings', 'completed_deliveries', 'invoiced_sales_pkr', 'booking_conversion_pct', 'delivery_conversion_pct'],
        chart: ['Model', 'completed_deliveries'], details: ['Bookings'],
        note: 'Booking-month cohorts. Sales value is paid invoiced value for completed deliveries. Booking conversion uses sales inquiries in the same filter range.'
    },
    'mis-inventory': {
        dates: 'Vehicle receipt dates', catalogue: true,
        kpis: ['available', 'reserved', 'sold', 'delivered', 'slow_moving', 'low_stock_parts', 'committed_stock_pct', 'bay_utilization_pct'],
        chart: ['Branch', 'available'], details: ['Vehicles (oldest first)', 'Parts at reorder point', 'Service bays'],
        note: 'Current statuses and stock age. Delivered vehicles are historical. Vehicle filters apply only to vehicles. Parts and bays reflect current conditions.'
    },
    'mis-leads': {
        dates: 'Inquiry dates', catalogue: true, consultant: true,
        kpis: ['inquiries', 'uncontacted_hot', 'average_response_minutes', 'booking_conversion_pct', 'delivery_conversion_pct', 'average_booking_to_delivery_hours'],
        chart: ['Inquiry month', 'inquiries'], details: ['Inquiries'],
        note: 'Inquiry-month cohorts with current outcomes. Consultant means latest assignment. First recorded contact uses the inquiry timestamp or its Contacted history event.'
    },
    'mis-finance': {
        dates: 'Posting and invoice dates',
        kpis: ['sales_receipts_pkr', 'expenses_pkr', 'refunds_pkr', 'net_receipts_pkr', 'net_cash_pkr', 'outstanding_pkr'],
        chart: ['Ledger month', 'net_cash_pkr'], details: ['Ledger postings', 'Outstanding invoices', 'Budget versus actual'],
        note: 'Demo data in PKR. Invoice balances include all recorded payments for invoices issued in the range. Budget compares complete months inside the range.'
    },
    'mis-approvals': {
        dates: 'Request dates',
        kpis: ['pending', 'approved', 'rejected', 'approval_rate_pct', 'average_decision_hours', 'pending_at_policy_threshold'],
        chart: ['Request type', 'requests'], details: ['Requests (policy threshold first)'],
        note: 'Executed requests count as approved. The rate uses decided requests. Pending requests at a positive policy threshold are the available priority indicator.'
    }
};

function misCaption(name) {
    return name === 'pending_at_policy_threshold' ? 'Pending at policy threshold' :
        label(name.replace(/_pct$/, ' (%)'));
}

function setupMis(area) {
    const config = misReports[area.key];
    const fields = $('mis-filters');
    $('search').parentElement.hidden = !!config || area.key === 'variants';
    $('mis-toolbar').hidden = !config;
    fields.replaceChildren();
    document.body.classList.toggle('mis-page', !!config);
    if (!config) return;
    const filters = state.mis[area.key] ||= { branch: '', from: '', to: '', make: '', model: '', consultant: '', detail: '0' };
    state.branch = filters.branch;
    $('branch-filter').value = filters.branch;
    if (config.homeBranch && state.me.role !== 'Administrator') {
        $('branch-filter').parentElement.hidden = true;
    }
    $('mis-note').textContent = config.note + ' All figures use demonstration data.';
    $('mis-dates').textContent = config.dates + (config.noDates ? '' : ' (Pakistan time)');
    $('mis-detail').replaceChildren(option('0', 'Summary'), ...config.details.map((name, i) => option(i + 1, name)));
    $('mis-detail').value = filters.detail;
    $('mis-csv').disabled = true;
    $('mis-print').disabled = true;
    for (const name of ['from', 'to', 'make', 'model', 'consultant']) {
        if (config.noDates || ['make', 'model'].includes(name) && !config.catalogue || name === 'consultant' && !config.consultant) continue;
        const caption = node('label', name === 'consultant' ? 'Consultant ID' : label(name));
        const input = node(['make', 'model'].includes(name) ? 'select' : 'input');
        input.name = name;
        if (input.tagName === 'SELECT') input.append(option('', 'All ' + name + 's'));
        else if (name === 'consultant') {
            input.type = 'number';
            input.min = 1;
            input.max = 2147483647;
        } else {
            input.type = 'date';
            input.min = '1900-01-01';
            input.max = '9999-12-30';
        }
        input.value = filters[name];
        caption.append(input);
        fields.append(caption);
    }
    if (config.categories) {
        const caption = node('label', 'Check category');
        const input = node('select');
        input.name = 'category';
        input.append(option('', 'All check categories'), ...config.categories.map((name, i) => option(i + 1, name)));
        input.value = filters.category || '';
        caption.append(input);
        fields.append(caption);
    }
    if (config.catalogue) populateMisCatalogue(area, fields, filters);
}

async function populateMisCatalogue(area, fields, filters) {
    const session = state.me;
    try {
        state.catalogue ||= (await api('/api/data/variants')).rows;
        if (state.me !== session || state.area !== area) return;
        const make = fields.querySelector('[name=make]');
        const model = fields.querySelector('[name=model]');
        const makes = new Map(state.catalogue.map(row => [row.make_id, row.make_name]));
        make.append(...Array.from(makes, ([id, name]) => option(id, name)));
        make.value = filters.make;
        function setModels(selected) {
            const models = new Map(state.catalogue.filter(row => !make.value || String(row.make_id) === make.value)
                .map(row => [row.model_id, make.value ? row.model_name : row.make_name + ' ' + row.model_name]));
            model.replaceChildren(option('', 'All models'), ...Array.from(models, ([id, name]) => option(id, name)));
            model.value = selected;
        }
        setModels(filters.model);
        make.addEventListener('change', () => setModels(''));
    } catch {
        if (state.me === session && state.area === area) message('notice', 'Could not load the make and model choices.', 'error');
    }
}

function applyMisFilters() {
    const form = $('filters');
    const current = state.mis[state.area.key];
    for (const field of ['branch', 'from', 'to', 'make', 'model', 'consultant', 'category']) current[field] = form.elements.namedItem(field)?.value || '';
    state.branch = current.branch;
    state.offset = 0;
    state.sort = null;
    return loadData();
}

function renderMisSummary() {
    const config = misReports[state.area.key];
    const section = $('summary');
    const total = state.rows.find(row => row.section === 'Total');
    section.hidden = !total;
    if (!total) return;
    const kpis = node('dl', null, 'mis-kpis');
    for (const key of config.kpis) {
        const card = node('div');
        card.append(node('dt', misCaption(key)), node('dd', total[key] == null ? 'Unavailable' : display(key, total[key])));
        kpis.append(card);
    }
    section.replaceChildren(kpis);
    if (!config.chart) return;
    const [dimension, metric] = config.chart;
    const rows = state.rows.filter(row => row.section === dimension);
    if (dimension.includes('month')) rows.sort((a, b) => a.label.localeCompare(b.label));
    const chartRows = dimension.includes('month') ? rows.slice(-8) : rows.slice(0, 8);
    const max = Math.max(1, ...chartRows.map(row => Math.abs(row[metric])));
    const chart = node('div', null, 'bars');
    for (const row of chartRows) {
        const line = node('div', null, 'bar mis-bar');
        const bar = node('meter');
        bar.max = max;
        bar.value = Math.abs(row[metric]);
        bar.setAttribute('aria-label', row.label + ' ' + misCaption(metric));
        if (row[metric] < 0) line.dataset.negative = 'true';
        line.append(node('span', row.label), bar, node('span', display(metric, row[metric]), 'number'));
        chart.append(line);
    }
    if (chartRows.length) section.append(node('h2', misCaption(metric) + ' by ' + dimension.toLowerCase()), chart);
}

function csvValue(value) {
    let text = String(value ?? '');
    if (typeof value === 'string' && /^[\s]*[=+@\-\t\r\n]/.test(text)) text = "'" + text;
    return '"' + text.replaceAll('"', '""') + '"';
}

$('mis-detail').addEventListener('change', () => {
    state.mis[state.area.key].detail = $('mis-detail').value;
    applyMisFilters();
});
$('mis-csv').addEventListener('click', () => {
    const columns = Object.keys(state.rows[0]);
    const rows = [columns.map(csvValue).join(','), ...state.rows.map(row => columns.map(key => csvValue(row[key])).join(','))];
    const url = URL.createObjectURL(new Blob(['\ufeff' + rows.join('\r\n') + '\r\n'], { type: 'text/csv;charset=utf-8' }));
    const link = node('a');
    link.href = url;
    link.download = state.area.key + (state.mis[state.area.key].detail === '0' ? '-summary' : '-page-' + (state.offset / 50 + 1)) + '.csv';
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
});
$('mis-print').addEventListener('click', () => window.print());
