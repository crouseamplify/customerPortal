// Shared constants and helpers for the shipping address components.

/** lightning-icon utility icons standing in for the mockup's location-type glyphs. */
export const LOCATION_TYPE_ICONS = {
    School: 'utility:education',
    'School District': 'utility:hierarchy',
    Warehouse: 'utility:package',
    'Storage Unit': 'utility:archive',
    'Residential Address': 'utility:home',
    'Foreign Freight Forwarder Location': 'utility:world'
};

/** Shorter labels for the table, where space is tight. */
export const LOCATION_TYPE_SHORT_LABELS = { 'Foreign Freight Forwarder Location': 'Freight Forwarder' };

export const DEFAULT_LOCATION_ICON = 'utility:location';

/** Verification statuses that count as verified ("Validated" comes from the Addrexx page). */
const VERIFIED_STATUSES = new Set(['verified', 'validated']);

/**
 * Reads the user-facing message from an Apex error.
 * @param {Object} error Error from an Apex call
 * @returns {string} Message safe to show
 */
export function errorMessage(error) {
    return error?.body?.message || error?.message || 'Something went wrong. Please try again.';
}

/**
 * Whether a LastVerifiedShipping__c status means the address is verified.
 * @param {string} status Stored status
 * @returns {boolean} True when verified
 */
export function isVerifiedStatus(status) {
    return VERIFIED_STATUSES.has((status ?? '').toLowerCase());
}

/**
 * Whether a postMessage comes from the address validation page: the site itself (site-relative
 * Visualforce path) or a Salesforce Visualforce domain (Builder preview uses the absolute URL).
 * @param {MessageEvent} event Window message
 * @returns {boolean} True when trusted
 */
export function isTrustedAddressMessage(event) {
    if (event.origin === window.location.origin) {
        return true;
    }
    try {
        const host = new URL(event.origin).hostname;
        return host.endsWith('.vf.force.com') || host.endsWith('.visualforce.com');
    } catch {
        // Not a parseable origin (e.g. "null" from a sandboxed frame): not trusted.
        return false;
    }
}
