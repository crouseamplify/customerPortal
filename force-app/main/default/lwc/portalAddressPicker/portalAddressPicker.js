import { LightningElement, api } from 'lwc';

/**
 * Pick one of the account's addresses from a dropdown (the street address shows under each name and
 * under the selection), or ask to add a new one. The parent shows the new-address
 * form (c-portal-address-form) on `addrequest`, adds the result to `addresses` and sets `value`.
 *
 * @example
 * <c-portal-address-picker label="Training site" addresses={addresses} value={siteId} required
 *     onchange={handleSite} onaddrequest={handleAddRequest}></c-portal-address-picker>
 *
 * @fires change - detail: { value } with the selected address id
 * @fires addrequest - "Add a new address" clicked
 */
export default class PortalAddressPicker extends LightningElement {
    /** Question text. */
    @api label;
    /** Addresses: `[{ id, name, street, city, state, postalCode, country }]`. */
    @api addresses = [];
    /** Selected address id. */
    @api value;
    /** An address must be chosen. */
    @api required = false;

    get addressOptions() {
        return (this.addresses || []).map((address) => ({
            value: address.id,
            label: address.name || address.street,
            description: formatStreetAddress(address)
        }));
    }

    /** The chosen address, shown under the dropdown since it only displays the name. */
    get selectedAddress() {
        const address = (this.addresses || []).find((item) => item.id === this.value);
        return address ? formatStreetAddress(address) : '';
    }

    /**
     * Shows the error when required and nothing is chosen.
     * @returns {boolean} True when valid
     */
    @api
    reportValidity() {
        return this.refs.list.reportValidity();
    }

    handleSelect(event) {
        // The combobox's change event leaves the component; send only ours.
        event.stopPropagation();
        this.value = event.detail.value;
        this.dispatchEvent(new CustomEvent('change', { detail: { value: this.value } }));
    }

    handleAddRequest() {
        this.dispatchEvent(new CustomEvent('addrequest'));
    }
}

/** "345 Us Route 5, Coventry, Vermont 05825" */
function formatStreetAddress(address) {
    return [address.street, [address.city, [address.state, address.postalCode].filter(Boolean).join(' ')].filter(Boolean).join(', ')]
        .filter(Boolean)
        .join(', ');
}
