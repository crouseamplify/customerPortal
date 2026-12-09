import { LightningElement, api } from 'lwc';

const DEFAULT_PAGE_SIZE_OPTIONS = [10, 25, 50, 100];
// Up to this many pages, show every page number; above it, show 1 … around-current … last.
const MAX_PLAIN_PAGES = 7;

/**
 * Standard pager for every portal data table (style C in mockups/pagination-styles.html): range text,
 * Per page picker, numbered pages with ellipses and ‹ ›. Always shown, even when everything fits on one page.
 * Presentational only: the parent keeps the rows, slices the current page and listens for pagechange.
 *
 * @example
 * <c-portal-pager total-items={rows.length} page-number={pageNumber} page-size={pageSize} onpagechange={handlePageChange}></c-portal-pager>
 * @fires pagechange - detail: { pageNumber, pageSize }
 */
export default class PortalPager extends LightningElement {
    /** Number of rows in the table (after filtering). */
    @api totalItems = 0;
    /** Current page, starting at 1. */
    @api pageNumber = 1;
    /** Rows per page. */
    @api pageSize = 10;
    /** Choices for the Per page picker. */
    @api pageSizeOptions = DEFAULT_PAGE_SIZE_OPTIONS;

    get pageCount() {
        return Math.max(1, Math.ceil((this.totalItems || 0) / this.pageSize));
    }

    get currentPage() {
        return Math.min(Math.max(1, this.pageNumber || 1), this.pageCount);
    }

    get rangeLabel() {
        const total = this.totalItems || 0;
        if (total === 0) {
            return '0 of 0';
        }
        const start = (this.currentPage - 1) * this.pageSize;
        return `${start + 1}–${Math.min(start + this.pageSize, total)} of ${total}`;
    }

    get sizeChoices() {
        return this.pageSizeOptions.map((size) => ({ value: String(size), label: String(size), selected: size === this.pageSize }));
    }

    get isFirstPage() {
        return this.currentPage === 1;
    }

    get isLastPage() {
        return this.currentPage === this.pageCount;
    }

    /** Page buttons and gaps: every page when few, otherwise first, last and the pages next to the current one. */
    get pageItems() {
        const count = this.pageCount;
        const current = this.currentPage;
        let pages;
        if (count <= MAX_PLAIN_PAGES) {
            pages = Array.from({ length: count }, (_, index) => index + 1);
        } else {
            const from = Math.max(2, current - 1);
            const to = Math.min(count - 1, current + 1);
            pages = [1];
            if (from > 2) pages.push('gap-start');
            for (let page = from; page <= to; page++) pages.push(page);
            if (to < count - 1) pages.push('gap-end');
            pages.push(count);
        }
        return pages.map((page) => {
            if (typeof page === 'string') {
                return { key: page, isGap: true };
            }
            const isCurrent = page === current;
            return {
                key: `page-${page}`,
                page,
                className: isCurrent ? 'pager__page pager__page_current' : 'pager__page',
                ariaCurrent: isCurrent ? 'page' : null,
                ariaLabel: `Page ${page}`
            };
        });
    }

    handlePage(event) {
        this.changePage(Number(event.currentTarget.dataset.page), this.pageSize);
    }

    handlePrevious() {
        this.changePage(this.currentPage - 1, this.pageSize);
    }

    handleNext() {
        this.changePage(this.currentPage + 1, this.pageSize);
    }

    handleSizeChange(event) {
        // A new page size goes back to page 1, so the user doesn't land on an empty or unexpected page.
        this.changePage(1, Number(event.target.value));
    }

    changePage(pageNumber, pageSize) {
        this.dispatchEvent(new CustomEvent('pagechange', { detail: { pageNumber, pageSize } }));
    }
}
