(() => {
    'use strict';
    const motion = matchMedia('(prefers-reduced-motion: reduce)');
    const gallery = document.querySelector('.login-brand');
    const photos = [...gallery.querySelectorAll('.login-vehicle')];
    const controls = [...gallery.querySelectorAll('[data-slide]')];
    const play = document.getElementById('hero-play');
    let slide = 0;
    let timer;
    let paused = motion.matches;
    function selectSlide(index) {
        slide = index;
        photos.forEach((photo, i) => photo.classList.toggle('is-active', i === index));
        controls.forEach((button, i) => button.setAttribute('aria-pressed', String(i === index)));
    }
    function schedule() {
        clearInterval(timer);
        play.textContent = paused ? 'Play' : 'Pause';
        play.setAttribute('aria-label', paused ? 'Play slideshow' : 'Pause slideshow');
        if (!paused && !document.hidden) {
            timer = setInterval(() => {
                if (!document.getElementById('login').hidden && !gallery.matches(':focus-within')) {
                    selectSlide((slide + 1) % photos.length);
                }
            }, 6200);
        }
    }
    controls.forEach((button, i) => button.addEventListener('click', () => {
        selectSlide(i);
        schedule();
    }));
    play.addEventListener('click', () => { paused = !paused; schedule(); });
    motion.addEventListener('change', () => { paused = motion.matches; schedule(); });
    document.addEventListener('visibilitychange', schedule);
    schedule();

    function addTilt(element, scale) {
        let frame;
        element.addEventListener('pointermove', event => {
            if (motion.matches || event.pointerType !== 'mouse') return;
            cancelAnimationFrame(frame);
            frame = requestAnimationFrame(() => {
                const box = element.getBoundingClientRect();
                const x = (event.clientX - box.left) / box.width - .5;
                const y = (event.clientY - box.top) / box.height - .5;
                element.style.setProperty('--look-x', x * scale + 'px');
                element.style.setProperty('--look-y', y * scale + 'px');
                element.style.setProperty('--look-tilt', x * 4 + 'deg');
            });
        });
        element.addEventListener('pointerleave', () => {
            cancelAnimationFrame(frame);
            for (const key of ['--look-x', '--look-y', '--look-tilt']) element.style.removeProperty(key);
        });
    }
    addTilt(gallery, 26);

    const insights = document.getElementById('insights');
    const highlights = document.getElementById('highlights');
    const metrics = {
        'sales-report': [['Delivered sales', 'delivered_sales'], ['Invoiced sales', 'invoiced_sales_pkr', 'PKR']],
        leads: [['Hot leads', row => row.priority === 'Hot'], ['In negotiation', row => row.status === 'Negotiation']],
        stock: [['Available units', 'available_qty'], ['At reorder level', row => row.available_qty <= row.reorder_level]],
        jobs: [['Urgent jobs', row => row.priority === 'Urgent'], ['In progress', row => row.status === 'InProgress']],
        bays: [['Free bays', row => row.status === 'Free'], ['Occupied bays', row => row.status === 'Occupied']],
        ledger: [['Cash in', 'inflow_pkr', 'PKR'], ['Cash out', 'outflow_pkr', 'PKR']],
        approvals: [['Pending approval', row => row.status === 'Pending'], ['Approved', row => row.status === 'Approved']],
        procurement: [['Outstanding units', 'outstanding_quantity'], ['Eligible receipt lines', row => row.can_receive]],
        bookings: [['Pending bookings', row => row.status === 'Pending'], ['Confirmed bookings', row => row.status === 'Confirmed']]
    };
    const integer = new Intl.NumberFormat('en-PK', { maximumFractionDigits: 0 });
    const money = new Intl.NumberFormat('en-PK', { maximumFractionDigits: 2 });
    const counter = (value, unit, animate) => {
        const visible = node('strong', '', 'counter');
        visible.setAttribute('aria-hidden', 'true');
        const format = amount => (unit ? unit + ' ' + money.format(amount) : integer.format(amount));
        visible.textContent = format(value);
        if (animate && !motion.matches && value !== 0) {
            const start = performance.now();
            function advance(now) {
                if (!visible.isConnected) return;
                const step = Math.min((now - start) / 410, 1);
                visible.textContent = format(value * (1 - (1 - step) ** 3));
                if (step < 1) requestAnimationFrame(advance);
            }
            requestAnimationFrame(advance);
        }
        return [visible, node('span', format(value), 'sr-only')];
    };
    function renderMetrics(area, rows, background) {
        const definitions = metrics[area.key];
        insights.hidden = !rows.length || !definitions;
        insights.replaceChildren();
        if (insights.hidden) return;
        const current = [['Records on this page', () => true], ...definitions];
        current.forEach(([name, selector, unit], index) => {
            const value = rows.reduce((sum, row) => sum + (typeof selector === 'function' ? Number(Boolean(selector(row))) : Number(row[selector]) || 0), 0);
            const card = node('article', null, 'insight');
            if (!background) card.classList.add('arrive');
            card.style.setProperty('--i', index);
            card.append(node('span', name, 'insight-label'), ...counter(value, unit, !background));
            addTilt(card, 12);
            insights.append(card);
        });
    }
    function badge(text) {
        const tag = node('span', text, 'status');
        tag.dataset.state = statusTone[text] || '';
        if (text === 'Urgent' || text === 'Overdue') tag.classList.add('attention');
        return tag;
    }
    const cardFields = {
        vehicles: row => [[row.make_name, row.model_name].join(' '), [row.variant_name, row.model_year, row.branch_code], row.condition],
        leads: row => ['Inquiry ' + row.inquiry_id, [row.inquiry_type, row.branch_code, 'Score ' + row.lead_score], row.priority],
        jobs: row => [row.job_no, [row.job_type, row.bay_no == null ? 'Waiting for a bay' : 'Bay ' + row.bay_no], row.priority === 'Urgent' ? 'Urgent' : row.status],
        bays: row => ['Bay ' + row.bay_no, [row.workshop_name, row.bay_type], row.status],
        bookings: row => [row.booking_no, [row.payment_mode, row.branch_code], row.status]
    };
    function renderHighlights(area, rows, background) {
        const describe = cardFields[area.key];
        highlights.hidden = !describe || !rows.length;
        highlights.replaceChildren();
        if (highlights.hidden) return;
        const grid = node('div', null, 'highlight-grid');
        rows.slice(0, 3).forEach((row, index) => {
            const [title, details, status] = describe(row);
            const card = node('article', null, 'record-card');
            if (!background) card.classList.add('arrive');
            card.style.setProperty('--i', index);
            if (area.key === 'vehicles') {
                const picture = node('img');
                picture.src = index % 2 ? '/showroom-red.webp' : '/showroom.webp';
                picture.alt = '';
                picture.loading = 'lazy';
                const cover = node('div', null, 'vehicle-cover');
                cover.append(picture, node('span', 'Illustrative showroom photo', 'photo-note'));
                card.append(cover);
            }
            const body = node('div', null, 'record-card-body');
            const heading = node('h2', title);
            const meta = node('p', details.filter(value => value != null).join(' · '));
            body.append(heading, meta);
            if (status) body.append(badge(status));
            card.append(body);
            grid.append(card);
        });
        highlights.append(grid);
    }
    document.addEventListener('scms:area', () => {
        insights.hidden = highlights.hidden = true;
        const workspace = document.querySelector('.workspace');
        workspace.classList.remove('page-enter');
        requestAnimationFrame(() => workspace.classList.add('page-enter'));
    });
    document.addEventListener('scms:records', ({detail: {area, rows, background}}) => {
        renderMetrics(area, rows, background);
        renderHighlights(area, rows, background);
    });
})();
