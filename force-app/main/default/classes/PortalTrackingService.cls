/**
 * Portal analytics (Portal_Analytics__c) for the portal LWCs. Replaces the flows' tracker for
 * components that run without a flow, including under Lightning Out.
 * See docs/superpowers/specs/2026-12-09-portal-lwc-tracking-design.md.
 *
 * Without sharing because portal users can't write Portal_Analytics__c (same as PortalTrackingController).
 * Tracking is best-effort: every method swallows its failures so it never blocks the customer.
 *
 * @example
 * Id eventId = PortalTrackingService.startTask(context, 'Shipping addresses', 'Edit Shipping Address Started', null);
 * PortalTrackingService.completeTask(new Portal_Analytics__c(Id = eventId, Event_Type__c = 'Shipping Address Edited'));
 */
public without sharing class PortalTrackingService {

    /** Environment for anything outside an Experience Cloud site (the external site, through Lightning Out). */
    private static final String ADMIN_PORTAL = 'Admin Portal';
    private static final Integer MAX_TEXT = 255;
    private static final String OTHER_SITE = 'Amplify Salesforce';
    private static final Set<String> SITE_ENVIRONMENTS = new Set<String>{ 'Amplify Customer Portal', 'Amplify Internal Support' };

    /**
     * Records a one-off event, such as a page view. No timing.
     * @param context Browser details from c/portalTracking
     * @param pageName Section name, e.g. "Shipping addresses"
     * @param eventType Event_Type__c value
     * @return Id of the new record, or null when tracking failed
     */
    public static Id logEvent(TrackingContext context, String pageName, String eventType) {
        return insertEvent(newEvent(context, pageName, eventType));
    }

    /**
     * Records the start of a task (add, edit). Finish it with completeTask when the user saves;
     * a task the user leaves stays unfinished.
     * @param context Browser details from c/portalTracking
     * @param pageName Section name, e.g. "Shipping addresses"
     * @param eventType Event_Type__c value, e.g. "Edit Shipping Address Started"
     * @param relatedValues Optional related-record fields to set from the start (e.g. Shipping_Address__c), or null
     * @return Id of the new record, to pass to completeTask; null when tracking failed
     */
    public static Id startTask(TrackingContext context, String pageName, String eventType, Portal_Analytics__c relatedValues) {
        Portal_Analytics__c event = newEvent(context, pageName, eventType);
        if (event == null) {
            return null;
        }
        event.Flow_Start_Time__c = System.now();
        if (relatedValues != null) {
            for (String field : relatedValues.getPopulatedFieldsAsMap().keySet()) {
                event.put(field, relatedValues.get(field));
            }
        }
        return insertEvent(event);
    }

    /**
     * Marks a task saved: sets the end time, duration and Completed, plus the caller's event type and
     * related-record fields. Only the running user's own unfinished task can be completed.
     * @param changes Record with Id (from startTask), Event_Type__c and any related-record fields
     */
    public static void completeTask(Portal_Analytics__c changes) {
        if (changes?.Id == null) {
            return;
        }
        try {
            List<Portal_Analytics__c> events = [
                SELECT Flow_Start_Time__c
                FROM Portal_Analytics__c
                WHERE Id = :changes.Id AND User_ID__c = :UserInfo.getUserId() AND Flow_Completed__c = false
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            if (events.isEmpty()) {
                return;
            }
            DateTime endTime = System.now();
            changes.Flow_End_Time__c = endTime;
            changes.Flow_Completed__c = true;
            DateTime startTime = events[0].Flow_Start_Time__c;
            if (startTime != null) {
                Integer seconds = (Integer) ((endTime.getTime() - startTime.getTime()) / 1000);
                changes.Flow_Duration_Seconds__c = seconds;
                changes.Flow_Duration_Formatted__c = formatDuration(seconds);
            }
            Database.update(changes, dmlOptions(), AccessLevel.SYSTEM_MODE);
        } catch (Exception error) {
            // Best-effort: the customer's save already succeeded and must not be reported as failed.
            return;
        }
    }

    private static Portal_Analytics__c newEvent(TrackingContext context, String pageName, String eventType) {
        if (context == null || String.isBlank(eventType)) {
            return null;
        }
        return new Portal_Analytics__c(
            Session_ID__c = String.isBlank(context.sessionId) ? UUID.randomUUID().toString() : context.sessionId,
            Page_Name__c = pageName,
            Event_Type__c = eventType,
            Page_URL__c = context.pageUrl?.right(MAX_TEXT),
            Device_Type__c = context.deviceType,
            Screen__c = context.screenSize,
            Browser__c = context.browser,
            OS__c = context.os,
            Language__c = context.language,
            Time_Zone__c = context.timeZone,
            User_ID__c = UserInfo.getUserId(),
            Environment__c = resolveEnvironment()
        );
    }

    private static Id insertEvent(Portal_Analytics__c event) {
        if (event == null) {
            return null;
        }
        try {
            Database.SaveResult result = Database.insert(event, dmlOptions(), AccessLevel.SYSTEM_MODE);
            return result.isSuccess() ? result.getId() : null;
        } catch (Exception error) {
            return null;
        }
    }

    /** Partial success, and over-long browser values are cut to fit instead of failing the save. */
    private static Database.DMLOptions dmlOptions() {
        Database.DMLOptions options = new Database.DMLOptions();
        options.optAllOrNone = false;
        options.allowFieldTruncation = true;
        return options;
    }

    /**
     * Admin Portal outside any Experience Cloud site (Lightning Out). Inside a site, the same values
     * PortalTrackingController records: the two portal site names, otherwise Amplify Salesforce.
     */
    private static String resolveEnvironment() {
        Id networkId = Network.getNetworkId();
        if (networkId == null) {
            return ADMIN_PORTAL;
        }
        List<Network> networks = [SELECT Name FROM Network WHERE Id = :networkId WITH SYSTEM_MODE LIMIT 1];
        String siteName = networks.isEmpty() ? null : networks[0].Name;
        return SITE_ENVIRONMENTS.contains(siteName) ? siteName : OTHER_SITE;
    }

    private static String formatDuration(Integer seconds) {
        return String.valueOf(seconds / 3600).leftPad(2, '0') + ':'
            + String.valueOf(Math.mod(seconds, 3600) / 60).leftPad(2, '0') + ':'
            + String.valueOf(Math.mod(seconds, 60)).leftPad(2, '0');
    }

    /**
     * Browser details collected by c/portalTracking.
     */
    public class TrackingContext {
        @AuraEnabled public String sessionId { get; set; }
        @AuraEnabled public String pageUrl { get; set; }
        @AuraEnabled public String deviceType { get; set; }
        @AuraEnabled public String screenSize { get; set; }
        @AuraEnabled public String browser { get; set; }
        @AuraEnabled public String os { get; set; }
        @AuraEnabled public String language { get; set; }
        @AuraEnabled public String timeZone { get; set; }
    }
}
