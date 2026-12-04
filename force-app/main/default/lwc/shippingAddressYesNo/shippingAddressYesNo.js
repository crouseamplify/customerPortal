import { LightningElement, api } from 'lwc';

const CHOICES = ['Yes', 'No'];
let instanceCount = 0;

/**
 * Yes/No question as a segmented toggle: gray track with a white pill that slides to the answer,
 * matching the Amplify "View by" control. Uses native radio inputs for keyboard and screen readers.
 *
 * @fires change - detail: { value } with "Yes" or "No"
 */
export default class ShippingAddressYesNo extends LightningElement {
    @api label;
    @api required = false;
    /** Current answer: "Yes", "No" or blank. */
    @api value = '';

    showError = false;
    groupName = `yes-no-${++instanceCount}`;

    get options() {
        return CHOICES.map((choice) => ({ value: choice, checked: this.value === choice }));
    }

    get trackClass() {
        return ['toggle', this.value === 'No' ? 'toggle_second' : '', this.showError ? 'toggle_error' : '']
            .filter(Boolean)
            .join(' ');
    }

    get ariaInvalid() {
        return this.showError ? 'true' : 'false';
    }

    /**
     * Shows "Complete this field." when a required question is unanswered.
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
