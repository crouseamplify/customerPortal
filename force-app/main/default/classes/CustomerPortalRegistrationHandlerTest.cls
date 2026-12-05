/**
 * Tests for CustomerPortalRegistrationHandler.
 *
 * Identity resolution is stubbed through the injectable PortalUserMatcher, so the
 * rejection matrix is exercised without provisioning portal users (which would need an
 * Account, a Contact and a community-enabled profile per test). Two tests instantiate
 * the real KeycloakBkPortalUserMatcher to keep its SOQL covered and its filters honest.
 *
 * Tests that are not about the FederationIdentifier stamp hand the stub a user whose
 * FederationIdentifier is already populated, so the handler short-circuits before DML
 * and no test depends on a fabricated Id surviving a save.
 */
@IsTest
private class CustomerPortalRegistrationHandlerTest {

    private static final String SUBJECT = 'f47ac10b-58cc-4372-a567-0e02b2c3d479';
    private static final String EMAIL = 'pat.portal@example.invalid';

    private static Integer fakeIdCounter = 1;

    // ---------- Rejections: subject presence ----------

    @IsTest
    static void createUserRejectsNullUserData() {
        String message = rejectionMessageFor(null);

        Assert.isTrue(
            message.contains('SUBJECT_MISSING'),
            'Null UserData should reject as SUBJECT_MISSING, got: ' + message
        );
    }

    @IsTest
    static void createUserRejectsBlankSubject() {
        String message = rejectionMessageFor(userData('', EMAIL));

        Assert.isTrue(
            message.contains('SUBJECT_MISSING'),
            'A blank subject should reject as SUBJECT_MISSING, got: ' + message
        );
    }

    // ---------- Matching key ----------

    /**
     * The subject claim is the only matching key. Pins that the matcher is asked for the
     * subject, so a future edit cannot quietly reintroduce email-based matching.
     */
    @IsTest
    static void createUserLooksUpTheSubject() {
        StubMatcher stub = new StubMatcher(new List<User>{ linkedUser() });
        CustomerPortalRegistrationHandler.matcher = stub;

        Test.startTest();
        new CustomerPortalRegistrationHandler().createUser(null, userData(SUBJECT, EMAIL));
        Test.stopTest();

        Assert.areEqual(SUBJECT, stub.requestedSubject, 'The matcher should be asked for the OIDC subject');
    }

    /**
     * Email no longer gates login: a missing email claim, and no email_verified claim at
     * all, must not block a user whose subject matches.
     */
    @IsTest
    static void createUserSucceedsWithoutAnyEmailClaim() {
        User linked = linkedUser();
        CustomerPortalRegistrationHandler.matcher = new StubMatcher(new List<User>{ linked });

        Test.startTest();
        User result = new CustomerPortalRegistrationHandler().createUser(null, userData(SUBJECT, null));
        Test.stopTest();

        Assert.areEqual(linked.Id, result.Id, 'A matched subject should log in regardless of email');
    }

    // ---------- Rejections: identity resolution ----------

    @IsTest
    static void createUserRejectsWhenNoUserMatches() {
        CustomerPortalRegistrationHandler.matcher = new StubMatcher(new List<User>());

        String message = rejectionMessageFor(userData(SUBJECT, EMAIL));

        Assert.isTrue(
            message.contains('NO_MATCHING_USER'),
            'An unmatched identity should reject as NO_MATCHING_USER, got: ' + message
        );
        Assert.isTrue(
            message.contains(SUBJECT),
            'The rejection should carry the Keycloak subject for triage, got: ' + message
        );
    }

    /**
     * Ambiguity is always a hard reject -- never pick-the-first. Guessing between two
     * users is an account takeover.
     */
    @IsTest
    static void createUserRejectsAmbiguousMatch() {
        User first = linkedUser();
        User second = linkedUser();
        CustomerPortalRegistrationHandler.matcher = new StubMatcher(new List<User>{ first, second });

        String message = rejectionMessageFor(userData(SUBJECT, EMAIL));

        Assert.isTrue(
            message.contains('AMBIGUOUS_MATCH'),
            'Two matches should reject as AMBIGUOUS_MATCH, got: ' + message
        );
        Assert.isTrue(
            message.contains(String.valueOf(first.Id)) && message.contains(String.valueOf(second.Id)),
            'The rejection should list every matched user Id for triage, got: ' + message
        );
    }

    // ---------- Success ----------

    @IsTest
    static void createUserReturnsTheSingleMatchedUser() {
        User linked = linkedUser();
        CustomerPortalRegistrationHandler.matcher = new StubMatcher(new List<User>{ linked });

        Test.startTest();
        User result = new CustomerPortalRegistrationHandler().createUser(null, userData(SUBJECT, EMAIL));
        Test.stopTest();

        Assert.areEqual(linked.Id, result.Id, 'The matched user should be returned');
    }

    @IsTest
    static void createUserStampsFederationIdentifierWhenEmpty() {
        User unstamped = insertStandardUser(null, null);
        CustomerPortalRegistrationHandler.matcher = new StubMatcher(new List<User>{ unstamped });

        Test.startTest();
        new CustomerPortalRegistrationHandler().createUser(null, userData(SUBJECT, EMAIL));
        Test.stopTest();

        Assert.areEqual(
            SUBJECT,
            [SELECT FederationIdentifier FROM User WHERE Id = :unstamped.Id].FederationIdentifier,
            'The Keycloak subject should be stamped as a reconciliation key'
        );
    }

    /**
     * The stamp is write-once. Overwriting would destroy the audit trail if a user were
     * ever re-linked to a different Keycloak subject.
     */
    @IsTest
    static void createUserPreservesAnExistingFederationIdentifier() {
        String existing = 'previously-stamped-subject';
        User stamped = insertStandardUser(existing, null);
        CustomerPortalRegistrationHandler.matcher = new StubMatcher(new List<User>{ stamped });

        Test.startTest();
        new CustomerPortalRegistrationHandler().createUser(null, userData(SUBJECT, EMAIL));
        Test.stopTest();

        Assert.areEqual(
            existing,
            [SELECT FederationIdentifier FROM User WHERE Id = :stamped.Id].FederationIdentifier,
            'An existing FederationIdentifier must not be overwritten'
        );
    }

    // ---------- updateUser ----------

    /**
     * Deliberately a no-op: Keycloak is not authoritative for Salesforce user attributes.
     * Asserting the user is untouched pins that decision against a well-meaning future edit.
     */
    @IsTest
    static void updateUserLeavesTheUserUntouched() {
        User existing = insertStandardUser('stamped-subject', null);

        Test.startTest();
        new CustomerPortalRegistrationHandler()
            .updateUser(existing.Id, null, userData(SUBJECT, 'someone.else@example.invalid'));
        Test.stopTest();

        User after = [SELECT Email, LastName, FederationIdentifier FROM User WHERE Id = :existing.Id];
        Assert.areEqual(existing.Email, after.Email, 'updateUser must not rewrite Email');
        Assert.areEqual(existing.LastName, after.LastName, 'updateUser must not rewrite LastName');
        Assert.areEqual('stamped-subject', after.FederationIdentifier, 'updateUser must not rewrite FederationIdentifier');
    }

    // ---------- The real matcher ----------

    /**
     * Covers the production SOQL. A standard (non-portal) user carrying the BK must not
     * match, which proves IsPortalEnabled is really in the WHERE clause -- the filter that
     * stops an internal user from being linked through the portal login page.
     */
    @IsTest
    static void bkMatcherExcludesNonPortalUsers() {
        String bk = uniqueBk();
        insertStandardUser(null, bk);

        Test.startTest();
        List<User> matches = new CustomerPortalRegistrationHandler.KeycloakBkPortalUserMatcher()
            .findBySubject(bk);
        Test.stopTest();

        Assert.isTrue(matches.isEmpty(), 'A standard user must not resolve as a portal identity');
    }

    @IsTest
    static void bkMatcherReturnsNothingForAnUnknownSubject() {
        Test.startTest();
        List<User> matches = new CustomerPortalRegistrationHandler.KeycloakBkPortalUserMatcher()
            .findBySubject(uniqueBk());
        Test.stopTest();

        Assert.isTrue(matches.isEmpty(), 'An unknown subject should return no matches');
    }

    // ---------- Helpers ----------

    private static String rejectionMessageFor(Auth.UserData data) {
        if (CustomerPortalRegistrationHandler.matcher == null) {
            CustomerPortalRegistrationHandler.matcher = new StubMatcher(new List<User>());
        }
        try {
            new CustomerPortalRegistrationHandler().createUser(null, data);
        } catch (CustomerPortalRegistrationHandler.RegistrationRejectedException rejected) {
            return rejected.getMessage();
        }
        Assert.fail('Expected the login to be rejected, but createUser returned normally');
        return null;
    }

    private static Auth.UserData userData(String subject, String email) {
        return new Auth.UserData(
            subject, 'Pat', 'Portal', 'Pat Portal', email,
            null, 'pat.portal', 'en_US', 'Open ID Connect', null, new Map<String, String>()
        );
    }

    /**
     * An in-memory user standing in for a resolved match. FederationIdentifier is
     * pre-populated so the stamp short-circuits and the fabricated Id never reaches DML.
     */
    private static User linkedUser() {
        return new User(
            Id = nextFakeUserId(),
            FederationIdentifier = 'already-stamped-' + fakeIdCounter
        );
    }

    private static Id nextFakeUserId() {
        return Id.valueOf(
            User.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                String.valueOf(fakeIdCounter++).leftPad(12, '0')
        );
    }

    /** Keycloak_User_BK__c is unique org-wide, so test values must not collide with real ones. */
    private static String uniqueBk() {
        return 't-' + EncodingUtil.convertToHex(Crypto.generateAesKey(128));
    }

    private static User insertStandardUser(String federationIdentifier, String keycloakBk) {
        Profile standardProfile = [SELECT Id FROM Profile WHERE UserType = 'Standard' LIMIT 1];
        String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        User newUser = new User(
            ProfileId = standardProfile.Id,
            Username = 'kc.test.' + unique + '@example.invalid',
            Email = 'kc.test.' + unique + '@example.invalid',
            FirstName = 'Pat',
            LastName = 'Portal',
            Alias = 'kctest',
            FederationIdentifier = federationIdentifier,
            Keycloak_User_BK__c = keycloakBk,
            TimeZoneSidKey = 'America/New_York',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US'
        );
        insert newUser;
        return newUser;
    }

    private class StubMatcher implements CustomerPortalRegistrationHandler.PortalUserMatcher {
        private final List<User> matches;
        public String requestedSubject;

        private StubMatcher(List<User> matches) {
            this.matches = matches;
        }

        public List<User> findBySubject(String subject) {
            requestedSubject = subject;
            return matches;
        }
    }
}
