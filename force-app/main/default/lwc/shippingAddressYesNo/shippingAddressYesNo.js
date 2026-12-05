import { LightningElement, api } from 'lwc';

const DEFAULT_CHOICES = ['Yes', 'No'];
let instanceCount = 0;

/**
 * Two-choice question (Yes/No by default) as a segmented toggle: gray track with a white pill that slides to the answer,
 * matching the Amplify "View by" control. Uses native radio inputs for keyboard and screen readers.
 *
 * @fires change - detail: { value } with the chosen label
 */
export default class ShippingAddressYesNo extends LightningElement {
    @api label;
    @api required = false;
    /** Current answer: one of the choices, or blank. */
    @api value = '';
    /** The two choice labels, in order. Defaults to Yes / No. */
    @api choices = DEFAULT_CHOICES;

    showError = false;
    groupName = `yes-no-${++instanceCount}`;

    get options() {
        return this.choices.map((choice) => ({ value: choice, checked: this.value === choice }));
    }

    get trackClass() {
        return ['toggle', this.value === this.choices[1] ? 'toggle_second' : '', this.showError ? 'toggle_error' : '']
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
