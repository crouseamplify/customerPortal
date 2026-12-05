import { LightningElement, api } from 'lwc';
import { isTrustedAddressMessage, isVerifiedStatus } from 'c/shippingAddressUtils';

const ADDRESS_MESSAGE = 'addressValidated';
const CAPTURE_TIMEOUT_MS = 3000;

/**
 * Address entry with Addrexx verification: the Visualforce Addrexx page (c-generic-addrexx) beside a
 * Verification panel that shows what was verified. Same layout and behavior as the shipping Add page.
 *
 * The verified address comes from the Visualforce page's "addressValidated" postMessage, because
 * c-generic-addrexx reports values through Flow-only events.
 *
 * @example
 * <c-portal-address-verify lwc:ref="verify" notice="We can't ship to P.O. boxes."></c-portal-address-verify>
 * const address = await this.refs.verify.getAddress();
 *
 * @fires addresschange - detail: { address } whenever the page reports an address
 */
export default class PortalAddressVerify extends LightningElement {
    /** Visualforce Addrexx page to load. */
    @api pageName = 'ShippingAddressValidation';
    /** Optional notice shown under the Verification panel. */
    @api notice;

    verifiedAddress;
    pendingCapture;
    _boundMessageHandler = this.handleAddressMessage.bind(this);

    connectedCallback() {
        window.addEventListener('message', this._boundMessageHandler);
    }

    disconnectedCallback() {
        window.removeEventListener('message', this._boundMessageHandler);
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

    /**
     * The entered address. If the user typed without picking a suggestion, asks the page for what
     * was typed first.
     * @returns {Promise<object|null>} { streetLine1, streetLine2, city, state, postalCode, country, addressStatus, lastVerified, verified } or null
     */
    @api
    async getAddress() {
        if (!this.hasAddress) {
            await this.captureTypedAddress();
        }
        return this.hasAddress ? { ...this.verifiedAddress, verified: this.isVerified } : null;
    }

    handleAddressMessage(event) {
        if (!isTrustedAddressMessage(event) || event.data?.action !== ADDRESS_MESSAGE) {
            return;
        }
        this.verifiedAddress = { ...event.data };
        this.dispatchEvent(new CustomEvent('addresschange', { detail: { address: this.verifiedAddress } }));
        if (this.pendingCapture) {
            this.pendingCapture();
        }
    }

    /**
     * Asks the Visualforce page for what the user typed and waits briefly for its reply.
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
}
