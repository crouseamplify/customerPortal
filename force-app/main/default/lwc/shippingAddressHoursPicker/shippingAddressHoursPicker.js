import { LightningElement, api } from 'lwc';

// Shipping defaults: 6:00 AM–6:00 PM in 30-minute steps. Other callers can set their own bounds.
const DEFAULT_BOUNDS = Object.freeze({ start: 6 * 60, end: 18 * 60, step: 30 });
const SEPARATOR = ' – ';
const RANGE_SPLIT = /\s*(?:-|–|—|to)\s*/i;
const TIME_PART = /^(\d{1,2})(?::(\d{2}))?\s*([ap])?\.?\s*m?\.?$/i;

/**
 * Formats minutes after midnight as "7:30 AM".
 * @param {number} minutes Minutes after midnight
 * @returns {string} Display time
 */
export function formatTime(minutes) {
    const hours24 = Math.floor(minutes / 60);
    const hours12 = ((hours24 + 11) % 12) + 1;
    const suffix = hours24 < 12 ? 'AM' : 'PM';
    return `${hours12}:${String(minutes % 60).padStart(2, '0')} ${suffix}`;
}

/**
 * Formats a range the way it is saved to Hours_of_Operation__c, e.g. "7:30 AM – 3:00 PM".
 * @param {number} from Start, minutes after midnight
 * @param {number} to End, minutes after midnight
 * @returns {string} Saved text
 */
export function formatRange(from, to) {
    return `${formatTime(from)}${SEPARATOR}${formatTime(to)}`;
}

/**
 * Reads one time from free text ("8", "8:30", "8AM", "3p", "3:00 PM").
 * Without AM/PM, 7–11 are morning and 12–6 are afternoon, except a 6 that starts the range.
 * @param {string} text One side of the range
 * @param {boolean} isStart Whether this is the start of the range
 * @returns {number|null} Minutes after midnight, or null
 */
function parseTime(text, isStart) {
    const match = TIME_PART.exec(text.trim());
    if (!match) {
        return null;
    }
    let hours = Number(match[1]);
    const minutes = Number(match[2] ?? 0);
    const meridiem = match[3]?.toLowerCase();
    if (hours < 1 || hours > 12 || minutes > 59) {
        return null;
    }
    if (meridiem) {
        hours = (hours % 12) + (meridiem === 'p' ? 12 : 0);
    } else if (hours === 12 || hours < 6 || (hours === 6 && !isStart)) {
        hours = hours === 12 ? 12 : hours + 12;
    }
    return hours * 60 + minutes;
}

/**
 * Reads saved free text ("8AM-3PM", "8-3", "7:30 AM – 3:00 PM") into a range the picker can show.
 * @param {string} text Hours_of_Operation__c value
 * @param {{start: number, end: number, step: number}} [bounds] Picker bounds in minutes (defaults to the shipping picker's)
 * @returns {{from: number, to: number}|null} Range, or null when it can't be shown in the picker
 */
export function parseRange(text, bounds = DEFAULT_BOUNDS) {
    if (!text) {
        return null;
    }
    const parts = text.trim().split(RANGE_SPLIT);
    if (parts.length !== 2) {
        return null;
    }
    const from = parseTime(parts[0], true);
    const to = parseTime(parts[1], false);
    const fits = (value) => value !== null && value >= bounds.start && value <= bounds.end && value % bounds.step === 0;
    return fits(from) && fits(to) && to > from ? { from, to } : null;
}

/**
 * Time range as two dropdowns (From / To). Defaults to delivery hours in 30-minute steps,
 * 6:00 AM–6:00 PM (option B); set start-minutes, end-minutes and step-minutes for other ranges.
 * Saves the same text format the Add and Edit flows store today.
 *
 * @fires change - detail: { value } with the formatted range, or '' when incomplete
 */
export default class ShippingAddressHoursPicker extends LightningElement {
    @api label = 'What hours can you receive deliveries?';
    @api required = false;
    @api fromLabel = 'From';
    @api toLabel = 'To';

    /** Earliest time, in minutes after midnight. */
    @api
    get startMinutes() {
        return this.bounds.start;
    }
    set startMinutes(minutes) {
        this.setBound('start', minutes);
    }

    /** Latest time, in minutes after midnight. */
    @api
    get endMinutes() {
        return this.bounds.end;
    }
    set endMinutes(minutes) {
        this.setBound('end', minutes);
    }

    /** Minutes between options. */
    @api
    get stepMinutes() {
        return this.bounds.step;
    }
    set stepMinutes(minutes) {
        this.setBound('step', minutes);
    }

    bounds = { ...DEFAULT_BOUNDS };
    fromValue = '';
    toValue = '';
    unreadableValue = '';
    endCleared = false;
    _value = '';

    /**
     * Saved text. Readable values preselect the dropdowns; anything else is shown as
     * "Current entry" so the user can pick new times.
     * @type {string}
     */
    @api
    get value() {
        return this._value;
    }
    set value(text) {
        this._value = text ?? '';
        this.applyValue();
    }

    setBound(key, minutes) {
        const number = Number(minutes);
        if (Number.isFinite(number)) {
            this.bounds = { ...this.bounds, [key]: number };
            this.applyValue();
        }
    }

    // Re-read the saved text whenever it or the bounds change (property order isn't guaranteed).
    applyValue() {
        const range = parseRange(this._value, this.bounds);
        this.fromValue = range ? String(range.from) : '';
        this.toValue = range ? String(range.to) : '';
        this.unreadableValue = range || !this._value ? '' : this._value;
    }

    get fromOptions() {
        const { start, end, step } = this.bounds;
        return this.buildOptions(start, end - step);
    }

    get toOptions() {
        const { start, end, step } = this.bounds;
        const first = this.fromValue ? Number(this.fromValue) + step : start + step;
        return this.buildOptions(first, end);
    }

    renderedCallback() {
        if (!this.endCleared) {
            return;
        }
        this.endCleared = false;
        const endField = this.template.querySelector('.hours__to');
        endField.setCustomValidity(`Choose a time after ${formatTime(Number(this.fromValue))}.`);
        endField.reportValidity();
    }

    get hasUnreadableValue() {
        return Boolean(this.unreadableValue);
    }

    /**
     * Shows field errors and reports whether a complete range is selected.
     * @returns {boolean} True when valid
     */
    @api
    validate() {
        return [...this.template.querySelectorAll('lightning-combobox')]
            .map((field) => field.reportValidity())
            .every(Boolean);
    }

    handleFromChange(event) {
        // lightning-combobox's change event bubbles out of this component; parents only get ours.
        event.stopPropagation();
        this.fromValue = event.detail.value;
        if (this.toValue && Number(this.toValue) <= Number(this.fromValue)) {
            // The end no longer follows the start: clear it and say why (shown after render).
            this.toValue = '';
            this.endCleared = true;
        }
        this.notifyChange();
    }

    handleToChange(event) {
        event.stopPropagation();
        event.target.setCustomValidity('');
        this.toValue = event.detail.value;
        this.notifyChange();
    }

    notifyChange() {
        const complete = this.fromValue && this.toValue;
        this._value = complete ? formatRange(Number(this.fromValue), Number(this.toValue)) : '';
        if (complete) {
            this.unreadableValue = '';
        }
        this.dispatchEvent(new CustomEvent('change', { detail: { value: this._value } }));
    }

    buildOptions(first, last) {
        const options = [];
        for (let minutes = first; minutes <= last; minutes += this.bounds.step) {
            options.push({ label: formatTime(minutes), value: String(minutes) });
        }
        return options;
    }
}
