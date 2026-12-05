/**
 * Links Keycloak (Open ID Connect) identities to pre-existing Customer Portal users.
 *
 * This handler never provisions users. A Keycloak identity that does not resolve to
 * exactly one active, portal-enabled user is rejected, so the only way to gain portal
 * access is to already have it. Provisioning stays with the existing Contact-driven
 * process.
 *
 * Matching key is User.Keycloak_User_BK__c (the Keycloak user UUID, loaded by Boomi),
 * compared against the OIDC subject claim. The Keycloak BK and the subject are the same
 * value. Email is deliberately NOT used: it can drift between Keycloak, User and Contact,
 * and a drifted email must not block or misroute a login. A user without a BK cannot log
 * in through SSO.
 * Contact Type is deliberately NOT part of the login path -- it governs Amplify Admin
 * permissions, not LWR access.
 *
 * Configure on the Auth Provider as Registration Handler Type = Existing Apex Class.
 * The "Execute Registration As" user needs Manage External Users and read access to
 * User.Keycloak_User_BK__c.
 */
global with sharing class CustomerPortalRegistrationHandler implements Auth.RegistrationHandler {

    global enum RejectionReason {
        SUBJECT_MISSING,
        NO_MATCHING_USER,
        AMBIGUOUS_MATCH
    }

    @TestVisible
    private static PortalUserMatcher matcher = new KeycloakBkPortalUserMatcher();

    global User createUser(Id portalId, Auth.UserData data) {
        String subject = (data == null) ? null : data.identifier;
        if (String.isBlank(subject)) {
            throw reject(RejectionReason.SUBJECT_MISSING, null, null);
        }

        List<User> matches = matcher.findBySubject(subject);
        if (matches.isEmpty()) {
            throw reject(RejectionReason.NO_MATCHING_USER, subject, null);
        }
        if (matches.size() > 1) {
            throw reject(RejectionReason.AMBIGUOUS_MATCH, subject, matches);
        }

        User matched = matches[0];
        stampFederationIdentifier(matched, subject);
        return matched;
    }

    /**
     * Called on every login after the account link exists. Deliberately a no-op:
     * Keycloak is not authoritative for Salesforce user attributes, and silently
     * overwriting name/email here would fight the Contact-driven data model.
     */
    global void updateUser(Id userId, Id portalId, Auth.UserData data) {
        return;
    }

    /**
     * Builds the exception surfaced in Setup > Identity Provider Event Log. Includes a
     * stable reason code plus the subject and matched Ids for triage.
     */
    private static RegistrationRejectedException reject(
        RejectionReason reason,
        String subject,
        List<User> matches
    ) {
        List<String> parts = new List<String>{ 'SSO login rejected: ' + reason.name() };
        if (String.isNotBlank(subject)) {
            parts.add('subject=' + subject);
        }
        if (matches != null) {
            List<Id> matchedIds = new List<Id>();
            for (User matchedUser : matches) {
                matchedIds.add(matchedUser.Id);
            }
            parts.add('matchedUserIds=' + matchedIds);
        }
        return new RegistrationRejectedException(String.join(parts, ' | '));
    }

    /**
     * Write-only reconciliation stamp: records the Keycloak subject on the Salesforce
     * user so SSO-linked users are queryable without inspecting ThirdPartyAccountLink.
     * Never blocks login -- a failed stamp is a reporting gap, not an auth failure.
     * Now redundant with Keycloak_User_BK__c (same value); safe to delete this method
     * and its call site if the field is not wanted.
     */
    private static void stampFederationIdentifier(User matched, String subject) {
        if (String.isNotBlank(matched.FederationIdentifier)) {
            return;
        }
        try {
            Database.update(
                new User(Id = matched.Id, FederationIdentifier = subject),
                false,
                AccessLevel.SYSTEM_MODE
            );
        } catch (Exception stampFailure) {
            return;
        }
    }

    public interface PortalUserMatcher {
        List<User> findBySubject(String subject);
    }

    /**
     * Runs without sharing so identity resolution is deterministic regardless of the
     * registration user's record visibility. Scope is narrowed to this one query.
     *
     * All criteria stay in the WHERE clause. Filtering in memory would interact badly
     * with LIMIT 2: post-query filtering could hide a second match and turn an ambiguous
     * result into a false single match or a false NO_MATCHING_USER.
     *
     * Keycloak_User_BK__c is a unique external Id, so AMBIGUOUS_MATCH should be
     * unreachable; the check stays as a guard in case that constraint is ever relaxed.
     *
     * ProfileId / Profile.Name are projected for the not-yet-built profile include-list
     * (open decision -- Custom Metadata driven, include semantics).
     */
    @TestVisible
    private without sharing class KeycloakBkPortalUserMatcher implements PortalUserMatcher {
        public List<User> findBySubject(String subject) {
            return [
                SELECT Id, FederationIdentifier, ProfileId, Profile.Name
                FROM User
                WHERE Keycloak_User_BK__c = :subject
                  AND IsActive = true
                  AND IsPortalEnabled = true
                LIMIT 2
            ];
        }
    }

    public class RegistrationRejectedException extends Exception {}
}
