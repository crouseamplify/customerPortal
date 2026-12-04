import { api } from 'lwc';
import LightningModal from 'lightning/modal';

/**
 * Confirms deactivating a shipping address. Closes with true when confirmed.
 * @example
 * const confirmed = await ShippingAddressDeactivateModal.open({ size: 'small', buildingName: 'Main Office' });
 */
export default class ShippingAddressDeactivateModal extends LightningModal {
    /** Name shown in the confirmation text. */
    @api buildingName;

    get heading() {
        return `Deactivate ${this.buildingName || 'this address'}?`;
    }

    handleCancel() {
        this.close(false);
    }

    handleConfirm() {
        this.close(true);
    }
}
