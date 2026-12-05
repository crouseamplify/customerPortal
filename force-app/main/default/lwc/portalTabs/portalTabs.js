import { LightningElement, api } from 'lwc';

/**
 * Tab bar with optional count badges and a brand underline on the active tab (Amplify design).
 * Controlled: the parent sets `value` and updates it on `change`. Arrow keys, Home and End move
 * between tabs and select them (automatic activation, roving tabindex).
 *
 * @example
 * <c-portal-tabs label="Session filters" tabs={tabs} value={activeTab} onchange={handleTabChange}></c-portal-tabs>
 */
export default class PortalTabs extends LightningElement {
    /** Accessible name of the tab list. */
    @api label;
    /** Tabs to show: `[{ value, label, count }]`. `count` is optional. */
    @api tabs = [];
    /** Value of the selected tab. */
    @api value;
    /** Words read after each count by screen readers, e.g. "sessions". */
    @api countAssistiveText;

    focusValue;

    get tabItems() {
        return (this.tabs || []).map((tab) => {
            const selected = tab.value === this.value;
            return {
                ...tab,
                hasCount: tab.count !== undefined && tab.count !== null,
                ariaSelected: selected ? 'true' : 'false',
                tabIndex: selected ? '0' : '-1',
                className: selected ? 'tab tab_active' : 'tab'
            };
        });
    }

    renderedCallback() {
        if (!this.focusValue) {
            return;
        }
        const button = this.template.querySelector(`button[data-value="${this.focusValue}"]`);
        this.focusValue = undefined;
        if (button) {
            button.focus();
        }
    }

    handleClick(event) {
        this.select(event.currentTarget.dataset.value);
    }

    handleKeyDown(event) {
        const values = (this.tabs || []).map((tab) => tab.value);
        const current = values.indexOf(this.value);
        let next;
        switch (event.key) {
            case 'ArrowRight':
                next = (current + 1) % values.length;
                break;
            case 'ArrowLeft':
                next = (current - 1 + values.length) % values.length;
                break;
            case 'Home':
                next = 0;
                break;
            case 'End':
                next = values.length - 1;
                break;
            default:
                return;
        }
        event.preventDefault();
        this.focusValue = values[next];
        this.select(values[next]);
    }

    select(value) {
        if (value === this.value) {
            return;
        }
        this.dispatchEvent(new CustomEvent('change', { detail: { value } }));
    }
}
