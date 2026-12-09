import { LightningElement, api } from 'lwc';
import getAccountOptions from '@salesforce/apex/ShippingAddressController.getAccountOptions';
import getAddresses from '@salesforce/apex/ShippingAddressController.getAddresses';
import startTracking from '@salesforce/apex/ShippingAddressController.startTracking';
import { buildTrackingContext } from 'c/portalTracking';
import { errorMessage } from 'c/shippingAddressUtils';

const VIEW = { LIST: 'list', ADD: 'add', EDIT: 'edit' };

/**
 * Shipping Addresses page for the customer portal (replaces the CALM Portal View, Add New and
 * Edit Shipping Addresses flows). Opens on the list, or the empty state when the user has no
 * addresses; Add and Edit open from the list and return to it with a confirmation.
 */
export default class ShippingAddressManager extends LightningElement {
    /**
     * TESTING ONLY (remove before leaving the dev sandbox): manage this user's addresses instead of the
     * signed-in user's. Apex honors it only in a sandbox and only for internal users (see PortalTestUser).
     * Defaults to test user Courtney Ortega.
     */
    @api testUserId;

    view = VIEW.LIST;
    accountOptions = [];
    accountId;
    addresses = [];
    isLoading = true;
    loadError;
    editId;
    editMode;
    highlightId;
    banner;

    connectedCallback() {
        this.loadAccounts();
    }

    /** Organization choices for the combobox (more than one account). */
    get accountChoices() {
        return this.accountOptions.map((option) => ({ label: option.name, value: option.id }));
    }

    get hasAccountChoice() {
        return this.accountOptions.length > 1;
    }

    get singleAccountName() {
        return this.accountOptions.length === 1 ? this.accountOptions[0].name : undefined;
    }

    get hasNoAccounts() {
        return !this.isLoading && !this.loadError && this.accountOptions.length === 0;
    }

    get isList() {
        return this.view === VIEW.LIST;
    }

    get isAdd() {
        return this.view === VIEW.ADD;
    }

    get isEdit() {
        return this.view === VIEW.EDIT;
    }

    get showList() {
        return !this.isLoading && !this.loadError && Boolean(this.accountId);
    }

    get hasOpenOrderNote() {
        return Boolean(this.banner?.note);
    }

    /** Loads the organizations the user can work in and opens the default one (their own account). */
    async loadAccounts() {
        this.isLoading = true;
        this.loadError = undefined;
        try {
            this.accountOptions = await getAccountOptions({ testUserId: this.testUserId });
            this.accountId = (this.accountOptions.find((option) => option.isDefault) ?? this.accountOptions[0])?.id;
        } catch (error) {
            this.loadError = errorMessage(error);
        }
        if (this.accountId) {
            this.loadAddresses();
        } else {
            this.isLoading = false;
        }
    }

    async loadAddresses() {
        this.isLoading = true;
        this.loadError = undefined;
        try {
            this.addresses = await getAddresses({ accountId: this.accountId, testUserId: this.testUserId });
            this.trackView();
        } catch (error) {
            this.loadError = errorMessage(error);
        } finally {
            this.isLoading = false;
        }
    }

    /** Logs "Shipping Address Viewed" each time the list shows (first load and every return). */
    trackView() {
        startTracking({ context: buildTrackingContext(), eventName: 'VIEWED', addressId: null, testUserId: this.testUserId })
            .catch(() => {
                // Tracking is best-effort and never blocks the list.
            });
    }

    handleAccountChange(event) {
        this.accountId = event.detail.value;
        this.banner = undefined;
        this.highlightId = undefined;
        this.loadAddresses();
    }

    handleAdd() {
        this.banner = undefined;
        this.view = VIEW.ADD;
        this.scrollToTop();
    }

    handleEdit(event) {
        this.banner = undefined;
        this.editId = event.detail.addressId;
        this.editMode = event.detail.mode;
        this.view = VIEW.EDIT;
        this.scrollToTop();
    }

    handleCancel() {
        this.showListView();
    }

    handleSaved(event) {
        const { addressId, buildingName, action, wasCopied, allocationsMoved } = event.detail;
        const added = action === 'added';
        this.banner = {
            title: added ? 'Shipping address added' : 'Delivery details saved',
            text: added ? `"${buildingName}" is ready to use on your orders.` : `"${buildingName}" has been updated.`,
            note: wasCopied && allocationsMoved > 0
                ? `${allocationsMoved} open ${allocationsMoved === 1 ? 'order now uses' : 'orders now use'} these details. Reconfirm the delivery details for those sites before submitting.`
                : undefined
        };
        this.highlightId = addressId;
        this.showListView();
    }

    handleDeactivated(event) {
        this.banner = {
            title: 'Shipping address deactivated',
            text: `"${event.detail.buildingName}" is no longer available for new orders.`
        };
        this.highlightId = undefined;
        this.showListView();
    }

    handleDismissBanner() {
        this.banner = undefined;
        this.highlightId = undefined;
    }

    showListView() {
        this.view = VIEW.LIST;
        this.editId = undefined;
        this.editMode = undefined;
        this.loadAddresses();
        this.scrollToTop();
    }

    scrollToTop() {
        this.template.host.scrollIntoView?.({ block: 'start', behavior: 'smooth' });
    }
}
