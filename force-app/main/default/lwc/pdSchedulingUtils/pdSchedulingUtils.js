/**
 * Shared constants for the PD Scheduling components.
 */

/** Session status values. */
export const SESSION_STATUS = Object.freeze({
    TO_SCHEDULE: 'toSchedule',
    INCOMPLETE: 'incomplete',
    REQUEST_SUBMITTED: 'requestSubmitted',
    SCHEDULED: 'scheduled',
    CHANGE_REQUESTED: 'changeRequested',
    COMPLETED: 'completed'
});

/** Session categories (Product2.Professional_Services_Session_Category__c). */
export const SESSION_CATEGORY = Object.freeze({
    LAUNCH: 'Launch',
    STRENGTHEN: 'Strengthen',
    COACH: 'Coach'
});

/** Number of steps in the scheduling popup, shown as "Incomplete (step/total)". */
export const SCHEDULING_STEPS = 3;

/**
 * Dashboard tabs and the statuses each one shows. Incomplete (draft) sessions count as To Schedule;
 * submitted requests count as Scheduled, since the customer's part is done.
 */
export const SESSION_TABS = Object.freeze([
    { value: 'all', label: 'All', statuses: Object.values(SESSION_STATUS) },
    { value: 'toSchedule', label: 'To Schedule', statuses: [SESSION_STATUS.TO_SCHEDULE, SESSION_STATUS.INCOMPLETE] },
    { value: 'scheduled', label: 'Scheduled', statuses: [SESSION_STATUS.REQUEST_SUBMITTED, SESSION_STATUS.SCHEDULED, SESSION_STATUS.CHANGE_REQUESTED] },
    { value: 'completed', label: 'Completed', statuses: [SESSION_STATUS.COMPLETED] }
]);

/** Session time choices, matching the SA Required_Local_Start/End_Time__c picklists (7:00 AM–8:00 PM, 15 minutes). */
export const SESSION_TIME_BOUNDS = Object.freeze({ start: 7 * 60, end: 20 * 60, step: 15 });

/** Training location choices (SA Training_Type__c). */
export const TRAINING_LOCATIONS = Object.freeze(['Onsite', 'Remote']);

/** SA Type_of_Attendees__c values. */
export const ATTENDEE_TYPES = Object.freeze(
    ['Teachers', 'Coaches', 'Central Office Staff', 'Interventionists', 'Principals/Asst. Principals', 'Trainers', 'Administrators', 'Coordinators', 'Other', 'TBD']
        .map((value) => ({ label: value, value }))
);

/** SA Participating_Grades__c values, with short labels for the chips. */
export const GRADES = Object.freeze([
    { label: 'PreK', value: 'PreK' },
    { label: 'K', value: 'Kinder' },
    ...['01', '02', '03', '04', '05', '06', '07', '08', '09', '10', '11', '12'].map((value) => ({ label: String(Number(value)), value })),
    { label: 'TBD', value: 'TBD' },
    { label: 'N/A', value: 'N/A' }
]);

/** Training contact roles (PD_Request__c.Training_Contact_Role__c today). */
export const CONTACT_ROLES = Object.freeze(
    ['Coach / Specialist', 'Help those that lead a district or school', 'Lead a district', 'Lead assessment', 'Lead curriculum & instruction',
        'Lead or assist with technology', 'Lead professional development', 'Parent or Student/Homeschool', 'Teach or assist in the classroom',
        'Teacher', 'Other']
        .map((value) => ({ label: value, value }))
);

/** What a change request is about (the change request popup's first question). */
export const CHANGE_REASONS = Object.freeze(
    ['Date or time', 'Location', 'Attendees', 'Topic', 'Other'].map((value) => ({ label: value, value }))
);

/** The change reason that asks for new preferred dates and times. */
export const CHANGE_REASON_DATE_TIME = 'Date or time';

const PREFERRED_DATE_LABELS = ['First choice', 'Second choice', 'Third choice (optional)'];
const REQUIRED_DATES = 2;
const DUPLICATE_DATE_MESSAGE = 'You already chose this date. Pick a different one.';

/**
 * Today as yyyy-mm-dd, the earliest preferred date.
 * @returns {string} Local date, e.g. "2026-12-05"
 */
export function todayIsoDate() {
    const today = new Date();
    const pad = (value) => String(value).padStart(2, '0');
    return `${today.getFullYear()}-${pad(today.getMonth() + 1)}-${pad(today.getDate())}`;
}

/**
 * The three preferred date inputs (first two required).
 * @param {string[]} dates Saved values, by position
 * @returns {Array<{index: number, label: string, value: string, required: boolean}>} One per input
 */
export function buildDateFields(dates = []) {
    return PREFERRED_DATE_LABELS.map((label, index) => ({
        index,
        label,
        value: dates[index] || '',
        required: index < REQUIRED_DATES
    }));
}

/**
 * Flags a preferred date that repeats an earlier one (setCustomValidity), and clears the flag otherwise.
 * @param {Iterable<HTMLElement>} dateInputs lightning-input type="date" elements, in order
 */
export function markDuplicateDates(dateInputs) {
    const seen = new Set();
    [...dateInputs].forEach((field) => {
        const value = field.value;
        field.setCustomValidity(value && seen.has(value) ? DUPLICATE_DATE_MESSAGE : '');
        if (value) {
            seen.add(value);
        }
    });
}

/**
 * A US phone number: optional +1, area code with or without ( ), then 3 + 4 digits, separated by a space,
 * - or . (area code and exchange can't start with 0 or 1). Used as lightning-input's pattern, so no ^ or $.
 */
export const PHONE_PATTERN = String.raw`(?:\+?1[\s.\-]?)?(?:\([2-9]\d{2}\)\s?|[2-9]\d{2}[\s.\-]?)[2-9]\d{2}[\s.\-]?\d{4}`;
export const PHONE_PATTERN_MESSAGE = 'Enter a 10-digit phone number, like (555) 555-0100.';

const PHONE_DISALLOWED = /[^\d\s().+-]/g;

/**
 * Removes letters and other symbols from a phone input as the user types, and returns what's left.
 * @param {HTMLElement} field lightning-input type="tel"
 * @returns {string} The cleaned value, e.g. "(555) 555-0100"
 */
export function cleanPhoneInput(field) {
    const value = field.value || '';
    const cleaned = value.replace(PHONE_DISALLOWED, '');
    if (cleaned !== value) {
        field.value = cleaned;
    }
    return cleaned;
}

/**
 * Shows errors on every field in a template and reports whether all are valid: base inputs, plus custom
 * components marked class="validate" (reportValidity(), or validate() for the hours picker).
 * @param {object} template The component's this.template
 * @returns {boolean} True when every field is valid
 */
export function reportFieldsValidity(template) {
    const baseFields = [...template.querySelectorAll('lightning-input, lightning-combobox, lightning-textarea')];
    const customFields = [...template.querySelectorAll('.validate')];
    return [
        ...baseFields.map((field) => field.reportValidity()),
        ...customFields.map((field) => (field.reportValidity ? field.reportValidity() : field.validate()))
    ].every(Boolean);
}

/**
 * One-line address for lists and summaries.
 * @param {object} address { street, city, state, postalCode }
 * @returns {string} "1000 Broadway, Oakland, CA 94607"
 */
export function formatAddress(address) {
    if (!address) {
        return '';
    }
    const cityLine = [address.city, [address.state, address.postalCode].filter(Boolean).join(' ')].filter(Boolean).join(', ');
    return [address.street, cityLine].filter(Boolean).join(', ');
}
