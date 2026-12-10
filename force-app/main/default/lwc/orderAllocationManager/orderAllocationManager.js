import { LightningElement, api, track, wire } from 'lwc';
import { loadStyle } from 'lightning/platformResourceLoader';
import PORTAL_FONTS from '@salesforce/resourceUrl/PortalLightningOutFonts';
// Same US phone check as the PD Scheduling contact fields: strips letters while typing, then checks the format.
import { PHONE_PATTERN, PHONE_PATTERN_MESSAGE, cleanPhoneInput } from 'c/pdSchedulingUtils';
import getAccountOptions from '@salesforce/apex/OrderAllocationController.getAccountOptions';
import getOrders from '@salesforce/apex/OrderAllocationController.getOrders';
import getShippingAddressesUrl from '@salesforce/apex/OrderAllocationController.getShippingAddressesUrl';
import getOrderDetail from '@salesforce/apex/OrderAllocationController.getOrderDetail';
import saveSite from '@salesforce/apex/OrderAllocationController.saveSite';
import saveDraft from '@salesforce/apex/OrderAllocationController.saveDraft';
import submitOrder from '@salesforce/apex/OrderAllocationController.submitOrder';

// Lightning Out 2.0 runs the component in a frame whose URL is .../lightningout/container?componentName=...
const IS_LIGHTNING_OUT = /lightningout/i.test(window.location.href);

const LOAD_ERROR = 'We couldn’t load your orders. Refresh the page or contact Support.';
const DETAIL_ERROR = 'We couldn’t load this order. Go back to your orders and try again.';
const NOT_SET = '—';

// Status filter order (any other status shows after these, A–Z)
const ORDER_STATUS_ORDER = ['Open', 'Not started', 'Submitted', 'Processing', 'Shipped'];

/** Options for a native select, flagged with the one currently chosen. */
function markSelected(options, value) {
    return options.map((option) => ({ ...option, selected: option.value === value }));
}

/** An order's programs (Program__c is a comma-separated list). */
function programsOf(order) {
    return order.program.split(',').map((program) => program.trim()).filter(Boolean);
}

// Manage Orders columns. Each one sorts the orders within their program group; sortValue reads the raw value.
const ORDER_COLUMNS = [
    { field: 'pqNumber', label: 'Order', thClass: 'col-order' },
    { field: 'accountName', label: 'Account', thClass: 'col-account' },
    { field: 'poNumber', label: 'PO', thClass: 'col-po' },
    { field: 'siteCount', label: 'Sites', thClass: 'col-sites' },
    { field: 'orderEndDate', label: 'End date', thClass: 'col-end' },
    { field: 'lastUpdated', label: 'Last updated', thClass: 'col-updated' },
    { field: 'allocationStatus', label: 'Allocation status', thClass: 'col-status' },
];

function isBlankValue(value) {
    return value === null || value === undefined || value === '' || value === NOT_SET;
}

/** Numbers by value; text, ISO dates and date-times by natural text order (case-insensitive). */
function compareOrderValues(a, b) {
    return typeof a === 'number' && typeof b === 'number'
        ? a - b
        : String(a).localeCompare(String(b), undefined, { numeric: true, sensitivity: 'base' });
}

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

// Last updated is a date-time, so it shows as the date in the user's own time zone.
const US_LOCAL_DATE = new Intl.DateTimeFormat('en-US', { month: '2-digit', day: '2-digit', year: 'numeric' });

function formatUsLocalDate(isoDateTime) {
    return isoDateTime ? US_LOCAL_DATE.format(new Date(isoDateTime)) : '';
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
     */
    @api testUserId;

    currentView = 'list';
    /** Organizations the user can pick (contact account first, then affiliations), as on Shipping Addresses. */
    accountOptions = [];
    accountId;
    /** Token of the order whose shipment status is open (Track Shipment shows it inside this component). */
    shipmentToken;
    shipmentOrderLabel;
    configuredShippingAddressesUrl;
    pageResizeObserver;
    lastReportedHeight = 0;
    @track selectedBso = null;

    // --- BSO List ---
    // Manage Orders grouping: 'program' or 'account'; collapsed groups are kept as "groupBy:key"
    orderGroupBy = 'program';
    productSortBy = 'product';
    collapsedGroupKeys = [];

    // --- Table ---
    @track sites = [];
    @track quantities = {};
    products = [];
    @track filteredProducts = [];
    searchTerm = '';
    programFilter = '';
    // Manage Orders account filter ('' = all accounts)
    accountFilter = '';
    orderSearchTerm = '';
    orderProgramFilter = '';
    orderStatusFilter = '';
    // Manage Orders sort ('' = the server order: latest end date first)
    orderSortField = '';
    orderSortDirection = 'asc';
    siteCounter = 4;
    // Product table paging (c-portal-pager)
    currentPage = 1;
    pageSize = 10;
    // Manage Orders paging (c-portal-pager)
    orderPageNumber = 1;
    orderPageSize = 10;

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
    /** When the order was loaded; the server refuses a save if someone else saved after this. */
    loadedAt = null;
    /** Saved sites the user removed; they're cancelled on Save draft or Submit. */
    removedSiteIds = [];
    isSaving = false;
    /** Banner above the grid or list: { text, tone: 'success' | 'error' }. */
    statusMessage = null;
    /** Site Details panel: a save error, or the address details the chosen address is missing. */
    siteSaveError = '';
    missingAddressDetails = [];
    /** Reasons the server gave for not submitting (the draft is saved). */
    submitProblems = [];
    /** Set after a save so the orders list reloads on the way back. */
    ordersStale = false;


    // ============================================================
    // Lifecycle
    // ============================================================

    connectedCallback() {
        if (IS_LIGHTNING_OUT) {
            // Portal fonts and a white page; the site's theme hooks don't exist under Lightning Out.
            // Not loaded on the portal site, where this stylesheet would override the site theme.
            loadStyle(this, `${PORTAL_FONTS}/portalFonts.css`).catch(() => {});
        }
        this.loadAccounts();
    }

    renderedCallback() {
        if (this.isTableView) {
            this.syncInputsFromQuantities();
            this.revealNewSite();
        }
        this.watchVisibleTableWidth();
        this.focusOpenedSheet();
        this.watchPageHeight();
    }

    /**
     * Lightning Out 2.0 doesn't auto-size its frame, so report the content height to the host page,
     * which sets the element's height on 'contentresize'.
     */
    watchPageHeight() {
        if (!IS_LIGHTNING_OUT || this.pageResizeObserver) {
            return;
        }
        const root = this.template.querySelector('.root');
        if (!root) {
            return;
        }
        this.pageResizeObserver = new ResizeObserver(() => {
            const height = Math.ceil(root.getBoundingClientRect().height);
            if (height === this.lastReportedHeight) {
                return;
            }
            this.lastReportedHeight = height;
            this.dispatchEvent(new CustomEvent('contentresize', { detail: { height }, bubbles: true, composed: true }));
        });
        this.pageResizeObserver.observe(root);
    }

    disconnectedCallback() {
        this.pageResizeObserver?.disconnect();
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
        const productHeader = container.querySelector('.th-freeze-1');
        if (productHeader) {
            // The product column can also narrow while the table keeps its width (a site added to a table that
            // still fits), so watch the column itself or the frozen columns keep a stale offset.
            this.tableResizeObserver.observe(productHeader);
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

    /** Loads the organizations the user can work in and opens the default one (their own account). */
    async loadAccounts() {
        this.isLoading = true;
        this.loadError = '';
        try {
            this.accountOptions = await getAccountOptions({ testUserId: this.testUserId });
            this.accountId = (this.accountOptions.find((option) => option.isDefault) ?? this.accountOptions[0])?.id;
        } catch (error) {
            this.loadError = error?.body?.message || LOAD_ERROR;
        }
        if (this.accountId) {
            this.loadOrders();
        } else {
            this.isLoading = false;
        }
    }

    @wire(getShippingAddressesUrl)
    wiredShippingAddressesUrl({ data }) {
        this.configuredShippingAddressesUrl = data;
    }

    /** Organization choices for the combobox (more than one account). */
    get accountChoices() {
        return this.accountOptions.map((option) => ({ label: option.name, value: option.id }));
    }

    get hasAccountChoice() {
        return this.accountOptions.length > 1;
    }

    get singleAccountName() {
        return this.accountOptions.length === 1 ? this.accountOptions[0].name : undefined;
    }

    get hasNoAccounts() {
        return !this.isLoading && !this.loadError && this.accountOptions.length === 0;
    }

    handleAccountChange(event) {
        this.accountId = event.detail.value;
        this.accountFilter = '';
        this.orderPageNumber = 1;
        this.statusMessage = null;
        this.loadOrders();
    }

    /** Loads the selected organization's orders for the list. */
    async loadOrders() {
        this.isLoading = true;
        this.loadError = '';
        try {
            this.orders = (await getOrders({ accountId: this.accountId, testUserId: this.testUserId })).map((order) => ({
                ...order,
                customerQuote: order.customerQuote || '',
                poNumber: order.poNumber || NOT_SET,
                program: order.program || 'Other',
                programChips: programsOf({ program: order.program || 'Other' })
                    .map((name) => ({ name, chipClass: `program-chip ${getSubjectChipClass(name)}` })),
                statusBadgeClass: this.getStatusBadgeClass(order.allocationStatus),
                orderEndDateLabel: formatUsDate(order.orderEndDate) || NOT_SET,
                accountName: order.accountName || NOT_SET,
                lastUpdatedLabel: formatUsLocalDate(order.lastUpdated) || NOT_SET,
                // Locked orders (Amplify is updating them) open read-only
                actionLabel: order.lockReason ? 'View order' : 'Manage order',
                manageLabel: `${order.lockReason ? 'View' : 'Manage'} order ${order.pqNumber}`,
                rowClass: order.lockReason ? 'order-row order-row_locked' : 'order-row',
                lockKey: `${order.id}-lock`,
                // Shipped orders open their shipment status inside this component (Track Shipment)
                trackToken: order.shipmentToken || null,
                trackLabel: `Track shipment for order ${order.pqNumber}`,
            }));
        } catch (error) {
            this.loadError = error?.body?.message || LOAD_ERROR;
        } finally {
            this.isLoading = false;
        }
    }


    /**
     * Fills the grid from OrderAllocationController.getOrderDetail. Dates arrive as yyyy-mm-dd (or
     * nothing); the inputs expect '' for empty.
     */
    initializeTableData(detail) {
        this.canEdit = detail.canEdit;
        this.loadedAt = detail.loadedAt;
        this.removedSiteIds = [];
        this.newSiteServiceLevel = detail.deliveryServiceLevel;
        this.shippingAddressOptions = detail.shippingAddresses.map(({ value, label }) => ({ value, label }));
        this.shippingContactOptions = detail.contacts.map(({ value, label, phone }) => ({ value, label, phone }));
        this.products = detail.products.map((product) => ({ ...product, isbn: product.isbn || null, program: product.program || 'Other' }));
        this.sites = detail.sites.map((site) => ({
            ...site,
            // A read-only order (submitted, or locked by Amplify) makes every site read-only
            editable: site.editable && detail.canEdit,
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
        this.searchTerm = '';
        this.programFilter = '';
        this.applyFilters();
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
        if (!detail.canEdit || detail.draftSaved || this.sites.length > 1 || detail.quantities.length > 0) {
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
            confirmed:    false,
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
    get isShipmentView() { return this.currentView === 'shipment'; }

    /** Track Shipment: shows the order's shipment status in place of the list (no new tab or page). */
    handleTrackShipment(event) {
        const { token, pq } = event.currentTarget.dataset;
        this.shipmentToken = token;
        this.shipmentOrderLabel = pq;
        this.currentView = 'shipment';
        this.scrollToTop();
    }

    handleBackToOrders() {
        this.shipmentToken = null;
        this.currentView = 'list';
        this.scrollToTop();
    }


    // ============================================================
    // Getters — BSO List
    // ============================================================

    get hasOrders()   { return !this.isLoading && this.orders.length > 0; }
    get hasNoOrders() { return !this.loadError && Boolean(this.accountId) && this.orders.length === 0; }

    /** Account picklist: "All accounts" plus each account that has orders, by name. */
    get accountFilterOptions() {
        const names = new Map();
        this.orders.forEach((order) => names.set(order.accountId, order.accountName));
        const accounts = [...names.entries()]
            .map(([value, label]) => ({ value, label }))
            .sort((a, b) => a.label.localeCompare(b.label));
        return [{ value: '', label: 'All accounts' }, ...accounts];
    }

    // Filter dropdowns (native selects): each option knows whether it's the current choice
    get programSelectOptions() { return markSelected(this.orderProgramOptions, this.orderProgramFilter); }
    get accountSelectOptions() { return markSelected(this.accountFilterOptions, this.accountFilter); }
    get statusSelectOptions()  { return markSelected(this.orderStatusOptions, this.orderStatusFilter); }

    /** Program picklist: "All programs" plus each program on the orders, A–Z. */
    get orderProgramOptions() {
        const programs = [...new Set(this.orders.flatMap(programsOf))].sort((a, b) => a.localeCompare(b));
        return [{ value: '', label: 'All programs' }, ...programs.map((program) => ({ value: program, label: program }))];
    }

    /** Status picklist: "All statuses" plus each status the orders have, in workflow order. */
    get orderStatusOptions() {
        const rank = (status) => {
            const index = ORDER_STATUS_ORDER.indexOf(status);
            return index === -1 ? ORDER_STATUS_ORDER.length : index;
        };
        const statuses = [...new Set(this.orders.map((order) => order.allocationStatus))]
            .sort((a, b) => rank(a) - rank(b) || a.localeCompare(b));
        return [{ value: '', label: 'All statuses' }, ...statuses.map((status) => ({ value: status, label: status }))];
    }

    /** The Account filter and Group by Account show only when orders span more than one account (district users and affiliations). */
    get showAccountFilter() {
        return this.accountFilterOptions.length > 2;
    }

    /** Orders matching the filters and the search (PQ, customer quote, PO or account name). */
    matchesListFilters(order) {
        const term = this.orderSearchTerm.trim().toLowerCase();
        const matchesTerm = !term || [order.pqNumber, order.customerQuote, order.poNumber, order.accountName]
            .some((value) => (value || '').toLowerCase().includes(term));
        return matchesTerm
            && (!this.accountFilter || order.accountId === this.accountFilter)
            && (!this.orderProgramFilter || programsOf(order).includes(this.orderProgramFilter))
            && (!this.orderStatusFilter || order.allocationStatus === this.orderStatusFilter);
    }

    get hasMatchingOrders() {
        return this.matchingOrders.length > 0;
    }

    get hasNoMatchingOrders() {
        return this.bsoGroupsView.length === 0;
    }

    /** Column headers with their sort state. */
    get orderColumns() {
        return ORDER_COLUMNS.map((column) => {
            const sorted = column.field === this.orderSortField;
            const ascending = this.orderSortDirection === 'asc';
            return {
                ...column,
                ariaSort: sorted ? (ascending ? 'ascending' : 'descending') : 'none',
                icon: sorted && !ascending ? 'utility:arrowdown' : 'utility:arrowup',
                iconClass: sorted ? 'sort-icon sort-icon_active' : 'sort-icon',
            };
        });
    }

    /** Compares two orders by the chosen sort column and direction; blanks go last either way. */
    compareOrders(orderA, orderB) {
        const valueA = orderA[this.orderSortField];
        const valueB = orderB[this.orderSortField];
        if (isBlankValue(valueA) || isBlankValue(valueB)) {
            return isBlankValue(valueA) - isBlankValue(valueB);
        }
        return compareOrderValues(valueA, valueB) * (this.orderSortDirection === 'asc' ? 1 : -1);
    }

    /** Items in the chosen sort (by the order each one leads with); ties keep the server order. */
    sortBy(items, orderOf) {
        if (!this.orderSortField) {
            return items;
        }
        return items
            .map((item, index) => ({ item, index }))
            .sort((a, b) => this.compareOrders(orderOf(a.item), orderOf(b.item)) || a.index - b.index)
            .map(({ item }) => item);
    }

    get matchingOrders() {
        return this.orders.filter((order) => this.matchesListFilters(order));
    }

    /**
     * Matching orders grouped by program (or by account). Orders sort within each group, and groups
     * follow their top order; with no sort chosen, groups appear in the server's order.
     */
    get bsoGroupsView() {
        const byAccount = this.orderGroupBy === 'account';
        const ordersByGroup = new Map();
        this.matchingOrders.forEach((order) => {
            const name = byAccount ? order.accountName : order.program;
            if (!ordersByGroup.has(name)) ordersByGroup.set(name, []);
            ordersByGroup.get(name).push(order);
        });
        const groups = [...ordersByGroup.entries()].map(([name, orders]) => ({ name, orders: this.sortBy(orders, (o) => o) }));
        return this.sortBy(groups, (g) => g.orders[0]).map((g) => {
            const key = `${this.orderGroupBy}:${g.name}`;
            const expanded = !this.collapsedGroupKeys.includes(key);
            return {
                ...g,
                key,
                expanded,
                chevronIcon: expanded ? 'utility:chevronup' : 'utility:chevrondown',
                ariaExpanded: String(expanded),
                chipClass: `program-chip ${byAccount ? 'chip-neutral' : getSubjectChipClass(g.name)}`,
                countLabel: `${g.orders.length} ${g.orders.length === 1 ? 'order' : 'orders'}`,
            };
        });
    }

    /**
     * Rows of the Manage Orders list as the pager counts them: each order of an expanded group, or the
     * header alone for a collapsed group.
     */
    get orderListItems() {
        const items = [];
        this.bsoGroupsView.forEach((group) => {
            if (group.expanded && group.orders.length) {
                group.orders.forEach((order) => items.push({ group, order }));
            } else {
                items.push({ group });
            }
        });
        return items;
    }

    get orderListItemCount() {
        return this.orderListItems.length;
    }

    /**
     * The groups on the current page, holding only that page's orders. A group can split across pages;
     * its header repeats at the top of each page it continues on.
     */
    get pagedGroupsView() {
        const items = this.orderListItems;
        const pageCount = Math.max(1, Math.ceil(items.length / this.orderPageSize));
        const start = (Math.min(this.orderPageNumber, pageCount) - 1) * this.orderPageSize;
        const pageGroups = [];
        items.slice(start, start + this.orderPageSize).forEach(({ group, order }) => {
            let pageGroup = pageGroups[pageGroups.length - 1];
            if (!pageGroup || pageGroup.key !== group.key) {
                pageGroup = { ...group, orders: [] };
                pageGroups.push(pageGroup);
            }
            if (order) pageGroup.orders.push(order);
        });
        return pageGroups;
    }

    /** "7 orders", or "3 of 7 orders" while a search or filter narrows the list. */
    get orderCountLabel() {
        const total = this.orders.length;
        const shown = this.matchingOrders.length;
        const noun = total === 1 ? 'order' : 'orders';
        return shown === total ? `${total} ${noun}` : `${shown} of ${total} ${noun}`;
    }

    get allGroupsExpanded() {
        return this.bsoGroupsView.every((group) => group.expanded);
    }

    get expandAllLabel() {
        return this.allGroupsExpanded ? 'Collapse all' : 'Expand all';
    }

    get sortByProductPressed() { return String(this.productSortBy === 'product'); }
    get sortByGradePressed()   { return String(this.productSortBy === 'grade'); }
    get sortByProductClass()   { return `segment${this.productSortBy === 'product' ? ' segment_active' : ''}`; }
    get sortByGradeClass()     { return `segment${this.productSortBy === 'grade' ? ' segment_active' : ''}`; }
    get isGroupedByAccount() { return this.orderGroupBy === 'account'; }
    get groupByProgramPressed() { return String(this.orderGroupBy === 'program'); }
    get groupByAccountPressed() { return String(this.orderGroupBy === 'account'); }
    get groupByProgramClass()   { return `segment${this.orderGroupBy === 'program' ? ' segment_active' : ''}`; }
    get groupByAccountClass()   { return `segment${this.orderGroupBy === 'account' ? ' segment_active' : ''}`; }


    // ============================================================
    // Getters — Table
    // ============================================================

    get sitesForHeader() {
        return this.sites.map(site => ({
            ...site,
            notConfirmed: !site.confirmed,
            detailsTitle: site.editable ? 'Configure site details' : 'View site details',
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

    get filteredProductCount() { return this.filteredProducts.length; }

    get productProgramSelectOptions() {
        return markSelected(this.programFilterOptions, this.programFilter);
    }

    get programFilterOptions() {
        const programs = [...new Set(this.products.map(p => p.program))];
        return [
            { label: 'All programs', value: '' },
            ...programs.map(p => ({ label: p, value: p })),
        ];
    }


    // ============================================================
    // Getters — Submit Modal
    // ============================================================

    get submitChecks() {
        const checks = [];

        // 1. Every site's details must be saved (confirmed), as in the submit flow
        const unconfigured = this.sites.filter(s => s.status !== 'Cancelled' && !s.confirmed);
        checks.push({
            id: 'check-configured',
            pass: unconfigured.length === 0 && this.sites.length > 0,
            label: this.sites.length === 0
                ? 'Add at least one site'
                : unconfigured.length === 0
                    ? 'Every site’s details are saved'
                    : `Save the site details for: ${unconfigured.map(s => s.displayName).join(', ')}`,
            icon:        unconfigured.length === 0 && this.sites.length > 0 ? 'utility:success' : 'utility:error',
            itemClass:  `preflight-item ${unconfigured.length === 0 && this.sites.length > 0 ? 'check-pass' : 'check-fail'}`,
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
            const detail = await getOrderDetail({ orderId: bsoId, accountId: this.accountId, testUserId: this.testUserId });
            this.selectedBso = {
                ...this.orders.find((order) => order.id === bsoId),
                customerQuote: detail.order.customerQuote || '',
                lockReason: detail.order.lockReason,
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
        if (this.ordersStale) {
            this.ordersStale = false;
            this.loadOrders();
        }
        this.statusMessage  = null;
        this.currentView    = 'list';
        this.selectedBso    = null;
        this.drawerOpen     = false;
        this.activeSite     = null;
        this.showSubmitModal = false;
    }

    handleToggleGroup(event) {
        const key = event.currentTarget.dataset.key;
        this.collapsedGroupKeys = this.collapsedGroupKeys.includes(key)
            ? this.collapsedGroupKeys.filter((collapsed) => collapsed !== key)
            : [...this.collapsedGroupKeys, key];
    }

    /** Expand all, or Collapse all once every shown group is open. */
    handleToggleAllGroups() {
        const shownKeys = this.bsoGroupsView.map((group) => group.key);
        this.collapsedGroupKeys = this.allGroupsExpanded
            ? [...new Set([...this.collapsedGroupKeys, ...shownKeys])]
            : this.collapsedGroupKeys.filter((key) => !shownKeys.includes(key));
    }

    handleGroupBy(event) {
        this.orderGroupBy = event.currentTarget.dataset.group;
        this.orderPageNumber = 1;
    }

    handleOrderPageChange(event) {
        this.orderPageNumber = event.detail.pageNumber;
        this.orderPageSize = event.detail.pageSize;
    }


    // ============================================================
    // Handlers — Toolbar
    // ============================================================

    handleSearch(event) {
        this.searchTerm = event.target.value;
        this.applyFilters();
    }

    /** Header click: sort by that column, or flip the direction if it's already the sort. */
    handleSortOrders(event) {
        const field = event.currentTarget.dataset.field;
        if (field === this.orderSortField) {
            this.orderSortDirection = this.orderSortDirection === 'asc' ? 'desc' : 'asc';
        } else {
            this.orderSortField = field;
            this.orderSortDirection = 'asc';
        }
        this.orderPageNumber = 1;
    }

    handleOrderSearch(event) {
        this.orderSearchTerm = event.target.value;
        this.orderPageNumber = 1;
    }

    handleOrderProgramFilter(event) {
        this.orderProgramFilter = event.target.value;
        this.orderPageNumber = 1;
    }

    handleOrderStatusFilter(event) {
        this.orderStatusFilter = event.target.value;
        this.orderPageNumber = 1;
    }

    handleAccountFilter(event) {
        this.accountFilter = event.target.value;
        this.orderPageNumber = 1;
    }

    handleProgramFilter(event) {
        this.programFilter = event.target.value;
        this.applyFilters();
    }

    handleProductSort(event) {
        this.productSortBy = event.currentTarget.dataset.sort;
        this.applyFilters();
    }

    applyFilters() {
        const term    = this.searchTerm.trim().toLowerCase();
        const program = this.programFilter;
        const matching = this.products.filter(p => {
            const matchesSearch  = !term    || p.name.toLowerCase().includes(term) || (p.isbn && p.isbn.toLowerCase().includes(term));
            const matchesProgram = !program || p.program === program;
            return matchesSearch && matchesProgram;
        });
        // Products arrive sorted by name. By grade: lowest grade first, products with no grade last, name breaks ties.
        if (this.productSortBy === 'grade') {
            const rank = (p) => (p.gradeRank ?? Number.MAX_SAFE_INTEGER);
            matching.sort((a, b) => rank(a) - rank(b) || (a.name || '').localeCompare(b.name || ''));
        }
        this.filteredProducts = matching;
        this.currentPage = 1;
    }

    handleProductPageChange(event) {
        this.currentPage = event.detail.pageNumber;
        this.pageSize = event.detail.pageSize;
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
            this.siteSaveError = '';
            this.missingAddressDetails = [];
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
        if (!siteId.startsWith(NEW_SITE_PREFIX)) {
            this.removedSiteIds = [...this.removedSiteIds, siteId];
        }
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

    /** Saves the site's details and confirms it (a new site is created with its grid quantities). */
    async handleSaveDrawer() {
        const datesValid = this.validateDeliveryDates(true);
        // Required fields, phone format and the name, room and floor limits come from the inputs' own
        // attributes (required, pattern, maxlength, min, max, step).
        const otherFields = [...this.template.querySelectorAll(
            '.site-sheet lightning-input:not([data-date]), .site-sheet lightning-combobox'
        )];
        const othersValid = otherFields.map((field) => field.reportValidity()).every(Boolean);
        if (!datesValid || !othersValid || this.isSaving || this.isActiveSiteReadOnly) {
            return;
        }
        const site = this.activeSite;
        this.isSaving = true;
        this.siteSaveError = '';
        this.missingAddressDetails = [];
        try {
            const result = await saveSite({
                orderId: this.selectedBso.id,
                site: {
                    id: site.id,
                    displayName: site.displayName,
                    addressId: site.addressId,
                    contactId: site.contactId,
                    contactPhone: site.contactPhone,
                    doNotDeliverBefore: site.doNotDeliverBefore || null,
                    blackoutStart: site.blackoutStart || null,
                    blackoutEnd: site.blackoutEnd || null,
                    fiscalYearEnd: site.fiscalYearEnd || null,
                    roomOfChoice: site.roomOfChoice || null,
                    floorNumber: site.floorNumber ?? null,
                },
                quantities: this.quantityInputs(),
                accountId: this.accountId,
                testUserId: this.testUserId,
            });
            if (result.missingAddressDetails.length) {
                this.missingAddressDetails = result.missingAddressDetails;
                return;
            }
            this.replaceSite(site.id, {
                ...site, id: result.siteId, status: result.status, confirmed: true, configured: true, editable: true,
            });
            this.ordersStale = true;
            this.statusMessage = { text: `“${site.displayName}” details are saved.`, tone: 'success' };
            this.drawerOpen = false;
            this.activeSite = null;
        } catch (error) {
            this.siteSaveError = error?.body?.message || SAVE_ERROR;
        } finally {
            this.isSaving = false;
        }
    }

    /** Swaps a site in the grid, moving its quantities when a new site gets its saved Id. */
    replaceSite(oldId, site) {
        this.sites = this.sites.map((s) => (s.id === oldId ? site : s));
        if (oldId !== site.id) {
            const moved = {};
            Object.entries(this.quantities).forEach(([key, value]) => {
                moved[key.endsWith(`-${oldId}`) ? key.replace(`-${oldId}`, `-${site.id}`) : key] = value;
            });
            this.quantities = moved;
        }
    }


    // ============================================================
    // Handlers — Submit Modal
    // ============================================================

    /** Saves every quantity, new site and removal, then reloads the order. */
    async handleSaveDraft() {
        if (this.isSaving) return;
        this.isSaving = true;
        this.statusMessage = null;
        try {
            const detail = await saveDraft({ draft: this.buildDraft(), accountId: this.accountId, testUserId: this.testUserId });
            this.applySavedDetail(detail);
            this.statusMessage = { text: 'Your draft is saved.', tone: 'success' };
        } catch (error) {
            this.statusMessage = { text: error?.body?.message || SAVE_ERROR, tone: 'error' };
        } finally {
            this.isSaving = false;
        }
    }

    /** The grid as the server expects it for Save draft and Submit order. */
    buildDraft() {
        return {
            orderId: this.selectedBso.id,
            sites: this.sites.map((site) => ({ id: site.id, displayName: site.displayName })),
            quantities: this.quantityInputs(),
            removedSiteIds: this.removedSiteIds,
            loadedAt: this.loadedAt,
        };
    }

    /** Non-zero grid cells; keys are "productId-siteId" (Ids and temporary ids have no hyphens). */
    quantityInputs() {
        return Object.entries(this.quantities)
            .filter(([, quantity]) => quantity > 0)
            .map(([key, quantity]) => {
                const [productId, siteId] = key.split('-');
                return { productId, siteId, quantity };
            });
    }

    /** Reloads the grid after a save and keeps the header's status current. */
    applySavedDetail(detail) {
        this.initializeTableData(detail);
        this.selectedBso = {
            ...this.selectedBso,
            allocationStatus: detail.order.allocationStatus,
            statusBadgeClass: this.getStatusBadgeClass(detail.order.allocationStatus),
        };
        this.ordersStale = true;
    }

    handleSubmitClick() {
        this.submitProblems = [];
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

    /** Saves the grid and submits it; when something blocks the submit, the modal lists it (the draft is saved). */
    async handleConfirmSubmit() {
        if (this.isSaving) return;
        this.isSaving = true;
        this.submitProblems = [];
        try {
            const result = await submitOrder({ draft: this.buildDraft(), accountId: this.accountId, testUserId: this.testUserId });
            this.applySavedDetail(result.detail);
            if (!result.submitted) {
                this.submitProblems = result.problems;
                return;
            }
            this.showSubmitModal = false;
            this.handleBack();
            this.statusMessage = { text: `Order ${result.detail.order.pqNumber} is submitted.`, tone: 'success' };
        } catch (error) {
            this.submitProblems = [error?.body?.message || SAVE_ERROR];
        } finally {
            this.isSaving = false;
        }
    }

    // ============================================================
    // Getters — Saving
    // ============================================================

    get statusMessageClass() {
        return `alert status-banner ${this.statusMessage?.tone === 'error' ? 'alert_error' : 'alert_success'}`;
    }

    get hasMissingAddressDetails() {
        return this.missingAddressDetails.length > 0;
    }

    get missingAddressDetailsText() {
        return this.missingAddressDetails.join(', ');
    }

    /**
     * From the Automation_Default record (Portal_Shipping_Addresses_URL__c); else the Experience site's page,
     * relative to this page (@salesforce/community/basePath would stop the component loading in Lightning Out).
     */
    get shippingAddressesUrl() {
        return this.configuredShippingAddressesUrl || 'shipping-address';
    }

    get hasSubmitProblems() {
        return this.submitProblems.length > 0;
    }

    /** Site Details is view-only for sites that can't change (read-only order or a site already processed). */
    get isActiveSiteEditable() {
        return Boolean(this.activeSite?.editable);
    }

    get isActiveSiteReadOnly() {
        return !this.isActiveSiteEditable;
    }

    get closeDrawerLabel() {
        return this.isActiveSiteEditable ? 'Cancel' : 'Close';
    }

    get saveSiteLabel() {
        return this.isSaving ? 'Saving…' : 'Save';
    }

    get saveDraftLabel() {
        return this.isSaving ? 'Saving…' : 'Save draft';
    }

    get submitDisabled() {
        return this.hasSubmitErrors || this.isSaving;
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
