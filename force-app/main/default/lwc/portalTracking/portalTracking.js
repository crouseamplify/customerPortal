// Shared portal analytics helpers for the portal LWCs. See
// docs/superpowers/specs/2026-12-09-portal-lwc-tracking-design.md.
import currentUserId from '@salesforce/user/Id';
import { parseBrowser, parseDeviceType, parseLanguage, parseOS, parseScreenSize, parseTimezone } from 'c/portalTrackerUtils';

// Same key the site-wide portalTracker and flowPortalTracker use, so every portal component and
// flow in the browser tab shares one session.
const SESSION_KEY = 'portal_session_id';
const SESSION_USER_KEY = 'portal_session_user';

// Used only when the browser blocks sessionStorage: one session per page load.
let pageLoadSessionId;

/**
 * The portal session Id for this browser tab: read from sessionStorage, or created and saved.
 * A new session starts when a different user signs in on the same tab.
 * @returns {string} Session Id
 */
export function getPortalSessionId() {
    try {
        let sessionId = sessionStorage.getItem(SESSION_KEY);
        const sessionUser = sessionStorage.getItem(SESSION_USER_KEY);
        if (!sessionId || (sessionUser && sessionUser !== currentUserId)) {
            sessionId = crypto.randomUUID();
            sessionStorage.setItem(SESSION_KEY, sessionId);
        }
        sessionStorage.setItem(SESSION_USER_KEY, currentUserId);
        return sessionId;
    } catch {
        pageLoadSessionId ??= crypto.randomUUID();
        return pageLoadSessionId;
    }
}

/**
 * Browser details for PortalTrackingService.TrackingContext, parsed the same way as the site-wide
 * portalTracker (c/portalTrackerUtils) so reports group LWC and page events together. No viewport:
 * under Lightning Out the component runs in a frame, so it would be the frame's size.
 * @returns {Object} TrackingContext
 */
export function buildTrackingContext() {
    return {
        sessionId: getPortalSessionId(),
        pageUrl: window.location.href,
        deviceType: parseDeviceType(),
        screenSize: parseScreenSize(),
        browser: parseBrowser(),
        os: parseOS(),
        language: parseLanguage(),
        timeZone: parseTimezone()
    };
}
