/**
 * Shared constants for the PD Scheduling components.
 */

/** Session status values. */
export const SESSION_STATUS = Object.freeze({
    TO_SCHEDULE: 'toSchedule',
    INCOMPLETE: 'incomplete',
    REQUEST_SUBMITTED: 'requestSubmitted',
    SCHEDULED: 'scheduled',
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
    { value: 'scheduled', label: 'Scheduled', statuses: [SESSION_STATUS.REQUEST_SUBMITTED, SESSION_STATUS.SCHEDULED] },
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
