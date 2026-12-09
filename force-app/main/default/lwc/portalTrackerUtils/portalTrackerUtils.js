// RFS23-13522 - Site Tracking Project
// Shared browser detection utilities. Parses user agent and screen properties to
// produce device type, browser, OS, and screen size strings stored on tracking records.
/**
 * @description Shared utility functions for portal tracking components.
 * Imported by portalTracker and flowPortalTracker to avoid duplication.
 */

/**
 * Detects device category from the user agent string.
 * @returns {string} 'Desktop' | 'Mobile' | 'Tablet' | 'Smartwatch'
 */
export function parseDeviceType() {
    const ua = navigator.userAgent;
    const hasTouch = ('ontouchstart' in window) || navigator.maxTouchPoints > 0 || navigator.msMaxTouchPoints > 0;

    if (/watch/i.test(ua)) return 'Smartwatch';
    if (/tablet|ipad|playbook|silk/i.test(ua) || (/android/i.test(ua) && !/mobile/i.test(ua))) return 'Tablet';
    if (/mobile|android|iphone|ipod|blackberry|iemobile|opera mini|windows phone/i.test(ua)) return 'Mobile';
    if (hasTouch) return 'Mobile';
    return 'Desktop';
}

/**
 * Parses browser name and major version from the user agent string.
 * @returns {string} Formatted as 'Name Version' (e.g. 'Chrome 120.0') or 'Unknown'.
 */
export function parseBrowser() {
    const ua = navigator.userAgent;
    let name, version;

    if (/edg\//i.test(ua))                             { name = 'Edge';    version = ua.match(/edg\/(\d+\.\d+)/i)?.[1]; }
    else if (/chrome|crios/i.test(ua))                 { name = 'Chrome';  version = ua.match(/(?:chrome|crios)\/(\d+\.\d+)/i)?.[1]; }
    else if (/safari/i.test(ua) && !/chrome/i.test(ua) && !/android/i.test(ua)){ name = 'Safari';  version = ua.match(/version\/(\d+\.\d+)/i)?.[1]; }
    else if (/firefox|fxios/i.test(ua))                { name = 'Firefox'; version = ua.match(/(?:firefox|fxios)\/(\d+\.\d+)/i)?.[1]; }
    else if (/opr\//i.test(ua))                        { name = 'Opera';   version = ua.match(/opr\/(\d+\.\d+)/i)?.[1]; }
    else if (/msie|trident/i.test(ua))                 { name = 'IE';      version = ua.match(/(?:msie |rv:)(\d+\.\d+)/i)?.[1]; }

    return name && version ? `${name} ${version}` : name || 'Unknown';
}

/**
 * Parses operating system name and version from the user agent string.
 * @returns {string} Formatted as 'Name Version' (e.g. 'macOS 10.15') or 'Unknown'.
 */
export function parseOS() {
    const ua = navigator.userAgent;
    let os, version;

    if (/windows|win32/i.test(ua)) {
        os = 'Windows';
        version = ua.match(/windows (?:nt |phone )?(\d+\.\d+)/i)?.[1];
        if (version === '10.0') version = '10';
        if (version === '6.3')  version = '8.1';
        if (version === '6.2')  version = '8';
    } else if (/iphone|ipad|ipod/i.test(ua)) {
        // iOS check must come before macOS — iPhone UAs contain "like Mac OS X"
        os = 'iOS';
        version = ua.match(/os [_-]?(\d+[_-]\d+)/i)?.[1]?.replace(/_/g, '.');
    } else if (/macintosh|mac os x/i.test(ua)) {
        os = 'macOS';
        version = ua.match(/mac os x [_-]?(\d+[_-]\d+)/i)?.[1]?.replace(/_/g, '.');
    } else if (/android/i.test(ua)) {
        os = 'Android';
        version = ua.match(/android[_-]?(\d+\.\d+)/i)?.[1];
    } else if (/cros/i.test(ua)) {
        os = 'ChromeOS';
        version = ua.match(/cros x86_64 (\d+\.\d+)/i)?.[1];
    } else if (/linux/i.test(ua)) {
        os = 'Linux';
    }

    return os && version ? `${os} ${version}` : os || 'Unknown';
}

/**
 * Returns the screen resolution as a 'WxH' string (e.g. '1920x1080').
 * @returns {string|null} Resolution string, or null if unavailable.
 */
export function parseScreenSize() {
    try {
        const { width, height } = window.screen;
        return width && height ? `${width}x${height}` : null;
    } catch (e) {
        return null;
    }
}

/**
 * Returns the browser viewport dimensions as a 'WxH' string (e.g. '1440x789').
 * Differs from screen resolution — reflects the actual usable rendering area.
 * @returns {string|null} Viewport string, or null if unavailable.
 */
export function parseViewport() {
    try {
        const { innerWidth, innerHeight } = window;
        return innerWidth && innerHeight ? `${innerWidth}x${innerHeight}` : null;
    } catch (e) {
        return null;
    }
}

/**
 * Returns the browser's configured language/locale (e.g. 'en-US', 'fr-FR').
 * @returns {string|null} Locale string, or null if unavailable.
 */
export function parseLanguage() {
    try {
        return navigator.language || null;
    } catch (e) {
        return null;
    }
}

/**
 * Returns the user's local IANA timezone (e.g. 'America/New_York').
 * @returns {string|null} Timezone string, or null if unavailable.
 */
export function parseTimezone() {
    try {
        return Intl.DateTimeFormat().resolvedOptions().timeZone || null;
    } catch (e) {
        return null;
    }
}