/**
 * Tests for ShippingAddressController and ShippingAddressDataService.
 * Test data is built by private helpers: the org already has several TestDataFactory classes
 * (some managed), so a new one would collide.
 */
@IsTest
private class ShippingAddressControllerTest {

    private static final String OWNED_COMPLETE = 'Main Office';
    private static final String OWNED_INCOMPLETE = 'Annex Storage';
    private static final String OWNED_INACTIVE = 'Old Warehouse';
    private static final String OWNED_SUPERSEDED = 'Superseded Office';
    private static final String OTHER_ACCOUNT_SITE = 'Unrelated Site';
    private static final String AFFILIATED_SITE = 'Affiliated Site';
    private static final String HOME_ACCOUNT = 'Shipping Address Test District';
    private static final String AFFILIATED_ACCOUNT = 'Affiliated District';
    private static final String UNRELATED_ACCOUNT = 'Unrelated District';
    private static final String CONTACT_LAST_NAME = 'Shipping Portal Contact';

    // Stand in for a portal user's contact in every test method (see ShippingAddressDataService.testContact).
    static {
        List<Contact> contacts = [
            SELECT Id, AccountId, Account.Name FROM Contact WHERE LastName = :CONTACT_LAST_NAME LIMIT 1
        ];
        if (!contacts.isEmpty()) {
            ShippingAddressDataService.testContact = contacts[0];
        }
    }
    private static final String STATUS_SUBMITTED = 'Submitted';
    private static final String STATUS_CONFIRMED = 'Confirmed';
    private static final String STATUS_IN_PROGRESS = 'In Progress';
    private static final Integer BULK_COUNT = 251;

    @TestSetup
    static void setupTestData() {
        Account account = new Account(Name = HOME_ACCOUNT);
        Account affiliatedAccount = new Account(Name = AFFILIATED_ACCOUNT);
        Account unrelatedAccount = new Account(Name = UNRELATED_ACCOUNT);
        insert new List<Account>{ account, affiliatedAccount, unrelatedAccount };

        Contact contact = new Contact(LastName = CONTACT_LAST_NAME, AccountId = account.Id);
        insert contact;
        // Duplicates on purpose: each account must appear once in the choices.
        insert new List<Affiliations__c>{
            new Affiliations__c(Contact__c = contact.Id, Account__c = affiliatedAccount.Id),
            new Affiliations__c(Contact__c = contact.Id, Account__c = affiliatedAccount.Id),
            new Affiliations__c(Contact__c = contact.Id, Account__c = account.Id)
        };

        Shipping_Address__c complete = buildCompleteAddress(account.Id, OWNED_COMPLETE);
        Shipping_Address__c incomplete = new Shipping_Address__c(
            Account_Name__c = account.Id, Label__c = OWNED_INCOMPLETE,
            Shipping_Street_1__c = '2111 International Blvd', Shipping_City__c = 'Oakland',
            Shipping_State__c = 'CA', Shipping_Country__c = 'United States'
        );
        Shipping_Address__c inactive = buildCompleteAddress(account.Id, OWNED_INACTIVE);
        inactive.Inactive_Shipping_Addresse__c = true;
        insert new List<Shipping_Address__c>{ complete, incomplete, inactive };

        Shipping_Address__c superseded = buildCompleteAddress(account.Id, OWNED_SUPERSEDED);
        superseded.Updated_Shipping_Address__c = complete.Id;
        insert superseded;

        insert new List<Shipping_Address__c>{
            buildCompleteAddress(affiliatedAccount.Id, AFFILIATED_SITE),
            buildCompleteAddress(unrelatedAccount.Id, OTHER_ACCOUNT_SITE)
        };

        insert new List<Order_Allocation__c>{
            new Order_Allocation__c(Shipping_Address__c = complete.Id, Status__c = STATUS_CONFIRMED,
                Confirmed_By__c = 'Pat Customer', Confirmed_Date__c = Date.today(), Lock_Allocation__c = true),
            new Order_Allocation__c(Shipping_Address__c = complete.Id, Status__c = STATUS_SUBMITTED)
        };
    }

    @IsTest
    static void shouldReturnOnlyCurrentActiveOwnedAddresses_WhenListing() {
        Test.startTest();
        List<ShippingAddressController.ShippingAddressRow> rows = ShippingAddressController.getAddresses(null, null);
        Test.stopTest();

        Set<String> names = new Set<String>();
        for (ShippingAddressController.ShippingAddressRow row : rows) {
            names.add(row.buildingName);
        }
        Assert.areEqual(new Set<String>{ OWNED_COMPLETE, OWNED_INCOMPLETE }, names,
            'Only active, current addresses on the user\'s own account (the default) should be listed');
    }

    @IsTest
    static void shouldCountOnlyOpenAllocations_WhenListing() {
        Test.startTest();
        ShippingAddressController.ShippingAddressRow row = findRow(ShippingAddressController.getAddresses(null, null), OWNED_COMPLETE);
        Test.stopTest();

        Assert.areEqual(1, row.openOrderCount, 'Confirmed counts as open; Submitted does not');
        Assert.isFalse(row.isMissingDetails, 'A fully answered address should not be flagged');
    }

    @IsTest
    static void shouldFlagMissingDetails_WhenRequiredAnswersBlank() {
        Test.startTest();
        ShippingAddressController.ShippingAddressRow row = findRow(ShippingAddressController.getAddresses(null, null), OWNED_INCOMPLETE);
        Test.stopTest();

        Assert.isTrue(row.isMissingDetails, 'An address without site details should be flagged');
        Assert.areEqual(0, row.openOrderCount, 'No allocations use this address');
    }

    @IsTest
    static void shouldListAllAddresses_WhenUserOwnsMoreThanOneBatch() {
        Id accountId = accountId(HOME_ACCOUNT);
        List<Shipping_Address__c> bulkAddresses = new List<Shipping_Address__c>();
        for (Integer index = 0; index < BULK_COUNT; index++) {
            bulkAddresses.add(buildCompleteAddress(accountId, 'Bulk Site ' + index));
        }
        insert bulkAddresses;

        Test.startTest();
        List<ShippingAddressController.ShippingAddressRow> rows = ShippingAddressController.getAddresses(null, null);
        Test.stopTest();

        Assert.areEqual(BULK_COUNT + 2, rows.size(), 'Bulk addresses plus the two in-scope setup addresses');
    }

    @IsTest
    static void shouldListOwnAccountFirstThenEachAffiliatedAccountOnce() {
        Test.startTest();
        List<ShippingAddressController.AccountOption> options = ShippingAddressController.getAccountOptions(null);
        Test.stopTest();

        Assert.areEqual(2, options.size(), 'Own account plus one affiliated account, no duplicates');
        Assert.areEqual(HOME_ACCOUNT, options[0].name, 'The user\'s own account comes first');
        Assert.isTrue(options[0].isDefault, 'The user\'s own account is the default');
        Assert.areEqual(AFFILIATED_ACCOUNT, options[1].name, 'Affiliated account follows');
        Assert.isFalse(options[1].isDefault, 'Only one default');
    }

    @IsTest
    static void shouldListOnlySelectedAccountsAddresses_WhenAffiliatedAccountPicked() {
        Test.startTest();
        List<ShippingAddressController.ShippingAddressRow> rows =
            ShippingAddressController.getAddresses(accountId(AFFILIATED_ACCOUNT), null);
        Test.stopTest();

        Assert.areEqual(1, rows.size(), 'Only the affiliated account\'s address');
        Assert.areEqual(AFFILIATED_SITE, rows[0].buildingName, 'Affiliated address listed');
    }

    @IsTest
    static void shouldThrow_WhenAccountIsNotTheUsers() {
        Test.startTest();
        try {
            ShippingAddressController.getAddresses(accountId(UNRELATED_ACCOUNT), null);
            Assert.fail('Expected AuraHandledException for an account the user isn\'t affiliated with');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('access to this organization'), 'Message should be customer-safe');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldThrow_WhenAddressIsOnAnotherAccount() {
        Test.startTest();
        try {
            ShippingAddressController.getAddress(addressId(AFFILIATED_SITE), null, null);
            Assert.fail('Expected AuraHandledException for an address outside the selected account');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('no longer available'), 'Message should be customer-safe');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldSaveNewAddressUnderSelectedAccount() {
        Id affiliatedId = accountId(AFFILIATED_ACCOUNT);

        Test.startTest();
        Id newId = ShippingAddressController.createAddress(buildNewAddressInput('United States'), null, affiliatedId, null);
        Test.stopTest();

        Assert.areEqual(affiliatedId, [SELECT Account_Name__c FROM Shipping_Address__c WHERE Id = :newId].Account_Name__c,
            'New address belongs to the selected account');
    }

    @IsTest
    static void shouldThrow_WhenAddressIsSuperseded() {
        Id supersededId = addressId(OWNED_SUPERSEDED);

        Test.startTest();
        try {
            ShippingAddressController.getAddress(supersededId, null, null);
            Assert.fail('Expected AuraHandledException for a superseded address');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('no longer available'), 'Message should be customer-safe');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldCreateAddressWithDerivedFields_WhenNoLoadingDock() {
        ShippingAddressController.NewAddressInput input = buildNewAddressInput('United States');

        Test.startTest();
        Id newId = ShippingAddressController.createAddress(input, null, null, null);
        Test.stopTest();

        Shipping_Address__c created = [
            SELECT Lift_Gate_Required__c, Pallet_Jack__c, Days_of_Operation__c, AddressStatusShipping__c,
                LastVerifiedShipping__c, OwnerId, Label__c
            FROM Shipping_Address__c WHERE Id = :newId
        ];
        Assert.areEqual('Yes', created.Lift_Gate_Required__c, 'No dock means a lift gate is required');
        Assert.areEqual('No', created.Pallet_Jack__c, 'No dock means no pallet jack');
        Assert.areEqual('Monday;Wednesday', created.Days_of_Operation__c, 'Days should be stored as a multi-select value');
        Assert.areEqual('12/04/2026', created.AddressStatusShipping__c, 'Verified date goes into AddressStatusShipping__c (org convention)');
        Assert.areEqual('Verified', created.LastVerifiedShipping__c, 'Status goes into LastVerifiedShipping__c (org convention)');
        Assert.areEqual(UserInfo.getUserId(), created.OwnerId, 'The running user should own the new address');
    }

    @IsTest
    static void shouldThrow_WhenCreatingNonUsAddressWithoutVat() {
        ShippingAddressController.NewAddressInput input = buildNewAddressInput('Canada');

        Test.startTest();
        try {
            ShippingAddressController.createAddress(input, null, null, null);
            Assert.fail('Expected AuraHandledException when VAT ID is missing');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('VAT ID is required'), 'Message should name the missing VAT ID');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldThrow_WhenRequiredDetailsMissing() {
        ShippingAddressController.NewAddressInput input = buildNewAddressInput('United States');
        input.details.buildingName = '';
        input.details.deliveryDays = new List<String>();

        Test.startTest();
        try {
            ShippingAddressController.createAddress(input, null, null, null);
            Assert.fail('Expected AuraHandledException for missing answers');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('Building name is required'), 'Message should list the building name');
            Assert.isTrue(error.getMessage().contains('delivery day'), 'Message should list the delivery days');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldUpdateInPlace_WhenNoAllocationsUseAddress() {
        Id incompleteId = addressId(OWNED_INCOMPLETE);
        ShippingAddressController.SiteDetails details = buildDetails('Yes');

        Test.startTest();
        ShippingAddressController.SaveResult result = ShippingAddressController.saveDetails(incompleteId, details, null, null, null);
        Test.stopTest();

        Shipping_Address__c saved = [SELECT Lift_Gate_Required__c, Pallet_Jack__c, Hours_of_Operation__c FROM Shipping_Address__c WHERE Id = :incompleteId];
        Assert.isFalse(result.wasCopied, 'No allocations means no copy');
        Assert.areEqual(incompleteId, result.addressId, 'The same record stays in use');
        Assert.areEqual('No', saved.Lift_Gate_Required__c, 'A loading dock means no lift gate');
        Assert.areEqual('Yes', saved.Pallet_Jack__c, 'Pallet jack answer is kept when there is a dock');
        Assert.areEqual(details.hours, saved.Hours_of_Operation__c, 'Hours should be saved');
    }

    @IsTest
    static void shouldCopyAndMoveOpenAllocations_WhenAddressInUse() {
        Id originalId = addressId(OWNED_COMPLETE);
        ShippingAddressController.SiteDetails details = buildDetails('No');

        Test.startTest();
        ShippingAddressController.SaveResult result = ShippingAddressController.saveDetails(originalId, details, null, null, null);
        Test.stopTest();

        Assert.isTrue(result.wasCopied, 'An address on allocations should be copied');
        Assert.areEqual(1, result.allocationsMoved, 'Only the open allocation moves');
        Shipping_Address__c original = [SELECT Updated_Shipping_Address__c FROM Shipping_Address__c WHERE Id = :originalId];
        Assert.areEqual(result.addressId, original.Updated_Shipping_Address__c, 'Original should point at the copy');
        assertAllocationsAfterMove(result.addressId, originalId, details.hours);
    }

    @IsTest
    static void shouldDeactivateInPlace_WhenRequested() {
        Id originalId = addressId(OWNED_COMPLETE);

        Test.startTest();
        ShippingAddressController.deactivateAddress(originalId, null, null, null);
        Test.stopTest();

        Shipping_Address__c saved = [SELECT Inactive_Shipping_Addresse__c, Updated_Shipping_Address__c FROM Shipping_Address__c WHERE Id = :originalId];
        Assert.isTrue(saved.Inactive_Shipping_Addresse__c, 'Address should be inactive');
        Assert.isNull(saved.Updated_Shipping_Address__c, 'Deactivation never creates a copy');
    }

    @IsTest
    static void shouldCompleteAddTask_WhenAddressCreated() {
        PortalTrackingService.TrackingContext context = buildTrackingContext();

        Test.startTest();
        Id eventId = ShippingAddressController.startTracking(context, 'ADD_STARTED', null, null, null);
        Id newId = ShippingAddressController.createAddress(buildNewAddressInput('United States'), eventId, null, null);
        Test.stopTest();

        Portal_Analytics__c event = getTrackingEvent(eventId);
        Assert.areEqual('Shipping Address Created', event.Event_Type__c, 'Started record becomes Created');
        Assert.areEqual('Shipping addresses', event.Page_Name__c, 'Page name is the section');
        Assert.areEqual(newId, event.Shipping_Address__c, 'Event should reference the new address');
        Assert.isTrue(event.Flow_Completed__c, 'Completed means saved');
        Assert.isNotNull(event.Flow_End_Time__c, 'A saved task gets an end time');
        Assert.isNotNull(event.Flow_Duration_Seconds__c, 'A saved task gets a duration');
        Assert.isNull(event.Flow_Name__c, 'No flow terminology');
    }

    @IsTest
    static void shouldLogViewWithoutTiming_WhenListShows() {
        Test.startTest();
        Id eventId = ShippingAddressController.startTracking(buildTrackingContext(), 'VIEWED', null, null, null);
        Test.stopTest();

        Portal_Analytics__c event = getTrackingEvent(eventId);
        Assert.areEqual('Shipping Address Viewed', event.Event_Type__c, 'View event type');
        Assert.isNull(event.Flow_Start_Time__c, 'Views have no timing');
        Assert.isFalse(event.Flow_Completed__c, 'Views are not saves');
    }

    @IsTest
    static void shouldSetAddressAtStartAndRecordDeactivation_WhenEditing() {
        Id originalId = addressId(OWNED_COMPLETE);

        Test.startTest();
        Id eventId = ShippingAddressController.startTracking(buildTrackingContext(), 'EDIT_STARTED', originalId, null, null);
        Portal_Analytics__c started = getTrackingEvent(eventId);
        ShippingAddressController.deactivateAddress(originalId, eventId, null, null);
        Test.stopTest();

        Assert.areEqual('Edit Shipping Address Started', started.Event_Type__c, 'Edit opens as Started');
        Assert.areEqual(originalId, started.Shipping_Address__c, 'Address is set when Edit opens');
        Assert.isNotNull(started.Flow_Start_Time__c, 'Started records the start time');
        Assert.areEqual('Shipping Address Deactivated', getTrackingEvent(eventId).Event_Type__c, 'Deactivation has its own event');
    }

    @IsTest
    static void shouldRecordAllocationsUpdated_WhenSavedAddressWasCopied() {
        Id originalId = addressId(OWNED_COMPLETE);

        Test.startTest();
        Id eventId = ShippingAddressController.startTracking(buildTrackingContext(), 'EDIT_STARTED', originalId, null, null);
        ShippingAddressController.saveDetails(originalId, buildDetails('No'), eventId, null, null);
        Test.stopTest();

        Portal_Analytics__c event = getTrackingEvent(eventId);
        Assert.areEqual('Shipping Address Edited - Open Order Allocations Updated', event.Event_Type__c, 'Copy event type');
        Assert.areEqual(originalId, event.Shipping_Address__c, 'Event keeps the original address');
    }

    @IsTest
    static void shouldReturnNull_WhenTrackingInputInvalid() {
        Test.startTest();
        Id noContext = ShippingAddressController.startTracking(null, 'VIEWED', null, null, null);
        Id unknownEvent = ShippingAddressController.startTracking(buildTrackingContext(), 'NOT_AN_EVENT', null, null, null);
        Id finishEvent = ShippingAddressController.startTracking(buildTrackingContext(), 'CREATED', null, null, null);
        Id otherUsersAddress = ShippingAddressController.startTracking(buildTrackingContext(), 'EDIT_STARTED', addressId(OTHER_ACCOUNT_SITE), null, null);
        Test.stopTest();

        Assert.isNull(noContext, 'No context means no tracking');
        Assert.isNull(unknownEvent, 'Unknown event names are ignored');
        Assert.isNull(finishEvent, 'Finish events can only come from a save');
        Assert.isNull(otherUsersAddress, 'An address outside the user\'s scope is not tracked');
    }

    @IsTest
    static void shouldReturnPicklistChoices_WhenFormLoads() {
        Test.startTest();
        Map<String, List<String>> options = ShippingAddressController.getFormOptions();
        Test.stopTest();

        Assert.isTrue(options.get('locationTypes').contains('School'), 'Location types should include School');
        Assert.areEqual('Monday', options.get('deliveryDays')[0], 'Delivery days should keep picklist order');
    }

    @IsTest
    static void shouldRequireVatOnlyOutsideUs() {
        Assert.isFalse(ShippingAddressController.requiresVat('United States'), 'United States needs no VAT');
        Assert.isFalse(ShippingAddressController.requiresVat(' USA '), 'USA needs no VAT');
        Assert.isFalse(ShippingAddressController.requiresVat(null), 'Unknown country needs no VAT');
        Assert.isTrue(ShippingAddressController.requiresVat('Canada'), 'Canada needs a VAT ID');
    }

    @IsTest
    static void shouldUseTestUsersAccounts_WhenTestUserSetInSandbox() {
        PortalTestUser.isSandboxOverride = true;
        User testUser = createStandardUser();

        Test.startTest();
        List<ShippingAddressController.AccountOption> options = ShippingAddressController.getAccountOptions(testUser.Id);
        Test.stopTest();

        Assert.isTrue(options.isEmpty(), 'The test user (no contact) has no accounts, unlike the running user');
    }

    private static void assertAllocationsAfterMove(Id copyId, Id originalId, String expectedHours) {
        Order_Allocation__c moved = [
            SELECT Status__c, Confirmed_By__c, Confirmed_Date__c, Lock_Allocation__c, Hours_of_Operation__c
            FROM Order_Allocation__c WHERE Shipping_Address__c = :copyId
        ];
        Assert.areEqual(STATUS_IN_PROGRESS, moved.Status__c, 'Moved allocation goes back to In Progress');
        Assert.isNull(moved.Confirmed_By__c, 'Confirmation should be cleared');
        Assert.isNull(moved.Confirmed_Date__c, 'Confirmation date should be cleared');
        Assert.isFalse(moved.Lock_Allocation__c, 'Moved allocation should be unlocked');
        Assert.areEqual(expectedHours, moved.Hours_of_Operation__c, 'Hours should be copied to the allocation');
        Order_Allocation__c untouched = [SELECT Status__c FROM Order_Allocation__c WHERE Shipping_Address__c = :originalId];
        Assert.areEqual(STATUS_SUBMITTED, untouched.Status__c, 'Submitted allocation stays on the original');
    }

    private static ShippingAddressController.ShippingAddressRow findRow(List<ShippingAddressController.ShippingAddressRow> rows, String name) {
        for (ShippingAddressController.ShippingAddressRow row : rows) {
            if (row.buildingName == name) {
                return row;
            }
        }
        Assert.fail('Row not found: ' + name);
        return null;
    }

    private static PortalTrackingService.TrackingContext buildTrackingContext() {
        PortalTrackingService.TrackingContext context = new PortalTrackingService.TrackingContext();
        context.sessionId = 'test-session';
        context.pageUrl = 'https://example.com/shipping';
        return context;
    }

    private static Portal_Analytics__c getTrackingEvent(Id eventId) {
        return [
            SELECT Event_Type__c, Page_Name__c, Shipping_Address__c, Flow_Completed__c, Flow_Start_Time__c,
                   Flow_End_Time__c, Flow_Duration_Seconds__c, Flow_Name__c
            FROM Portal_Analytics__c WHERE Id = :eventId
        ];
    }

    private static Id accountId(String name) {
        return [SELECT Id FROM Account WHERE Name = :name LIMIT 1].Id;
    }

    private static Id addressId(String label) {
        return [SELECT Id FROM Shipping_Address__c WHERE Label__c = :label LIMIT 1].Id;
    }

    private static Shipping_Address__c buildCompleteAddress(Id accountId, String label) {
        return new Shipping_Address__c(
            Account_Name__c = accountId, Label__c = label, Delivery_Location_Type__c = 'School',
            Shipping_Street_1__c = '1000 Broadway', Shipping_City__c = 'Oakland', Shipping_State__c = 'CA',
            Shipping_Zip_Postal_Code__c = '94607', Shipping_Country__c = 'United States',
            Can_Entryway_Receive_Pallets__c = 'Yes', High_Loading_Dock__c = 'Yes', Pallet_Jack__c = 'Yes',
            Lift_Gate_Required__c = 'No', Elevator_to_Move_Pallets__c = 'Yes', Flights_of_Stairs__c = '0',
            Days_of_Operation__c = 'Monday;Tuesday', Hours_of_Operation__c = '8:00 AM – 3:00 PM'
        );
    }

    private static ShippingAddressController.SiteDetails buildDetails(String loadingDock) {
        ShippingAddressController.SiteDetails details = new ShippingAddressController.SiteDetails();
        details.buildingName = 'Lincoln Elementary';
        details.locationType = 'School';
        details.palletsAtGround = 'Yes';
        details.loadingDock = loadingDock;
        details.palletJack = 'Yes';
        details.elevator = 'No';
        details.flightsOfStairs = '1';
        details.deliveryDays = new List<String>{ 'Monday', 'Wednesday' };
        details.hours = '7:30 AM – 3:00 PM';
        return details;
    }

    private static ShippingAddressController.NewAddressInput buildNewAddressInput(String country) {
        ShippingAddressController.NewAddressInput input = new ShippingAddressController.NewAddressInput();
        input.street1 = '225 11th St';
        input.city = 'Oakland';
        input.state = 'CA';
        input.postalCode = '94607';
        input.country = country;
        input.verifiedDate = '12/04/2026';
        input.verificationStatus = 'Verified';
        input.details = buildDetails('No');
        return input;
    }

    private static User createStandardUser() {
        Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        User otherUser = new User(
            ProfileId = standardProfile.Id, LastName = 'Shipping Test', Alias = 'shptst',
            Email = 'shipping.test@example.com', Username = 'shipping.test' + unique + '@example.com',
            TimeZoneSidKey = 'America/New_York', LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
        insert otherUser;
        return otherUser;
    }
}
