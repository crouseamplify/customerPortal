/**
 * TESTING ONLY: remove before leaving the dev sandbox, together with the testUserId component properties
 * (orderAllocationManager, shippingAddressManager) and the testUserId Apex parameters.
 *
 * Lets an internal user (e.g. an admin in Experience Builder) see a test portal user's data in a sandbox.
 * Portal users and production orgs always get the running user, whatever the page passes in.
 */
public without sharing class PortalTestUser {

    /** Lets tests stand in for the org's sandbox flag. */
    @TestVisible
    private static Boolean isSandboxOverride;

    /**
     * The user whose data to show.
     * @param testUserId Test User ID from the component properties, or blank
     * @return The test user in a sandbox for internal users; otherwise the running user
     * @throws StringException when the Test User ID isn't a valid Id
     * @example
     * Id userId = PortalTestUser.resolve(testUserId);
     */
    public static Id resolve(String testUserId) {
        if (String.isBlank(testUserId) || !canUseTestUser()) {
            return UserInfo.getUserId();
        }
        return Id.valueOf(testUserId.trim());
    }

    private static Boolean canUseTestUser() {
        Boolean isSandbox = isSandboxOverride ?? [SELECT IsSandbox FROM Organization LIMIT 1].IsSandbox;
        if (!isSandbox) {
            return false;
        }
        List<User> runningUsers = [SELECT ContactId FROM User WHERE Id = :UserInfo.getUserId() WITH SYSTEM_MODE LIMIT 1];
        return !runningUsers.isEmpty() && runningUsers[0].ContactId == null;
    }
}
