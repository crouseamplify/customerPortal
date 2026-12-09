import { LightningElement, api } from 'lwc';
import getAddress from '@salesforce/apex/ShippingAddressController.getAddress';
import saveDetails from '@salesforce/apex/ShippingAddressController.saveDetails';
import deactivateAddress from '@salesforce/apex/ShippingAddressController.deactivateAddress';
import startTracking from '@salesforce/apex/ShippingAddressController.startTracking';
import ShippingAddressDeactivateModal from 'c/shippingAddressDeactivateModal';
import { buildTrackingContext } from 'c/portalTracking';
import { errorMessage, isVerifiedStatus } from 'c/shippingAddressUtils';
import { isDetailsComplete } from 'c/shippingAddressDetailsForm';

const MODE_COMPLETE = 'complete';

/**
 * Edit the site details of one shipping address, or finish an address with missing details
 * (mode="complete", the Order Allocation case). Works on its own: give it a recordId and listen
 * for its events.
 *
 * @fires saved - detail: { addressId, buildingName, action: 'updated', wasCopied, allocationsMoved }
 * @fires deactivated - detail: { addressId, buildingName }
 * @fires cancel - user left without saving
 * @fires addnew - user chose to add a new address instead
 */
export default class ShippingAddressEdit extends LightningElement {
    /** Shipping_Address__c Id to edit. */
    @api recordId;
    /** "edit" (default) or "complete". */
    @api mode = 'edit';
    /** Show the "Shipping addresses" breadcrumb (hide when embedded elsewhere). */
    @api showBreadcrumb = false;
    /** Account (organization) the address belongs to; blank = the user's own account. */
    @api accountId;
    /** TESTING ONLY (remove before leaving the dev sandbox): see PortalTestUser. */
    @api testUserId;

    address;
    details;
    isLoading = true;
    isSaving = false;
    loadError;
    saveError;
    trackingEventId;
    savedDetailsKey;

    connectedCallback() {
        this.load();
        startTracking({ context: buildTrackingContext(), eventName: 'EDIT_STARTED', addressId: this.recordId, accountId: this.accountId, testUserId: this.testUserId })
            .then((eventId) => {
                this.trackingEventId = eventId;
            })
            .catch(() => {
                // Tracking is best-effort and never blocks editing.
            });
    }

    get isComplete() {
        return this.mode === MODE_COMPLETE;
    }

    get isReady() {
        return !this.isLoading && Boolean(this.address);
    }

    get title() {
        return this.isComplete ? 'Finish this address' : 'Edit delivery details';
    }

    get saveLabel() {
        return this.isComplete ? 'Save and continue' : 'Save changes';
    }

    get cityLine() {
        const { city, state, postalCode } = this.address;
        return [city, [state, postalCode].filter(Boolean).join(' ')].filter(Boolean).join(', ');
    }

    get isVerified() {
        return isVerifiedStatus(this.address?.verificationStatus);
    }

    get verifiedLabel() {
        return this.isVerified ? `Verified ${this.address.verifiedDate ?? ''}`.trim() : 'Not verified';
    }

    get showDeactivate() {
        return !this.isComplete;
    }

    get showOpenOrdersWarning() {
        return !this.isComplete && this.address?.openOrderCount > 0;
    }

    get openOrdersHeading() {
        const count = this.address.openOrderCount;
        return `This address is on ${count} open ${count === 1 ? 'order' : 'orders'}`;
    }

    get isBusy() {
        return this.isSaving;
    }

    /** Save stays off until something changed and every required question is answered. */
    get isSaveDisabled() {
        return this.isSaving
            || detailsKey(this.details) === this.savedDetailsKey
            || !isDetailsComplete(this.details, this.address?.requiresVat);
    }

    async load() {
        this.isLoading = true;
        this.loadError = undefined;
        try {
            this.address = await getAddress({ addressId: this.recordId, accountId: this.accountId, testUserId: this.testUserId });
            this.details = {
                buildingName: this.address.buildingName ?? '',
                locationType: this.address.locationType ?? '',
                palletsAtGround: this.address.palletsAtGround ?? '',
                loadingDock: this.address.loadingDock ?? '',
                palletJack: this.address.palletJack ?? '',
                elevator: this.address.elevator ?? '',
                flightsOfStairs: this.address.flightsOfStairs ?? '',
                deliveryDays: this.address.deliveryDays ?? [],
                hours: this.address.hours ?? '',
                vatId: this.address.vatId ?? ''
            };
            this.savedDetailsKey = detailsKey(this.details);
        } catch (error) {
            this.loadError = errorMessage(error);
        } finally {
            this.isLoading = false;
        }
    }

    handleDetailsChange(event) {
        this.details = event.detail.value;
    }

    async handleSave() {
        this.saveError = undefined;
        if (!this.refs.form.validate()) {
            this.saveError = 'Answer the highlighted questions before saving.';
            return;
        }
        this.isSaving = true;
        try {
            const result = await saveDetails({
                addressId: this.recordId,
                details: this.details,
                trackingEventId: this.trackingEventId, accountId: this.accountId, testUserId: this.testUserId
            });
            this.dispatchEvent(new CustomEvent('saved', {
                detail: {
                    addressId: result.addressId,
                    buildingName: this.details.buildingName,
                    action: 'updated',
                    wasCopied: result.wasCopied,
                    allocationsMoved: result.allocationsMoved
                }
            }));
        } catch (error) {
            this.saveError = errorMessage(error);
        } finally {
            this.isSaving = false;
        }
    }

    async handleDeactivate() {
        const confirmed = await ShippingAddressDeactivateModal.open({
            size: 'small',
            description: 'Confirm deactivating this shipping address',
            buildingName: this.address.buildingName
        });
        if (!confirmed) {
            return;
        }
        this.saveError = undefined;
        this.isSaving = true;
        try {
            await deactivateAddress({ addressId: this.recordId, trackingEventId: this.trackingEventId, accountId: this.accountId, testUserId: this.testUserId });
            this.dispatchEvent(new CustomEvent('deactivated', {
                detail: { addressId: this.recordId, buildingName: this.address.buildingName }
            }));
        } catch (error) {
            this.saveError = errorMessage(error);
        } finally {
            this.isSaving = false;
        }
    }

    handleCancel() {
        this.dispatchEvent(new CustomEvent('cancel'));
    }

    handleAddNew() {
        this.dispatchEvent(new CustomEvent('addnew'));
    }
}

/**
 * Comparable form of the answers: trimmed text and sorted days, so retyping the same value or
 * re-picking the same days doesn't count as a change.
 * @param {Object} details Form answers
 * @returns {string} Key
 */
function detailsKey(details) {
    if (!details) {
        return '';
    }
    const normalized = {};
    for (const [field, value] of Object.entries(details)) {
        normalized[field] = Array.isArray(value) ? [...value].sort() : String(value ?? '').trim();
    }
    return JSON.stringify(normalized, Object.keys(normalized).sort());
}
