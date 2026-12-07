import { LightningElement, api, track } from 'lwc';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
// Same US phone check as the PD Scheduling contact fields: strips letters while typing, then checks the format.
import { PHONE_PATTERN, PHONE_PATTERN_MESSAGE, cleanPhoneInput } from 'c/pdSchedulingUtils';
import getOrders from '@salesforce/apex/OrderAllocationController.getOrders';
import getOrderDetail from '@salesforce/apex/OrderAllocationController.getOrderDetail';
import basePath from '@salesforce/community/basePath';

const LOAD_ERROR = 'We couldn’t load your orders. Refresh the page or contact Support.';
const DETAIL_ERROR = 'We couldn’t load this order. Go back to your orders and try again.';
const NOT_SET = '—';

const STATUS_BADGE_CLASSES = {
    'Open':        'status-badge status-open',
    'Draft':       'status-badge status-draft',
    'Submitted':   'status-badge status-submitted',
    'Confirmed':   'status-badge status-confirmed',
    'Cancelled':   'status-badge status-cancelled',
    'In Progress': 'status-badge status-in-progress',
    'New':         'status-badge status-new',
    'Processing':  'status-badge status-submitted',
    'Not started': 'status-badge status-default',
    'Shipped':     'status-badge status-confirmed',
};

// Program chips are tinted by subject, like the site's Literacy / Math / Science chips.
const SUBJECT_CHIPS = [
    { pattern: /science/i,                 chipClass: 'chip-science' },
    { pattern: /math|desmos/i,             chipClass: 'chip-math' },
    { pattern: /ela|ckla|mclass|literacy/i, chipClass: 'chip-literacy' },
];

// Dates show in US format (MM/DD/YYYY). The stored value is a plain yyyy-mm-dd date, so format it in
// UTC to keep it from shifting a day in US time zones.
const US_DATE = new Intl.DateTimeFormat('en-US', { month: '2-digit', day: '2-digit', year: 'numeric', timeZone: 'UTC' });

function formatUsDate(isoDate) {
    return isoDate ? US_DATE.format(new Date(`${isoDate}T00:00:00Z`)) : '';
}

// The blackout end date can be at most 7 days after the start date (the portal flow's rule:
// End <= Start + 7).
const MAX_BLACKOUT_DAYS_APART = 7;

// Delivery service levels (Order_Allocation__c.Delivery_Service_Level_Type__c) that include room-of-choice
// delivery, and the one that also asks for a floor, from CALM_Portal_Order_Allocation_Modal.
const ROOM_OF_CHOICE_LEVELS = ['Enhanced Plus', 'Premium'];
const DELIVERY_FLOOR_LEVEL = 'Premium';
// Mock: new sites get this level until real allocation records load.
const DAY_MS = 24 * 60 * 60 * 1000;

const FUTURE_DATE_MESSAGE = 'Choose a date after today.';

/** Today in the user's time zone as yyyy-mm-dd. */
function todayIsoDate() {
    const now = new Date();
    const pad = (value) => String(value).padStart(2, '0');
    return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

/** Days from one yyyy-mm-dd date to another (positive when `to` is later). */
function daysBetween(from, to) {
    return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / DAY_MS);
}

/** yyyy-mm-dd plus a number of days. */
function addDays(isoDate, days) {
    return new Date(Date.parse(`${isoDate}T00:00:00Z`) + days * DAY_MS).toISOString().slice(0, 10);
}

/**
 * Error message per delivery date field ('' when valid). Dates are yyyy-mm-dd strings, which compare
 * correctly as text.
 * @param {{doNotDeliverBefore: string, blackoutStart: string, blackoutEnd: string}} dates
 * @returns {{doNotDeliverBefore: string, blackoutStart: string, blackoutEnd: string}}
 */
function getDeliveryDateErrors({ doNotDeliverBefore, blackoutStart, blackoutEnd, fiscalYearEnd }) {
    const errors = { doNotDeliverBefore: '', blackoutStart: '', blackoutEnd: '', fiscalYearEnd: '' };
    if (blackoutStart && !blackoutEnd) {
        errors.blackoutEnd = 'Enter an end date for the blackout dates.';
    } else if (blackoutEnd && !blackoutStart) {
        errors.blackoutStart = 'Enter a start date for the blackout dates.';
    } else if (blackoutStart && blackoutEnd) {
        const span = daysBetween(blackoutStart, blackoutEnd);
        if (span < 0) {
            errors.blackoutEnd = 'Choose an end date on or after the start date.';
        } else if (span > MAX_BLACKOUT_DAYS_APART) {
            errors.blackoutEnd = `The end date can be up to ${MAX_BLACKOUT_DAYS_APART} days after the start date. Choose ${formatUsDate(addDays(blackoutStart, MAX_BLACKOUT_DAYS_APART))} or earlier.`;
        }
    }
    if (doNotDeliverBefore && blackoutStart && doNotDeliverBefore >= blackoutStart) {
        errors.doNotDeliverBefore = `Choose a date before the blackout dates (before ${formatUsDate(blackoutStart)}).`;
    }
    // Every date must be after today (the flow's rule). This message wins over the others.
    const today = todayIsoDate();
    const dates = { doNotDeliverBefore, blackoutStart, blackoutEnd, fiscalYearEnd };
    Object.entries(dates).forEach(([key, value]) => {
        if (value && value <= today) {
            errors[key] = FUTURE_DATE_MESSAGE;
        }
    });
    return errors;
}

function getSubjectChipClass(program) {
    return SUBJECT_CHIPS.find(({ pattern }) => pattern.test(program))?.chipClass || 'chip-neutral';
}

// ============================================================
// Component
// ============================================================

export default class OrderAllocationManager extends LightningElement {

    // --- Navigation ---
    /**
     * TESTING ONLY (remove before leaving the dev sandbox): load this user's orders instead of the signed-in
     * user's. Apex honors it only in a sandbox and only for internal users, e.g. an admin in Experience Builder.
     * Defaults to test user Courtney Ortega.
     */
    @api testUserId = '005AK000008yTAeYAM';

    currentView = 'list';
    @track selectedBso = null;

    // --- BSO List ---
    @track bsoGroups = [];

    // --- Table ---
    @track sites = [];
    @track quantities = {};
    products = [];
    @track filteredProducts = [];
    searchTerm = '';
    programFilter = '';
    siteCounter = 4;
    currentPage = 1;
    pageSize = 25;

    // --- Drawer ---
    @track drawerOpen = false;
    /** Set by "Add site" so the next render scrolls the new column into view. */
    scrollToNewSite = false;
    tableResizeObserver;
    observedTableContainer;
    phonePattern = PHONE_PATTERN;
    phonePatternMessage = PHONE_PATTERN_MESSAGE;
    /** Delivery date fields currently showing an error, so they clear once fixed. */
    shownDateErrors = new Set();
    @track activeSite = null;

    // --- Submit Modal ---
    @track showSubmitModal = false;

    shippingAddressOptions = [];
    shippingContactOptions = [];
    orders = [];
    isLoading = true;
    loadError = '';
    /** False when the request isn't Open (or there is none yet); the grid is then read-only. */
    canEdit = false;
    /** The order's delivery service level, used for sites added in the portal. */
    newSiteServiceLevel = null;


    // ============================================================
    // Lifecycle
    // ============================================================

    connectedCallback() {
        this.loadOrders();
    }

    renderedCallback() {
        if (this.isTableView) {
            this.syncInputsFromQuantities();
            this.revealNewSite();
        }
        this.watchVisibleTableWidth();
        this.focusOpenedSheet();
    }

    disconnectedCallback() {
        this.tableResizeObserver?.disconnect();
        this.tableResizeObserver = null;
        this.observedTableContainer = null;
    }

    /**
     * Keeps --oam-visible-width on the scroll area equal to its visible width (clientWidth, which leaves
     * out the scrollbar), so the over-allocation message can span exactly what's in view, and
     * --freeze-product equal to the product column's width, for the frozen columns' offsets.
     */
    watchVisibleTableWidth() {
        const container = this.template.querySelector('.table-scroll-container');
        if (container === this.observedTableContainer) {
            return;
        }
        this.tableResizeObserver?.disconnect();
        this.observedTableContainer = container;
        if (!container) {
            return;
        }
        const update = () => {
            container.style.setProperty('--oam-visible-width', `${container.clientWidth}px`);
            // The product column's width varies with the space available; the frozen number columns sit right after it.
            const table = container.querySelector('.allocation-table');
            const productHeader = container.querySelector('.th-freeze-1');
            if (table && productHeader) {
                table.style.setProperty('--freeze-product', `${productHeader.getBoundingClientRect().width}px`);
            }
        };
        update();
        this.tableResizeObserver = new ResizeObserver(update);
        this.tableResizeObserver.observe(container);
        const table = container.querySelector('.allocation-table');
        if (table) {
            // Adding or removing sites changes the table's width (and the product column) without resizing the container.
            this.tableResizeObserver.observe(table);
        }
    }

    /**
     * After "Add site", scrolls the table to its right edge so the new site column is in view.
     */
    revealNewSite() {
        if (!this.scrollToNewSite) {
            return;
        }
        this.scrollToNewSite = false;
        const container = this.template.querySelector('.table-scroll-container');
        if (!container) {
            return;
        }
        const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        container.scrollTo({ left: container.scrollWidth, behavior: reduceMotion ? 'auto' : 'smooth' });
    }


    // ============================================================
    // Initialization
    // ============================================================

    /** Loads the user's orders for the list. */
    async loadOrders() {
        this.isLoading = true;
        this.loadError = '';
        try {
            this.orders = (await getOrders({ testUserId: this.testUserId })).map((order) => ({
                ...order,
                customerQuote: order.customerQuote || '',
                poNumber: order.poNumber || NOT_SET,
                program: order.program || 'Other',
                statusBadgeClass: this.getStatusBadgeClass(order.allocationStatus),
                orderEndDateLabel: formatUsDate(order.orderEndDate) || NOT_SET,
                manageLabel: `Manage order ${order.pqNumber}`,
                // Shipped orders link to the Shipment Status Page (same link as the order emails and flows)
                trackUrl: order.shipmentToken
                    ? `${basePath || ''}/shipment-status?token=${encodeURIComponent(order.shipmentToken)}`
                    : null,
                trackLabel: `Track shipment for order ${order.pqNumber}`,
            }));
            this.initializeBsoGroups();
        } catch (error) {
            this.loadError = error?.body?.message || LOAD_ERROR;
        } finally {
            this.isLoading = false;
        }
    }

    initializeBsoGroups() {
        const grouped = this.orders.reduce((acc, order) => {
            if (!acc[order.program]) acc[order.program] = [];
            acc[order.program].push(order);
            return acc;
        }, {});

        this.bsoGroups = Object.entries(grouped).map(([program, orders]) => ({
            program,
            expanded: true,
            orderCount: orders.length,
            orders,
        }));
    }

    /**
     * Fills the grid from OrderAllocationController.getOrderDetail. Dates arrive as yyyy-mm-dd (or
     * nothing); the inputs expect '' for empty.
     */
    initializeTableData(detail) {
        this.canEdit = detail.canEdit;
        this.newSiteServiceLevel = detail.deliveryServiceLevel;
        this.shippingAddressOptions = detail.shippingAddresses.map(({ value, label }) => ({ value, label }));
        this.shippingContactOptions = detail.contacts.map(({ value, label, phone }) => ({ value, label, phone }));
        this.products = detail.products.map((product) => ({ ...product, isbn: product.isbn || null, program: product.program || 'Other' }));
        this.sites = detail.sites.map((site) => ({
            ...site,
            contactPhone: site.contactPhone || '',
            doNotDeliverBefore: site.doNotDeliverBefore || '',
            blackoutStart: site.blackoutStart || '',
            blackoutEnd: site.blackoutEnd || '',
            fiscalYearEnd: site.fiscalYearEnd || '',
            roomOfChoice: site.roomOfChoice || '',
            floorNumber: site.floorNumber ?? null,
        }));
        this.quantities = detail.quantities.reduce((acc, cell) => {
            acc[`${cell.productId}-${cell.siteId}`] = cell.quantity;
            return acc;
        }, {});
        this.filteredProducts = [...this.products];
        this.searchTerm = '';
        this.programFilter = '';
        this.currentPage = 1;
        this.siteCounter = this.sites.length + 1;
        this.setUpFirstSite(detail);
    }

    /**
     * First-time setup, so the first step is never in question: an open request always shows at least one
     * site, and when it has at most one site and no saved quantities, that site starts with this year's share
     * of every product (all of it for single-year orders; 1 / years left, rounded up, for multi-year orders).
     * Nothing is split once a second site exists or quantities have been saved.
     */
    setUpFirstSite(detail) {
        if (!detail.canEdit || this.sites.length > 1 || detail.quantities.length > 0) {
            return;
        }
        if (this.sites.length === 0) {
            this.sites = [this.buildNewSite()];
        }
        const siteId = this.sites[0].id;
        const yearsRemaining = Math.max(1, detail.yearsRemaining || 1);
        this.quantities = this.products.reduce((acc, product) => {
            if (product.available > 0) {
                acc[`${product.id}-${siteId}`] = Math.min(product.available, Math.ceil(product.available / yearsRemaining));
            }
            return acc;
        }, {});
    }

    /** A new, not yet configured site column, named "Site n". */
    buildNewSite() {
        const site = {
            id:           `oa_new_${this.siteCounter}`,
            displayName:  `Site ${this.siteCounter}`,
            status:       'New',
            editable:     true,
            configured:   false,
            addressId:    null,
            addressLabel: null,
            deliveryServiceLevel: this.newSiteServiceLevel,
        };
        this.siteCounter++;
        return site;
    }

    // Sync uncontrolled input values from the quantities map after render.
    // Only touches DOM nodes whose displayed value differs from state.
    syncInputsFromQuantities() {
        const inputs = this.template.querySelectorAll('input[data-product-id]');
        inputs.forEach(input => {
            const key = `${input.dataset.productId}-${input.dataset.siteId}`;
            const expected = this.quantities[key] || 0;
            if (parseFloat(input.value) !== expected) {
                input.value = expected;
            }
        });
    }


    // ============================================================
    // Getters — Navigation
    // ============================================================

    get isListView()  { return this.currentView === 'list'; }
    get isTableView() { return this.currentView === 'table'; }


    // ============================================================
    // Getters — BSO List
    // ============================================================

    get hasOrders()   { return !this.isLoading && this.orders.length > 0; }
    get hasNoOrders() { return !this.loadError && this.orders.length === 0; }

    get bsoGroupsView() {
        return this.bsoGroups.map(g => ({
            ...g,
            chevronIcon: g.expanded ? 'utility:chevronup' : 'utility:chevrondown',
            ariaExpanded: String(g.expanded),
            chipClass: `program-chip ${getSubjectChipClass(g.program)}`,
            countLabel: `${g.orderCount} ${g.orderCount === 1 ? 'order' : 'orders'}`,
        }));
    }


    // ============================================================
    // Getters — Table
    // ============================================================

    get sitesForHeader() {
        return this.sites.map(site => ({
            ...site,
            notConfigured: !site.configured,
            statusBadgeClass: this.getStatusBadgeClass(site.status),
            thClass: `site-th${this.activeSite && this.activeSite.id === site.id ? ' site-th-active' : ''}`,
        }));
    }

    get productsWithCalcs() {
        return this.filteredProducts.map(product => {
            const siteData = this.sites.map(site => {
                const quantity = this.quantities[`${product.id}-${site.id}`] || 0;
                return {
                    ...site,
                    quantity,
                    notEditable: !site.editable,
                    inputClass: 'qty-input', // updated below after distributed is known
                };
            });

            const distributed   = siteData.reduce((sum, s) => sum + s.quantity, 0);
            const remaining     = product.available - distributed;
            const overAllocated = remaining < 0;

            // Flag only the sites that hold some of this product; a 0 isn't part of the problem.
            const siteDataFinal = siteData.map(s => ({
                ...s,
                inputClass: `qty-input${overAllocated && s.quantity > 0 ? ' qty-error' : ''}`,
            }));
            const overBy = Math.abs(remaining);

            return {
                ...product,
                siteData: siteDataFinal,
                distributed,
                remaining,
                remainingClass: this.getRemainingClass(remaining),
                overAllocated: overAllocated,
                rowClass: overAllocated ? 'product-row product-row_over' : 'product-row',
                bannerKey: `${product.id}-over`,
                bannerColspan: 4 + this.sites.length,
                overByLabel: `Over-allocated by ${overBy} ${overBy === 1 ? 'unit' : 'units'}.`,
            };
        });
    }

    /** Earliest date the delivery date pickers allow: tomorrow. */
    get earliestDeliveryDate() {
        return addDays(todayIsoDate(), 1);
    }

    /** Room of choice shows for Enhanced Plus and Premium delivery (as in the portal flow). */
    get showRoomOfChoice() {
        return ROOM_OF_CHOICE_LEVELS.includes(this.activeSite?.deliveryServiceLevel);
    }

    /** Delivery floor shows for Premium delivery only. */
    get showDeliveryFloor() {
        return this.activeSite?.deliveryServiceLevel === DELIVERY_FLOOR_LEVEL;
    }

    get pagedProducts() {
        const start = (this.currentPage - 1) * this.pageSize;
        return this.productsWithCalcs.slice(start, start + this.pageSize);
    }

    get totalPages() {
        return Math.max(1, Math.ceil(this.filteredProducts.length / this.pageSize));
    }

    get pageStart() { return (this.currentPage - 1) * this.pageSize + 1; }
    get pageEnd()   { return Math.min(this.currentPage * this.pageSize, this.filteredProducts.length); }

    get isFirstPage()    { return this.currentPage === 1; }
    get isLastPage()     { return this.currentPage >= this.totalPages; }

    get isPageSize1()    { return this.pageSize === 1; }
    get isPageSize5()    { return this.pageSize === 5; }
    get isPageSize10()   { return this.pageSize === 10; }
    get isPageSize25()   { return this.pageSize === 25; }
    get isPageSize50()   { return this.pageSize === 50; }
    get isPageSize75()   { return this.pageSize === 75; }
    get isPageSize100()  { return this.pageSize === 100; }

    get pageLabel()   { return `Page ${this.currentPage} of ${this.totalPages}`; }

    get filteredProductCount() { return this.filteredProducts.length; }
    get totalProductCount()    { return this.products.length; }

    get programFilterOptions() {
        const programs = [...new Set(this.products.map(p => p.program))];
        return [
            { label: 'All Programs', value: '' },
            ...programs.map(p => ({ label: p, value: p })),
        ];
    }


    // ============================================================
    // Getters — Submit Modal
    // ============================================================

    get submitChecks() {
        const checks = [];

        // 1. All active sites must have a shipping address
        const unconfigured = this.sites.filter(s => s.status !== 'Cancelled' && !s.configured);
        checks.push({
            id: 'check-configured',
            pass: unconfigured.length === 0,
            label: unconfigured.length === 0
                ? 'All sites have a shipping address configured'
                : `${unconfigured.length} site(s) missing a shipping address: ${unconfigured.map(s => s.displayName).join(', ')}`,
            icon:        unconfigured.length === 0 ? 'utility:success' : 'utility:error',
            itemClass:  `preflight-item ${unconfigured.length === 0 ? 'check-pass' : 'check-fail'}`,
        });

        // 2. No product may be over-allocated
        const overAllocated = this.products.filter(p => {
            const dist = this.sites.reduce((sum, s) => sum + (this.quantities[`${p.id}-${s.id}`] || 0), 0);
            return dist > p.available;
        });
        checks.push({
            id: 'check-overallocated',
            pass: overAllocated.length === 0,
            label: overAllocated.length === 0
                ? 'No products are over-allocated'
                : `${overAllocated.length} product(s) exceed available quantity`,
            icon:       overAllocated.length === 0 ? 'utility:success' : 'utility:error',
            itemClass: `preflight-item ${overAllocated.length === 0 ? 'check-pass' : 'check-fail'}`,
        });

        // 3. At least some quantities assigned (warning, not a blocker)
        const totalQty = Object.values(this.quantities).reduce((sum, q) => sum + q, 0);
        checks.push({
            id: 'check-quantities',
            pass: true, // warning only
            label: totalQty > 0
                ? `Quantities assigned across ${this.sites.filter(s => s.status !== 'Cancelled').length} site(s)`
                : 'No quantities have been assigned yet — you may still submit',
            icon:       totalQty > 0 ? 'utility:success' : 'utility:warning',
            itemClass: `preflight-item ${totalQty > 0 ? 'check-pass' : 'check-warn'}`,
        });

        return checks;
    }

    get hasSubmitErrors() {
        return this.submitChecks.some(c => !c.pass);
    }


    // ============================================================
    // Handlers — Navigation
    // ============================================================

    async handleSelectBso(event) {
        const bsoId = event.currentTarget.dataset.id;
        this.isLoading = true;
        this.loadError = '';
        try {
            const detail = await getOrderDetail({ orderId: bsoId, testUserId: this.testUserId });
            this.selectedBso = {
                ...this.orders.find((order) => order.id === bsoId),
                customerQuote: detail.order.customerQuote || NOT_SET,
            };
            this.initializeTableData(detail);
            this.currentView = 'table';
        } catch (error) {
            this.loadError = error?.body?.message || DETAIL_ERROR;
        } finally {
            this.isLoading = false;
        }
    }

    handleBack() {
        this.currentView    = 'list';
        this.selectedBso    = null;
        this.drawerOpen     = false;
        this.activeSite     = null;
        this.showSubmitModal = false;
    }

    handleToggleGroup(event) {
        const program = event.currentTarget.dataset.program;
        this.bsoGroups = this.bsoGroups.map(g =>
            g.program === program ? { ...g, expanded: !g.expanded } : g
        );
    }


    // ============================================================
    // Handlers — Toolbar
    // ============================================================

    handleSearch(event) {
        this.searchTerm = event.target.value;
        this.applyFilters();
    }

    handleProgramFilter(event) {
        this.programFilter = event.detail.value;
        this.applyFilters();
    }

    applyFilters() {
        const term    = this.searchTerm.trim().toLowerCase();
        const program = this.programFilter;
        this.filteredProducts = this.products.filter(p => {
            const matchesSearch  = !term    || p.name.toLowerCase().includes(term) || (p.isbn && p.isbn.toLowerCase().includes(term));
            const matchesProgram = !program || p.program === program;
            return matchesSearch && matchesProgram;
        });
        this.currentPage = 1;
    }

    handlePrevPage() {
        if (!this.isFirstPage) this.currentPage -= 1;
    }

    handleNextPage() {
        if (!this.isLastPage) this.currentPage += 1;
    }

    handlePageSizeChange(event) {
        this.pageSize = parseInt(event.target.value, 10);
        this.currentPage = 1;
    }

    handleAddSite() {
        this.sites = [...this.sites, this.buildNewSite()];
        this.scrollToNewSite = true;
    }


    // ============================================================
    // Handlers — Site Column
    // ============================================================

    handleSiteClick(event) {
        event.stopPropagation();
        const siteId = event.currentTarget.dataset.id;
        const site   = this.sites.find(s => s.id === siteId);
        if (site) {
            this.activeSite = { ...site };
            this.shownDateErrors = new Set();
            this.drawerOpen = true;
        }
    }

    handleClearSite(event) {
        event.stopPropagation();
        const siteId = event.currentTarget.dataset.id;
        const updated = { ...this.quantities };
        this.products.forEach(p => delete updated[`${p.id}-${siteId}`]);
        this.quantities = updated;
    }

    handleRemoveSite(event) {
        event.stopPropagation();
        const siteId = event.currentTarget.dataset.id;
        this.sites = this.sites.filter(s => s.id !== siteId);
        if (this.activeSite && this.activeSite.id === siteId) {
            this.drawerOpen = false;
            this.activeSite = null;
        }
        const updated = { ...this.quantities };
        this.products.forEach(p => delete updated[`${p.id}-${siteId}`]);
        this.quantities = updated;
    }


    // ============================================================
    // Handlers — Cell Input
    // ============================================================

    handleInputFocus(event) {
        event.target.select();
    }

    handleInput(event) {
        const { productId, siteId } = event.target.dataset;
        const value = Math.max(0, parseFloat(event.target.value) || 0);
        this.quantities = { ...this.quantities, [`${productId}-${siteId}`]: value };
    }

    handleInputBlur(event) {
        const { productId, siteId } = event.target.dataset;
        const value      = Math.max(0, parseFloat(event.target.value) || 0);
        const maxAllowed = this.getMaxForSite(productId, siteId);

        if (value > maxAllowed) {
            const overage = value - maxAllowed;
            this.dispatchEvent(new ShowToastEvent({
                title:   'Product Over-Allocated',
                message: `This site exceeds available quantity by ${overage} unit(s). Reduce quantities on this or another site before submitting.`,
                variant: 'warning',
                mode:    'dismissable',
            }));
        }
    }

    handleIncrement(event) {
        const { productId, siteId } = event.currentTarget.dataset;
        const key        = `${productId}-${siteId}`;
        const current    = this.quantities[key] || 0;
        const maxAllowed = this.getMaxForSite(productId, siteId);

        if (current >= maxAllowed) return; // silently stop at the cap

        this.quantities = { ...this.quantities, [key]: current + 1 };
        this.setInputDomValue(productId, siteId, current + 1);
    }

    handleDecrement(event) {
        const { productId, siteId } = event.currentTarget.dataset;
        const key     = `${productId}-${siteId}`;
        const current = this.quantities[key] || 0;
        if (current > 0) {
            this.quantities = { ...this.quantities, [key]: current - 1 };
            this.setInputDomValue(productId, siteId, current - 1);
        }
    }

    // Directly set a specific input's DOM value (used by +/- buttons to avoid
    // waiting for renderedCallback to sync)
    setInputDomValue(productId, siteId, value) {
        const input = this.template.querySelector(
            `input[data-product-id="${productId}"][data-site-id="${siteId}"]`
        );
        if (input) input.value = value;
    }


    // ============================================================
    // Handlers — Drawer
    // ============================================================

    handleCloseDrawer() {
        this.drawerOpen = false;
        this.activeSite = null;
        this.sheetFocused = false;
    }

    /** Esc closes the Site Details sheet, like its X. */
    handleSheetKeydown(event) {
        if (event.key === 'Escape') {
            event.stopPropagation();
            this.handleCloseDrawer();
        }
    }

    /**
     * When the sheet opens: if the card starts lower on the screen and runs past the bottom, scrolls
     * the card up to just below the site's pinned header so the whole sheet (with Save/Cancel) fits under the site's pinned header. Then moves focus
     * into the sheet so keyboard users land in it. Runs once per opening.
     */
    focusOpenedSheet() {
        if (!this.drawerOpen) {
            this.sheetFocused = false;
            return;
        }
        if (this.sheetFocused) return;
        const sheet = this.template.querySelector('.site-sheet');
        if (sheet) {
            const headerHeight = parseFloat(getComputedStyle(sheet).getPropertyValue('--oam-sheet-top')) || 0;
            const card = sheet.closest('.manager-body').getBoundingClientRect();
            if (card.top > headerHeight && card.bottom > window.innerHeight) {
                window.scrollBy(0, card.top - headerHeight);
            }
            sheet.focus({ preventScroll: true });
            this.sheetFocused = true;
        }
    }

    handleDisplayNameChange(event) {
        this.activeSite = { ...this.activeSite, displayName: event.target.value };
    }

    handleAddressChange(event) {
        const addressId     = event.detail.value;
        const addressOption = this.shippingAddressOptions.find(a => a.value === addressId);
        this.activeSite = {
            ...this.activeSite,
            addressId,
            addressLabel: addressOption ? addressOption.label : null,
            configured:   !!(addressId && this.activeSite.contactId),
        };
    }

    handleContactChange(event) {
        const contactId = event.detail.value;
        // Like the site flow, the phone starts as the contact's phone on file.
        const contact = this.shippingContactOptions.find((option) => option.value === contactId);
        this.activeSite = {
            ...this.activeSite,
            contactId,
            contactPhone: contact?.phone || '',
            configured: !!(this.activeSite.addressId && contactId),
        };
    }

    handlePhoneChange(event) {
        this.activeSite = { ...this.activeSite, contactPhone: cleanPhoneInput(event.target) };
    }

    handleDoNotDeliverBeforeChange(event) {
        this.activeSite = { ...this.activeSite, doNotDeliverBefore: event.target.value };
        this.validateDeliveryDates(false);
    }

    handleBlackoutStartChange(event) {
        this.activeSite = { ...this.activeSite, blackoutStart: event.target.value };
        this.validateDeliveryDates(false);
    }

    handleBlackoutEndChange(event) {
        this.activeSite = { ...this.activeSite, blackoutEnd: event.target.value };
        this.validateDeliveryDates(false);
    }

    /**
     * Checks Do Not Deliver Before against the blackout dates, and the blackout range itself.
     * While editing, errors show on fields that have a date (and clear once fixed); on Save, every
     * field shows its error.
     * @param {boolean} showAll True on Save
     * @returns {boolean} True when the dates are valid
     */
    validateDeliveryDates(showAll) {
        const errors = getDeliveryDateErrors(this.activeSite);
        this.template.querySelectorAll('lightning-input[data-date]').forEach((field) => {
            const key = field.dataset.date;
            field.setCustomValidity(errors[key]);
            if (showAll || field.value || this.shownDateErrors.has(key)) {
                field.reportValidity();
                if (errors[key]) {
                    this.shownDateErrors.add(key);
                } else {
                    this.shownDateErrors.delete(key);
                }
            }
        });
        return Object.values(errors).every((message) => !message);
    }

    handleFiscalYearEndChange(event) {
        this.activeSite = { ...this.activeSite, fiscalYearEnd: event.target.value };
        this.validateDeliveryDates(false);
    }

    handleRoomOfChoiceChange(event) {
        this.activeSite = { ...this.activeSite, roomOfChoice: event.target.value };
    }

    handleFloorNumberChange(event) {
        this.activeSite = { ...this.activeSite, floorNumber: parseInt(event.target.value, 10) || null };
    }

    handleSaveDrawer() {
        const datesValid = this.validateDeliveryDates(true);
        // Required fields, phone format and the name, room and floor limits come from the inputs' own
        // attributes (required, pattern, maxlength, min, max, step).
        const otherFields = [...this.template.querySelectorAll(
            '.site-sheet lightning-input:not([data-date]), .site-sheet lightning-combobox'
        )];
        const othersValid = otherFields.map((field) => field.reportValidity()).every(Boolean);
        if (!datesValid || !othersValid) {
            return;
        }
        const siteId = this.activeSite.id;
        this.sites = this.sites.map(s => s.id === siteId ? { ...this.activeSite } : s);
        this.dispatchEvent(new ShowToastEvent({
            title:   'Site Updated',
            message: `"${this.activeSite.displayName}" details have been saved.`,
            variant: 'success',
        }));
        this.drawerOpen = false;
        this.activeSite = null;
    }


    // ============================================================
    // Handlers — Submit Modal
    // ============================================================

    handleSaveDraft() {
        this.dispatchEvent(new ShowToastEvent({
            title:   'Draft Saved',
            message: 'Your allocation quantities have been saved.',
            variant: 'success',
        }));
    }

    handleSubmitClick() {
        this.showSubmitModal = true;
    }

    handleCloseSubmitModal() {
        this.showSubmitModal = false;
    }

    // Close modal on backdrop click (but not on the modal itself)
    handleBackdropClick(event) {
        if (event.target === event.currentTarget) {
            this.showSubmitModal = false;
        }
    }

    handleConfirmSubmit() {
        this.showSubmitModal = false;
        this.dispatchEvent(new ShowToastEvent({
            title:   'Order Submitted',
            message: 'Your allocation request has been submitted successfully.',
            variant: 'success',
        }));
        this.currentView = 'list';
    }


    // ============================================================
    // Helpers
    // ============================================================

    // Returns the maximum quantity that can be assigned to a single site for a given product,
    // i.e. available minus whatever all other sites have already claimed.
    getMaxForSite(productId, siteId) {
        const product = this.products.find(p => p.id === productId);
        if (!product) return 0;
        const otherTotal = this.sites
            .filter(s => s.id !== siteId)
            .reduce((sum, s) => sum + (this.quantities[`${productId}-${s.id}`] || 0), 0);
        return Math.max(0, product.available - otherTotal);
    }

    getStatusBadgeClass(status) {
        return STATUS_BADGE_CLASSES[status] || 'status-badge status-default';
    }

    getRemainingClass(remaining) {
        const base = 'col-number td-freeze-4';
        if (remaining < 0) return `${base} remaining-error`;
        return base;
    }
}
