import { LightningElement, api } from 'lwc';

let newAddressCount = 0;

/**
 * New address: a site name plus the Addrexx address fields and verification panel
 * (c-portal-address-verify). The parent supplies the buttons and calls getAddress().
 *
 * @example
 * <c-portal-address-form lwc:ref="addressForm" name-label="Site name"></c-portal-address-form>
 * const address = await this.refs.addressForm.getAddress();
 */
export default class PortalAddressForm extends LightningElement {
    /** Label for the name field. */
    @api nameLabel = 'Site name';
    /** Placeholder for the name field. */
    @api namePlaceholder = 'e.g. Lincoln Elementary School';
    /** Optional notice shown beside the address (e.g. no P.O. boxes). */
    @api notice;

    name = '';
    error;

    /**
     * Validates the form and returns the new address, or null after showing what's missing.
     * @returns {Promise<object|null>} { id, name, street, city, state, postalCode, country, verified }
     */
    @api
    async getAddress() {
        this.error = undefined;
        const nameValid = this.template.querySelector('.name').reportValidity();
        const entered = await this.refs.verify.getAddress();
        if (!entered) {
            this.error = 'Enter the address and pick it from the suggestions to verify it.';
            return null;
        }
        if (!nameValid) {
            return null;
        }
        return {
            id: `new-address-${++newAddressCount}`,
            name: this.name.trim(),
            street: [entered.streetLine1, entered.streetLine2].filter(Boolean).join(' '),
            city: entered.city,
            state: entered.state,
            postalCode: entered.postalCode,
            country: entered.country,
            verified: entered.verified
        };
    }

    /** Puts focus on the name field. */
    @api
    focus() {
        this.template.querySelector('.name')?.focus();
    }

    handleNameChange(event) {
        // lightning-input's change event bubbles out of this component; parents don't use it.
        event.stopPropagation();
        this.name = event.detail.value;
    }
}
