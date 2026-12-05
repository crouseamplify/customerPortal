import { LightningElement, api } from 'lwc';

let instanceCount = 0;

/**
 * Single choice as a vertical list of Amplify radios (dark filled dot when selected), each with an
 * optional description line. Native radio inputs inside a fieldset.
 *
 * @example
 * <c-portal-radio-list label="Training site" options={sites} value={siteId} required onchange={handleSite}></c-portal-radio-list>
 *
 * @fires change - detail: { value }
 */
export default class PortalRadioList extends LightningElement {
    /** Question text. */
    @api label;
    /** Hide the question text visually (it stays available to screen readers). */
    @api labelHidden = false;
    /** Choices: `[{ label, value, description }]`. */
    @api options = [];
    /** Selected value. */
    @api value;
    /** A choice must be made. */
    @api required = false;
    /** Error shown when required and nothing is chosen. */
    @api errorMessage = 'Complete this field.';

    showError = false;
    groupName = `portal-radio-${++instanceCount}`;

    get items() {
        return (this.options || []).map((option) => ({ ...option, checked: option.value === this.value }));
    }

    get groupClass() {
        return this.showError ? 'question question_error' : 'question';
    }

    get legendClass() {
        return this.labelHidden ? 'visually-hidden' : 'question__label';
    }

    get ariaInvalid() {
        return this.showError ? 'true' : 'false';
    }

    /**
     * Shows the error when required and nothing is chosen.
     * @returns {boolean} True when valid
     */
    @api
    reportValidity() {
        this.showError = this.required && !this.value;
        return !this.showError;
    }

    handleChange(event) {
        this.value = event.target.value;
        this.showError = false;
        this.dispatchEvent(new CustomEvent('change', { detail: { value: this.value } }));
    }
}
