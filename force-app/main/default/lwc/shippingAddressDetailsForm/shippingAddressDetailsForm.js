import { LightningElement, api, wire } from 'lwc';
import getFormOptions from '@salesforce/apex/ShippingAddressController.getFormOptions';
import { LOCATION_TYPE_ICONS, DEFAULT_LOCATION_ICON } from 'c/shippingAddressUtils';
import { parseRange } from 'c/shippingAddressHoursPicker';

const YES = 'Yes';
const EMPTY_DETAILS = {
    buildingName: '',
    locationType: '',
    palletsAtGround: '',
    loadingDock: '',
    palletJack: '',
    elevator: '',
    flightsOfStairs: '',
    deliveryDays: [],
    hours: '',
    vatId: ''
};

const REQUIRED_TEXT_FIELDS = ['buildingName', 'locationType', 'palletsAtGround', 'loadingDock', 'elevator', 'flightsOfStairs'];

/**
 * Whether every required question is answered, by the same rules as validate() but without showing
 * errors. Parents use it to keep Save off until the form is complete.
 * @param {Object} details SiteDetails from the change event
 * @param {boolean} showVat Whether a VAT ID is required
 * @returns {boolean} True when complete
 */
export function isDetailsComplete(details, showVat) {
    if (!details) {
        return false;
    }
    const filled = (value) => String(value ?? '').trim() !== '';
    return REQUIRED_TEXT_FIELDS.every((field) => filled(details[field]))
        && (details.loadingDock !== YES || filled(details.palletJack))
        && (details.deliveryDays?.length ?? 0) > 0
        // Unreadable old hours text doesn't count: the user has to pick new times.
        && parseRange(details.hours) !== null
        && (!showVat || filled(details.vatId));
}

/**
 * Site-detail questions shared by the add, edit and complete views.
 * Holds no data access beyond loading the picklist choices; the parent saves.
 *
 * @fires change - detail: { value } with the current SiteDetails object
 */
export default class ShippingAddressDetailsForm extends LightningElement {
    /** Ask for a VAT ID (addresses outside the US). */
    @api showVat = false;

    details = { ...EMPTY_DETAILS };
    locationTypes = [];
    deliveryDayValues = [];
    showGroupErrors = false;
    optionsError;

    /**
     * SiteDetails to edit (see ShippingAddressController.SiteDetails).
     * @type {Object}
     */
    @api
    get value() {
        return this.details;
    }
    set value(incoming) {
        this.details = { ...EMPTY_DETAILS, ...(incoming ?? {}), deliveryDays: [...(incoming?.deliveryDays ?? [])] };
    }

    @wire(getFormOptions)
    wiredOptions({ data, error }) {
        if (data) {
            this.locationTypes = data.locationTypes ?? [];
            this.deliveryDayValues = data.deliveryDays ?? [];
            this.optionsError = undefined;
        } else if (error) {
            this.optionsError = 'The answer choices could not be loaded. Refresh the page and try again.';
        }
    }

    get locationTiles() {
        return this.locationTypes.map((type) => ({
            value: type,
            icon: LOCATION_TYPE_ICONS[type] ?? DEFAULT_LOCATION_ICON,
            checked: this.details.locationType === type,
            className: this.details.locationType === type ? 'tile tile_selected' : 'tile'
        }));
    }

    get dayChips() {
        const selected = new Set(this.details.deliveryDays);
        return this.deliveryDayValues.map((day) => ({
            value: day,
            checked: selected.has(day),
            className: selected.has(day) ? 'chip chip_selected' : 'chip'
        }));
    }

    get showPalletJack() {
        return this.details.loadingDock === YES;
    }

    get buildingNameCount() {
        return `${(this.details.buildingName ?? '').length}/30`;
    }

    get locationTypeError() {
        return this.showGroupErrors && !this.details.locationType;
    }

    get deliveryDaysError() {
        return this.showGroupErrors && this.details.deliveryDays.length === 0;
    }

    get buildingClass() { return 'question'; }
    get locationTypeClass() { return this.questionClass(this.locationTypeError); }
    get deliveryDaysClass() { return this.questionClass(this.deliveryDaysError); }
    get hoursClass() { return 'question'; }
    get palletsClass() { return 'question'; }
    get dockClass() { return 'question'; }
    get palletJackClass() { return 'question'; }
    get elevatorClass() { return 'question'; }
    get stairsClass() { return 'question'; }
    get vatClass() { return 'question'; }

    /**
     * Shows errors on every unanswered question.
     * @returns {boolean} True when all required questions are answered
     */
    @api
    validate() {
        this.showGroupErrors = true;
        const baseValid = [...this.template.querySelectorAll('lightning-input, c-shipping-address-yes-no')]
            .map((field) => field.reportValidity())
            .every(Boolean);
        const hoursValid = this.template.querySelector('c-shipping-address-hours-picker')?.validate() ?? false;
        return baseValid && hoursValid && Boolean(this.details.locationType) && this.details.deliveryDays.length > 0;
    }

    handleTextChange(event) {
        // lightning-input's change event crosses shadow boundaries; without this the parent also gets the
        // raw text as the form's value and every other answer is wiped.
        event.stopPropagation();
        this.update(event.target.dataset.field, event.target.value ?? '');
    }

    handleRadioChange(event) {
        const field = event.target.dataset.field;
        this.update(field, event.detail.value);
        if (field === 'loadingDock' && event.detail.value !== YES) {
            this.update('palletJack', '');
        }
    }

    handleLocationTypeChange(event) {
        this.update('locationType', event.target.value);
    }

    handleDayToggle(event) {
        const day = event.target.value;
        const days = new Set(this.details.deliveryDays);
        if (event.target.checked) {
            days.add(day);
        } else {
            days.delete(day);
        }
        // Keep picklist order so the saved multi-select value is stable.
        this.update('deliveryDays', this.deliveryDayValues.filter((value) => days.has(value)));
    }

    handleHoursChange(event) {
        event.stopPropagation();
        this.update('hours', event.detail.value);
    }

    update(field, fieldValue) {
        this.details = { ...this.details, [field]: fieldValue };
        this.dispatchEvent(new CustomEvent('change', { detail: { value: { ...this.details } } }));
    }

    questionClass(hasError) {
        return hasError ? 'question question_error' : 'question';
    }
}
