import { LightningElement, api } from 'lwc';
import createAddress from '@salesforce/apex/ShippingAddressController.createAddress';
import startTracking from '@salesforce/apex/ShippingAddressController.startTracking';
import { buildTrackingContext } from 'c/portalTracking';
import { errorMessage, isTrustedAddressMessage, isVerifiedStatus } from 'c/shippingAddressUtils';
import { isDetailsComplete } from 'c/shippingAddressDetailsForm';

const ADDRESS_MESSAGE = 'addressValidated';
const CAPTURE_TIMEOUT_MS = 3000;
const US_COUNTRIES = new Set(['united states', 'us', 'usa']);

/**
 * Add a shipping address: address entry and verification (c-generic-addrexx, the existing Visualforce
 * Addrexx page) plus the site-detail questions. Creates the record on the running user's account.
 *
 * The verified address is read from the Visualforce page's "addressValidated" postMessage, the same
 * message c-generic-addrexx listens for, because that component reports values through Flow-only events.
 *
 * @fires saved - detail: { addressId, buildingName, action: 'added' }
 * @fires cancel - user left without saving
 */
export default class ShippingAddressAdd extends LightningElement {
    /** Show the "Shipping addresses" breadcrumb (hide when embedded elsewhere). */
    @api showBreadcrumb = false;
    /** Account (organization) the new address is saved under; blank = the user's own account. */
    @api accountId;
    /** TESTING ONLY (remove before leaving the dev sandbox): see PortalTestUser. */
    @api testUserId;

    verifiedAddress;
    details = { deliveryDays: [] };
    isSaving = false;
    saveError;
    trackingEventId;
    pendingCapture;
    _boundMessageHandler = this.handleAddressMessage.bind(this);

    connectedCallback() {
        window.addEventListener('message', this._boundMessageHandler);
        startTracking({ context: buildTrackingContext(), eventName: 'ADD_STARTED', addressId: null, accountId: this.accountId, testUserId: this.testUserId })
            .then((eventId) => {
                this.trackingEventId = eventId;
            })
            .catch(() => {
                // Tracking is best-effort and never blocks adding an address.
            });
    }

    disconnectedCallback() {
        window.removeEventListener('message', this._boundMessageHandler);
    }

    /** Save stays off until every required question is answered (the address is checked on save). */
    get isSaveDisabled() {
        return this.isSaving || !isDetailsComplete(this.details, this.showVat);
    }

    get hasAddress() {
        return Boolean(this.verifiedAddress?.streetLine1);
    }

    get isVerified() {
        return this.hasAddress && isVerifiedStatus(this.verifiedAddress.addressStatus);
    }

    get statusClass() {
        return this.isVerified ? 'status status_ok' : 'status';
    }

    get statusText() {
        if (this.isVerified) {
            return 'Verified';
        }
        return this.hasAddress ? 'Entered, not verified' : 'Not verified yet';
    }

    get statusDetail() {
        if (!this.hasAddress) {
            return 'Pick an address from the suggestions to verify it.';
        }
        const { streetLine1, streetLine2, city, state, postalCode, country, formattedAddress } = this.verifiedAddress;
        return formattedAddress || [streetLine1, streetLine2, [city, state, postalCode].filter(Boolean).join(' '), country]
            .filter(Boolean)
            .join('\n');
    }

    get showVat() {
        const country = (this.verifiedAddress?.country ?? '').trim().toLowerCase();
        return Boolean(country) && !US_COUNTRIES.has(country);
    }

    handleAddressMessage(event) {
        if (!isTrustedAddressMessage(event) || event.data?.action !== ADDRESS_MESSAGE) {
            return;
        }
        this.verifiedAddress = { ...event.data };
        if (this.pendingCapture) {
            this.pendingCapture();
        }
    }

    handleDetailsChange(event) {
        this.details = event.detail.value;
    }

    async handleSave() {
        this.saveError = undefined;
        const formValid = this.refs.form.validate();
        if (!this.hasAddress) {
            await this.captureTypedAddress();
        }
        if (!this.hasAddress) {
            this.saveError = 'Enter the address and pick it from the suggestions to verify it.';
            return;
        }
        if (!formValid) {
            this.saveError = 'Answer the highlighted questions before saving.';
            return;
        }
        this.isSaving = true;
        try {
            const address = this.verifiedAddress;
            const addressId = await createAddress({
                input: {
                    street1: address.streetLine1,
                    street2: address.streetLine2,
                    city: address.city,
                    state: address.state,
                    postalCode: address.postalCode,
                    country: address.country,
                    verifiedDate: address.lastVerified,
                    verificationStatus: address.addressStatus,
                    details: this.details
                },
                trackingEventId: this.trackingEventId, accountId: this.accountId, testUserId: this.testUserId
            });
            this.dispatchEvent(new CustomEvent('saved', {
                detail: { addressId, buildingName: this.details.buildingName, action: 'added' }
            }));
        } catch (error) {
            this.saveError = errorMessage(error);
        } finally {
            this.isSaving = false;
        }
    }

    /**
     * Asks the Visualforce page for what the user typed (the flow does this on Next through
     * c-generic-addrexx.validate()) and waits briefly for its reply.
     * @returns {Promise<void>} Resolves on reply or timeout
     */
    captureTypedAddress() {
        const addressComponent = this.refs.address;
        if (!addressComponent) {
            return Promise.resolve();
        }
        return new Promise((resolve) => {
            // Timer only bounds the wait for the iframe's reply; it is not used for UI timing.
            const timer = setTimeout(() => {
                this.pendingCapture = undefined;
                resolve();
            }, CAPTURE_TIMEOUT_MS);
            this.pendingCapture = () => {
                clearTimeout(timer);
                this.pendingCapture = undefined;
                resolve();
            };
            addressComponent.validate();
        });
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel'));
    }
}
