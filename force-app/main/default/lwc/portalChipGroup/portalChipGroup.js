import { LightningElement, api } from 'lwc';

/**
 * Multi-select as pill chips (selected: filled brand, white text). Native checkboxes inside a
 * fieldset, so it works with the keyboard and screen readers.
 *
 * @example
 * <c-portal-chip-group label="Participating grades" options={grades} value={selected} required onchange={handleGrades}></c-portal-chip-group>
 *
 * @fires change - detail: { value } with the selected values, in option order
 */
export default class PortalChipGroup extends LightningElement {
    /** Question text. */
    @api label;
    /** Choices: `[{ label, value }]`. */
    @api options = [];
    /** Selected values. */
    @api value = [];
    /** At least one chip must be selected. */
    @api required = false;
    /** Error shown when required and nothing is selected. */
    @api errorMessage = 'Select at least one.';

    showError = false;

    get chips() {
        const selected = new Set(this.value || []);
        return (this.options || []).map((option) => {
            const checked = selected.has(option.value);
            return { ...option, checked, className: checked ? 'chip chip_selected' : 'chip' };
        });
    }

    get groupClass() {
        return this.showError ? 'question question_error' : 'question';
    }

    get ariaInvalid() {
        return this.showError ? 'true' : 'false';
    }

    /**
     * Shows the error when required and nothing is selected.
     * @returns {boolean} True when valid
     */
    @api
    reportValidity() {
        this.showError = this.required && !(this.value || []).length;
        return !this.showError;
    }

    handleToggle(event) {
        const selected = new Set(this.value || []);
        if (event.target.checked) {
            selected.add(event.target.value);
        } else {
            selected.delete(event.target.value);
        }
        this.value = this.options.map((option) => option.value).filter((value) => selected.has(value));
        this.showError = false;
        this.dispatchEvent(new CustomEvent('change', { detail: { value: this.value } }));
    }
}
