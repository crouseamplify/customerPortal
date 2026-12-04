import { LightningElement, api } from 'lwc';
import { LOCATION_TYPE_ICONS, LOCATION_TYPE_SHORT_LABELS, DEFAULT_LOCATION_ICON, isVerifiedStatus } from 'c/shippingAddressUtils';
import { formatRange, parseRange } from 'c/shippingAddressHoursPicker';

const PAGE_SIZE = 10;
const MAX_PAGE_BUTTONS = 5;
const ALL_TYPES = '';
const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
const SORT_FIELDS = { building: 'building', address: 'address' };

/**
 * Table of shipping addresses: search, location-type filter, sort, paging and a per-row action.
 * Presentational only; the parent supplies rows (ShippingAddressController.ShippingAddressRow).
 *
 * @fires add - user clicked "Add shipping address"
 * @fires edit - detail: { addressId, mode } where mode is "edit" or "complete"
 */
export default class ShippingAddressList extends LightningElement {
    /** Id of a row to highlight after a save. */
    @api highlightId;

    searchTerm = '';
    typeFilter = ALL_TYPES;
    sortField = SORT_FIELDS.building;
    sortAscending = true;
    pageNumber = 1;
    _addresses = [];

    /**
     * Rows from ShippingAddressController.getAddresses.
     * @type {Array<Object>}
     */
    @api
    get addresses() {
        return this._addresses;
    }
    set addresses(value) {
        this._addresses = Array.isArray(value) ? value : [];
        // Open on the page that holds the just-saved row, so the highlight is visible.
        const index = this.highlightId ? this.filteredRows.findIndex((row) => row.id === this.highlightId) : -1;
        this.pageNumber = index >= 0 ? Math.floor(index / PAGE_SIZE) + 1 : 1;
    }

    get hasAddresses() {
        return this._addresses.length > 0;
    }

    get typeOptions() {
        const types = [...new Set(this._addresses.map((row) => row.locationType).filter(Boolean))].sort();
        return [{ label: 'All location types', value: ALL_TYPES }, ...types.map((type) => ({ label: type, value: type }))];
    }

    get filteredRows() {
        const term = this.searchTerm.trim().toLowerCase();
        const rows = this._addresses.filter((row) => {
            if (this.typeFilter && row.locationType !== this.typeFilter) {
                return false;
            }
            if (!term) {
                return true;
            }
            return [row.buildingName, row.street1, row.street2, row.city, row.state, row.postalCode]
                .some((value) => value && value.toLowerCase().includes(term));
        });
        const direction = this.sortAscending ? 1 : -1;
        return rows.sort((first, second) => direction * this.sortKey(first).localeCompare(this.sortKey(second)));
    }

    get hasMatches() {
        return this.filteredRows.length > 0;
    }

    get countLabel() {
        const total = this._addresses.length;
        const shown = this.filteredRows.length;
        const noun = total === 1 ? 'address' : 'addresses';
        return shown === total ? `${total} ${noun}` : `${shown} of ${total} ${noun}`;
    }

    get pageCount() {
        return Math.max(1, Math.ceil(this.filteredRows.length / PAGE_SIZE));
    }

    get visibleRows() {
        const page = Math.min(this.pageNumber, this.pageCount);
        const start = (page - 1) * PAGE_SIZE;
        return this.filteredRows.slice(start, start + PAGE_SIZE).map((row) => this.decorate(row));
    }

    get rangeLabel() {
        const total = this.filteredRows.length;
        const start = (Math.min(this.pageNumber, this.pageCount) - 1) * PAGE_SIZE;
        return `${start + 1}–${Math.min(start + PAGE_SIZE, total)} of ${total}`;
    }

    get showPager() {
        return this.pageCount > 1;
    }

    get pageButtons() {
        const half = Math.floor(MAX_PAGE_BUTTONS / 2);
        const first = Math.max(1, Math.min(this.pageNumber - half, this.pageCount - MAX_PAGE_BUTTONS + 1));
        const last = Math.min(this.pageCount, first + MAX_PAGE_BUTTONS - 1);
        const buttons = [];
        for (let page = first; page <= last; page++) {
            const isCurrent = page === this.pageNumber;
            buttons.push({
                page,
                className: isCurrent ? 'pager__page pager__page_current' : 'pager__page',
                ariaCurrent: isCurrent ? 'page' : null,
                ariaLabel: `Page ${page}`
            });
        }
        return buttons;
    }

    get isFirstPage() {
        return this.pageNumber <= 1;
    }

    get isLastPage() {
        return this.pageNumber >= this.pageCount;
    }

    get buildingAriaSort() {
        return this.ariaSortFor(SORT_FIELDS.building);
    }

    get addressAriaSort() {
        return this.ariaSortFor(SORT_FIELDS.address);
    }

    get buildingSortIcon() {
        return this.sortIconFor(SORT_FIELDS.building);
    }

    get addressSortIcon() {
        return this.sortIconFor(SORT_FIELDS.address);
    }

    handleSearch(event) {
        this.searchTerm = event.target.value ?? '';
        this.pageNumber = 1;
    }

    handleTypeFilter(event) {
        this.typeFilter = event.detail.value;
        this.pageNumber = 1;
    }

    handleSort(event) {
        const field = event.currentTarget.dataset.field;
        this.sortAscending = this.sortField === field ? !this.sortAscending : true;
        this.sortField = field;
        this.pageNumber = 1;
    }

    handlePage(event) {
        this.pageNumber = Number(event.currentTarget.dataset.page);
    }

    handlePreviousPage() {
        this.pageNumber = Math.max(1, this.pageNumber - 1);
    }

    handleNextPage() {
        this.pageNumber = Math.min(this.pageCount, this.pageNumber + 1);
    }

    handleAdd() {
        this.dispatchEvent(new CustomEvent('add'));
    }

    handleRowAction(event) {
        const { id, mode } = event.currentTarget.dataset;
        this.dispatchEvent(new CustomEvent('edit', { detail: { addressId: id, mode } }));
    }

    sortKey(row) {
        if (this.sortField === SORT_FIELDS.address) {
            return `${row.city ?? ''} ${row.street1 ?? ''}`.toLowerCase();
        }
        return (row.buildingName ?? '').toLowerCase();
    }

    ariaSortFor(field) {
        if (this.sortField !== field) {
            return 'none';
        }
        return this.sortAscending ? 'ascending' : 'descending';
    }

    sortIconFor(field) {
        if (this.sortField !== field) {
            return null;
        }
        return this.sortAscending ? 'utility:arrowup' : 'utility:arrowdown';
    }

    /**
     * Adds the display values the template needs to one row.
     * @param {Object} row ShippingAddressRow
     * @returns {Object} Row plus display fields
     */
    decorate(row) {
        const isMissing = row.isMissingDetails === true;
        const isVerified = isVerifiedStatus(row.verificationStatus);
        const days = new Set(row.deliveryDays ?? []);
        const name = row.buildingName || 'Unnamed address';
        // Older records hold hand-typed hours ("7am - 2pm"); show them in the picker's format when readable.
        const hoursRange = parseRange(row.hours);
        return {
            ...row,
            displayName: name,
            hours: hoursRange ? formatRange(hoursRange.from, hoursRange.to) : row.hours,
            rowClass: row.id === this.highlightId ? 'row row_highlight' : 'row',
            typeIcon: LOCATION_TYPE_ICONS[row.locationType] ?? DEFAULT_LOCATION_ICON,
            typeLabel: LOCATION_TYPE_SHORT_LABELS[row.locationType] ?? row.locationType,
            hasType: Boolean(row.locationType),
            cityLine: [row.city, [row.state, row.postalCode].filter(Boolean).join(' ')].filter(Boolean).join(', '),
            isVerified,
            verifiedLabel: isVerified ? `Verified ${row.verifiedDate ?? ''}`.trim() : 'Not verified',
            isMissing,
            dockText: row.loadingDock === 'Yes' ? `Yes · forklift ${(row.palletJack ?? '—').toLowerCase()}` : 'No · lift gate',
            palletText: `${row.palletsAtGround} at ground`,
            elevatorText: `${row.elevator} · ${row.flightsOfStairs} ${row.flightsOfStairs === '1' ? 'flight' : 'flights'}`,
            dayPills: WEEKDAYS.map((day) => ({
                key: day,
                label: day.slice(0, 2),
                className: days.has(day) ? 'day day_on' : 'day'
            })),
            daysAssistiveText: days.size ? `Delivery days: ${WEEKDAYS.filter((day) => days.has(day)).join(', ')}` : 'No delivery days',
            hasOpenOrders: row.openOrderCount > 0,
            openOrdersLabel: `${row.openOrderCount} open`,
            actionLabel: isMissing ? 'Finish details' : 'Edit',
            actionMode: isMissing ? 'complete' : 'edit',
            actionAssistiveLabel: `${isMissing ? 'Finish details for' : 'Edit'} ${name}`
        };
    }
}
