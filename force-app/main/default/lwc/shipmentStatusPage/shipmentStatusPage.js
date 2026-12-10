import { LightningElement, api } from 'lwc';
import getShipmentStatus from '@salesforce/apex/ShipmentStatusController.getShipmentStatus';

const LOAD_ERROR = 'We couldn’t load this shipment status. Refresh the page or contact Customer Care.';
const PREPARING = 'Preparing';
const SHIPPED = 'Shipped';
const DELIVERED = 'Delivered';
/** Tile and chip order. */
const STATUSES = [PREPARING, SHIPPED, DELIVERED];
/** Card order at a location: shipments on the way first, delivered last. */
const CARD_ORDER = { [SHIPPED]: 0, [PREPARING]: 1, [DELIVERED]: 2 };
const STATUS_CLASS = { [PREPARING]: 'tone-prep', [SHIPPED]: 'tone-ship', [DELIVERED]: 'tone-deliv' };
const STEP_INDEX = { [PREPARING]: 1, [SHIPPED]: 2, [DELIVERED]: 3 };
const STEPS = ['Ordered', 'Preparing', 'Shipped', 'Delivered'];
const LINES_SHOWN = 4;
/** Above this many locations the list gets a "Find a location" box. */
const FIND_THRESHOLD = 8;
const ALL_LOCATIONS = -1;

const formatNumber = (value) => (Number(value) || 0).toLocaleString('en-US');
const sumUnits = (lines) => lines.reduce((total, line) => total + (Number(line.quantity) || 0), 0);
const plural = (count, word) => `${count} ${word}${count === 1 ? '' : 's'}`;

/** "2026-08-20" → "Aug 20, 2026" (dates are calendar days, so no time zone shift). */
function formatDate(value) {
    if (!value) return '';
    const [year, month, day] = value.split('-').map(Number);
    return new Date(year, month - 1, day).toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });
}

/**
 * Shipment Status Page: one quote's deliveries by location, opened from the quote token link
 * (/shipment-status?token=…) used by order emails, the order flows and the Order Allocation Manager.
 * Guests and portal users both use it. Built from the order-allocation-demo "New" design.
 * The Order Allocation Manager also shows it inside itself (Lightning Out), passing the order's token.
 */
export default class ShipmentStatusPage extends LightningElement {
    /** TESTING ONLY (remove before leaving the dev sandbox): token used when the URL has none, e.g. in Experience Builder. */
    @api testToken;

    /** Token from the parent component (e.g. the Order Allocation Manager); wins over the page URL's ?token=. */
    @api
    get token() {
        return this._token;
    }
    set token(value) {
        this._token = value;
        this.useToken();
    }

    status;
    /** The status's locations with every delivery shaped for display (before search and filters). */
    locations = [];
    isLoading = true;
    loadError = '';
    searchTerm = '';
    statusFilter = '';
    selectedLocation = ALL_LOCATIONS;
    locationFind = '';
    expanded = new Set();
    toastMessage = '';
    urlToken;
    pageToken;
    pageReferenceKnown = false;
    _token;
    toastTimer;

    connectedCallback() {
        // Read ?token= from the page URL directly: lightning/navigation isn't available in Lightning Out,
        // where this page runs inside Order Management.
        this.pageToken = new URLSearchParams(window.location.search).get('token');
        this.pageReferenceKnown = true;
        this.useToken();
    }

    /** Loads the status for the current token: the parent's, else the page URL's, else the test token. */
    useToken() {
        const token = this._token || this.pageToken || this.testToken;
        if (!token) {
            // Once the page URL is known to have no token, show "We couldn't find this order" instead of loading forever.
            if (this.pageReferenceKnown) {
                this.status = null;
                this.isLoading = false;
            }
            return;
        }
        if (token === this.urlToken) return;
        this.urlToken = token;
        this.loadStatus(token);
    }

    /** Loads the quote's shipment status for a token. */
    async loadStatus(token) {
        this.isLoading = true;
        this.loadError = '';
        try {
            this.status = await getShipmentStatus({ token });
            this.locations = (this.status?.locations || []).map((location, index) => ({
                ...location,
                index,
                cityLine: [location.city, location.state].filter(Boolean).join(', '),
                zipLine: [[location.city, location.state].filter(Boolean).join(', '), location.postalCode].filter(Boolean).join(' '),
                deliveries: location.deliveries.map((delivery) => this.toDelivery(delivery))
            }));
        } catch (error) {
            this.loadError = error?.body?.message || LOAD_ERROR;
        } finally {
            this.isLoading = false;
        }
    }

    disconnectedCallback() {
        clearTimeout(this.toastTimer);
    }

    // ============================================================
    // Page states
    // ============================================================

    get isFound() {
        return !this.isLoading && !this.loadError && this.status?.found;
    }

    get isNotFound() {
        return !this.isLoading && !this.loadError && !this.status?.found;
    }

    get hasNoDeliveries() {
        return this.isFound && this.locations.length === 0;
    }

    get hasDeliveries() {
        return this.isFound && this.locations.length > 0;
    }

    // ============================================================
    // Header
    // ============================================================

    get quoteNumber() {
        return this.status?.quoteNumber || '—';
    }

    get accountName() {
        return this.status?.accountName || '—';
    }

    get customerPo() {
        return this.status?.customerPo || '—';
    }

    get locationCount() {
        return this.locations.length;
    }

    get lastUpdated() {
        const value = this.status?.lastUpdated;
        if (!value) return '—';
        return new Date(value).toLocaleString('en-US', {
            month: 'short', day: 'numeric', year: 'numeric', hour: 'numeric', minute: '2-digit', timeZoneName: 'short'
        });
    }

    // ============================================================
    // Deliveries, filtered by search and status
    // ============================================================

    toDelivery(delivery) {
        const isShipment = delivery.status !== PREPARING;
        const hasEstimate = !isShipment && delivery.estimatedStart && delivery.estimatedEnd;
        const stepIndex = STEP_INDEX[delivery.status];
        return {
            ...delivery,
            isShipment,
            hasEstimate,
            units: sumUnits(delivery.lines),
            searchText: (delivery.trackingNumber || '').toLowerCase(),
            lines: delivery.lines.map((line, index) => ({
                ...line,
                key: `${delivery.key}|${index}`,
                quantityLabel: formatNumber(line.quantity),
                searchText: `${line.product || ''} ${line.isbn || ''}`.toLowerCase()
            })),
            kicker: isShipment ? 'Shipment' : 'In preparation',
            heading: hasEstimate ? 'Estimated delivery' : 'Delivery date pending',
            expected: hasEstimate ? `${formatDate(delivery.estimatedStart)} – ${formatDate(delivery.estimatedEnd)}` : '',
            shipDateLabel: formatDate(delivery.shipDate) || '—',
            deliveredDateLabel: formatDate(delivery.deliveredDate),
            carrierLabel: delivery.carrier || '—',
            cardClass: `card ${STATUS_CLASS[delivery.status]}`,
            badgeClass: `badge ${STATUS_CLASS[delivery.status]}`,
            copyLabel: `Copy tracking number ${delivery.trackingNumber}`,
            trackLabel: `Track shipment ${delivery.trackingNumber} (opens in a new tab)`,
            steps: STEPS.map((name, index) => ({
                name,
                stepClass: `step${index <= stepIndex ? ' step_done' : ''}${index === stepIndex ? ' step_current' : ''}`,
                current: index === stepIndex ? 'step' : null
            }))
        };
    }

    /** Search applies to product name, ISBN and tracking number; a shipment matching on tracking keeps all lines. */
    searchDeliveries(location) {
        const term = this.searchTerm.trim().toLowerCase();
        if (!term) return location.deliveries;
        return location.deliveries
            .map((delivery) => {
                if (delivery.searchText.includes(term)) return delivery;
                const lines = delivery.lines.filter((line) => line.searchText.includes(term));
                return lines.length ? { ...delivery, lines, units: sumUnits(lines) } : null;
            })
            .filter(Boolean);
    }

    /** Each location with its deliveries after search (all) and after search + status filter (shown). */
    get view() {
        return this.locations.map((location) => {
            const all = this.searchDeliveries(location);
            const shown = this.statusFilter ? all.filter((delivery) => delivery.status === this.statusFilter) : all;
            return { location, all, shown };
        });
    }

    get visibleLocations() {
        return this.view.filter((entry) => entry.shown.length);
    }

    /** Counts ignore the status filter so the tiles stay meaningful while one is selected. */
    get counts() {
        const counts = Object.fromEntries(STATUSES.map((status) => [status, { deliveries: 0, units: 0 }]));
        this.view.forEach((entry) => entry.all.forEach((delivery) => {
            counts[delivery.status].deliveries += 1;
            counts[delivery.status].units += delivery.units;
        }));
        return counts;
    }

    // ============================================================
    // Tiles, progress bar and chips
    // ============================================================

    get tiles() {
        const counts = this.counts;
        return STATUSES.map((status) => ({
            status,
            count: counts[status].deliveries,
            detail: `${plural(counts[status].deliveries, 'shipment')} · ${formatNumber(counts[status].units)} units`,
            tileClass: `tile ${STATUS_CLASS[status]}${this.statusFilter === status ? ' tile_on' : ''}`,
            pressed: String(this.statusFilter === status)
        }));
    }

    get totalUnits() {
        const counts = this.counts;
        return STATUSES.reduce((total, status) => total + counts[status].units, 0);
    }

    get barSegments() {
        const counts = this.counts;
        const total = this.totalUnits || 1;
        return [DELIVERED, SHIPPED, PREPARING].map((status) => ({
            status,
            segmentClass: `bar-segment ${STATUS_CLASS[status]}`,
            style: `width: ${(100 * counts[status].units) / total}%`
        }));
    }

    get deliveredSummary() {
        const delivered = this.counts[DELIVERED].units;
        const total = this.totalUnits;
        const percent = total ? Math.round((100 * delivered) / total) : 0;
        return `${formatNumber(delivered)} of ${formatNumber(total)} units delivered (${percent}%)`;
    }

    get legend() {
        const counts = this.counts;
        return [DELIVERED, SHIPPED, PREPARING].map((status) => ({
            status,
            dotClass: `dot ${STATUS_CLASS[status]}`,
            label: `${status} ${formatNumber(counts[status].units)}`
        }));
    }

    get chips() {
        const counts = this.counts;
        const all = STATUSES.reduce((total, status) => total + counts[status].deliveries, 0);
        return [{ value: '', label: 'All', count: all }, ...STATUSES.map((status) => ({
            value: status, label: status, count: counts[status].deliveries
        }))].map((chip) => ({
            ...chip,
            key: chip.value || 'all',
            chipClass: `chip${this.statusFilter === chip.value ? ' chip_on' : ''}`,
            pressed: String(this.statusFilter === chip.value)
        }));
    }

    get locationCountLabel() {
        return `${this.visibleLocations.length} of ${this.locations.length} locations`;
    }

    // ============================================================
    // Location list (rail) and mobile select
    // ============================================================

    get showLocationFind() {
        return this.locations.length > FIND_THRESHOLD;
    }

    get allLocationsClass() {
        return `rail-item${this.selectedLocation === ALL_LOCATIONS ? ' rail-item_on' : ''}`;
    }

    get allLocationsSummary() {
        const shipments = this.visibleLocations.reduce((total, entry) => total + entry.shown.length, 0);
        return `${plural(this.visibleLocations.length, 'location')} · ${plural(shipments, 'shipment')}`;
    }

    get railItems() {
        const find = this.locationFind.trim().toLowerCase();
        return this.visibleLocations
            .filter((entry) => !find || entry.location.name.toLowerCase().includes(find))
            .map((entry) => ({
                index: entry.location.index,
                name: entry.location.name,
                itemClass: `rail-item${this.selectedLocation === entry.location.index ? ' rail-item_on' : ''}`,
                current: this.selectedLocation === entry.location.index ? 'true' : null,
                pills: STATUSES.map((status) => ({
                    status,
                    count: entry.shown.filter((delivery) => delivery.status === status).length,
                    dotClass: `dot ${STATUS_CLASS[status]}`
                }))
                    .filter((pill) => pill.count)
                    .map((pill) => ({ ...pill, label: `${pill.count} ${pill.status.toLowerCase()}` }))
            }));
    }

    get hasNoRailMatches() {
        return this.railItems.length === 0;
    }

    get allLocationsCurrent() {
        return this.selectedLocation === ALL_LOCATIONS ? 'true' : null;
    }

    get locationOptions() {
        return [
            { label: `All locations (${this.visibleLocations.length})`, value: String(ALL_LOCATIONS) },
            ...this.visibleLocations.map((entry) => ({ label: entry.location.name, value: String(entry.location.index) }))
        ];
    }

    get selectedLocationValue() {
        return String(this.selectedLocation);
    }

    // ============================================================
    // Main area: overview table or one location's cards
    // ============================================================

    get selectedEntry() {
        return this.selectedLocation === ALL_LOCATIONS ? null : this.view[this.selectedLocation];
    }

    get showOverview() {
        return !this.selectedEntry && this.visibleLocations.length > 0;
    }

    get showNoMatches() {
        return !this.selectedEntry && this.visibleLocations.length === 0;
    }

    get showLocationEmpty() {
        return !!this.selectedEntry && this.selectedEntry.shown.length === 0;
    }

    get showLocation() {
        return !!this.selectedEntry && this.selectedEntry.shown.length > 0;
    }

    get overviewRows() {
        return this.visibleLocations.map((entry) => ({
            index: entry.location.index,
            name: entry.location.name,
            cityLine: entry.location.cityLine,
            openLabel: `Show deliveries for ${entry.location.name}`,
            units: formatNumber(sumUnits(entry.shown.flatMap((delivery) => delivery.lines))),
            cells: STATUSES.map((status) => {
                const count = entry.shown.filter((delivery) => delivery.status === status).length;
                return { status, count, hasCount: count > 0, pillClass: `pill ${STATUS_CLASS[status]}` };
            })
        }));
    }

    get selected() {
        const entry = this.selectedEntry;
        return entry ? entry.location : null;
    }

    get selectedCards() {
        const entry = this.selectedEntry;
        if (!entry) return [];
        return entry.shown
            .slice()
            .sort((a, b) => CARD_ORDER[a.status] - CARD_ORDER[b.status])
            .map((delivery) => {
                const open = this.expanded.has(delivery.key);
                const count = delivery.lines.length;
                return {
                    ...delivery,
                    shownLines: open ? delivery.lines : delivery.lines.slice(0, LINES_SHOWN),
                    itemsLabel: plural(count, 'item'),
                    unitsLabel: `${formatNumber(delivery.units)} units`,
                    hasMore: count > LINES_SHOWN,
                    moreLabel: open ? 'Show fewer items' : `Show all ${count} items`,
                    expandedState: String(open)
                };
            });
    }

    // ============================================================
    // Handlers
    // ============================================================

    handleSearch(event) {
        this.searchTerm = event.target.value || '';
    }

    handleLocationFind(event) {
        this.locationFind = event.target.value || '';
    }

    /** Tiles and chips: pick a status, or pick it again to clear. */
    handleStatusFilter(event) {
        const value = event.currentTarget.dataset.status;
        this.statusFilter = this.statusFilter === value ? '' : value;
    }

    handleSelectLocation(event) {
        this.selectedLocation = Number(event.currentTarget.dataset.index);
    }

    handleLocationSelectChange(event) {
        this.selectedLocation = Number(event.detail.value);
    }

    handleOverviewKeydown(event) {
        if (event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            this.handleSelectLocation(event);
        }
    }

    handleToggleLines(event) {
        const key = event.currentTarget.dataset.key;
        const expanded = new Set(this.expanded);
        if (expanded.has(key)) expanded.delete(key);
        else expanded.add(key);
        this.expanded = expanded;
    }

    async handleCopyTracking(event) {
        const trackingNumber = event.currentTarget.dataset.tracking;
        try {
            await navigator.clipboard.writeText(trackingNumber);
            this.showToast('Tracking number copied');
        } catch (error) {
            this.showToast('Couldn’t copy. Select the tracking number to copy it.');
        }
    }

    showToast(message) {
        this.toastMessage = message;
        clearTimeout(this.toastTimer);
        // eslint-disable-next-line @lwc/lwc/no-async-operation
        this.toastTimer = setTimeout(() => {
            this.toastMessage = '';
        }, 2000);
    }
}
