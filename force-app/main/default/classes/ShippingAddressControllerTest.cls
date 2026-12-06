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
    private static final String OTHER_USER = 'Other User Site';
    private static final String STATUS_SUBMITTED = 'Submitted';
    private static final String STATUS_CONFIRMED = 'Confirmed';
    private static final String STATUS_IN_PROGRESS = 'In Progress';
    private static final Integer BULK_COUNT = 251;

    @TestSetup
    static void setupTestData() {
        Account account = new Account(Name = 'Shipping Address Test District');
        insert account;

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

        User otherUser = createStandardUser();
        Shipping_Address__c othersAddress = buildCompleteAddress(account.Id, OTHER_USER);
        othersAddress.OwnerId = otherUser.Id;
        insert othersAddress;

        insert new List<Order_Allocation__c>{
            new Order_Allocation__c(Shipping_Address__c = complete.Id, Status__c = STATUS_CONFIRMED,
                Confirmed_By__c = 'Pat Customer', Confirmed_Date__c = Date.today(), Lock_Allocation__c = true),
            new Order_Allocation__c(Shipping_Address__c = complete.Id, Status__c = STATUS_SUBMITTED)
        };
    }

    @IsTest
    static void shouldReturnOnlyCurrentActiveOwnedAddresses_WhenListing() {
        Test.startTest();
        List<ShippingAddressController.ShippingAddressRow> rows = ShippingAddressController.getAddresses(null);
        Test.stopTest();

        Set<String> names = new Set<String>();
        for (ShippingAddressController.ShippingAddressRow row : rows) {
            names.add(row.buildingName);
        }
        Assert.areEqual(new Set<String>{ OWNED_COMPLETE, OWNED_INCOMPLETE }, names,
            'Only active, current addresses owned by the user (no contact account) should be listed');
    }

    @IsTest
    static void shouldCountOnlyOpenAllocations_WhenListing() {
        Test.startTest();
        ShippingAddressController.ShippingAddressRow row = findRow(ShippingAddressController.getAddresses(null), OWNED_COMPLETE);
        Test.stopTest();

        Assert.areEqual(1, row.openOrderCount, 'Confirmed counts as open; Submitted does not');
        Assert.isFalse(row.isMissingDetails, 'A fully answered address should not be flagged');
    }

    @IsTest
    static void shouldFlagMissingDetails_WhenRequiredAnswersBlank() {
        Test.startTest();
        ShippingAddressController.ShippingAddressRow row = findRow(ShippingAddressController.getAddresses(null), OWNED_INCOMPLETE);
        Test.stopTest();

        Assert.isTrue(row.isMissingDetails, 'An address without site details should be flagged');
        Assert.areEqual(0, row.openOrderCount, 'No allocations use this address');
    }

    @IsTest
    static void shouldListAllAddresses_WhenUserOwnsMoreThanOneBatch() {
        Id accountId = [SELECT Id FROM Account LIMIT 1].Id;
        List<Shipping_Address__c> bulkAddresses = new List<Shipping_Address__c>();
        for (Integer index = 0; index < BULK_COUNT; index++) {
            bulkAddresses.add(buildCompleteAddress(accountId, 'Bulk Site ' + index));
        }
        insert bulkAddresses;

        Test.startTest();
        List<ShippingAddressController.ShippingAddressRow> rows = ShippingAddressController.getAddresses(null);
        Test.stopTest();

        Assert.areEqual(BULK_COUNT + 2, rows.size(), 'Bulk addresses plus the two in-scope setup addresses');
    }

    @IsTest
    static void shouldThrow_WhenAddressBelongsToAnotherUser() {
        Id othersId = addressId(OTHER_USER);

        Test.startTest();
        try {
            ShippingAddressController.getAddress(othersId, null);
            Assert.fail('Expected AuraHandledException for an out-of-scope address');
        } catch (AuraHandledException error) {
            Assert.isTrue(error.getMessage().contains('no longer available'), 'Message should be customer-safe');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldThrow_WhenAddressIsSuperseded() {
        Id supersededId = addressId(OWNED_SUPERSEDED);

        Test.startTest();
        try {
            ShippingAddressController.getAddress(supersededId, null);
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
        Id newId = ShippingAddressController.createAddress(input, null, null);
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
            ShippingAddressController.createAddress(input, null, null);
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
            ShippingAddressController.createAddress(input, null, null);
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
        ShippingAddressController.SaveResult result = ShippingAddressController.saveDetails(incompleteId, details, null, null);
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
        ShippingAddressController.SaveResult result = ShippingAddressController.saveDetails(originalId, details, null, null);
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
        ShippingAddressController.deactivateAddress(originalId, null, null);
        Test.stopTest();

        Shipping_Address__c saved = [SELECT Inactive_Shipping_Addresse__c, Updated_Shipping_Address__c FROM Shipping_Address__c WHERE Id = :originalId];
        Assert.isTrue(saved.Inactive_Shipping_Addresse__c, 'Address should be inactive');
        Assert.isNull(saved.Updated_Shipping_Address__c, 'Deactivation never creates a copy');
    }

    @IsTest
    static void shouldRecordTrackingEvent_WhenCreatingWithCycle() {
        ShippingAddressController.TrackingContext context = new ShippingAddressController.TrackingContext();
        context.flowName = 'LWC | Add Shipping Address';
        context.interviewId = 'test-interview-1';

        Test.startTest();
        String cycleId = ShippingAddressController.startTracking(context);
        Id newId = ShippingAddressController.createAddress(buildNewAddressInput('United States'), cycleId, null);
        Test.stopTest();

        Assert.isNotNull(cycleId, 'A tracking cycle should start');
        Portal_Analytics__c event = [SELECT Event_Type__c, Shipping_Address__c FROM Portal_Analytics__c WHERE Flow_Cycle_ID__c = :cycleId LIMIT 1];
        Assert.areEqual('Shipping Address Created', event.Event_Type__c, 'Event type should match the Add flow');
        Assert.areEqual(newId, event.Shipping_Address__c, 'Event should reference the new address');
    }

    @IsTest
    static void shouldReturnNull_WhenTrackingContextMissing() {
        Test.startTest();
        String cycleId = ShippingAddressController.startTracking(null);
        Test.stopTest();

        Assert.isNull(cycleId, 'No context means no tracking');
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
    static void shouldListTestUsersAddresses_WhenTestUserSetInSandbox() {
        PortalTestUser.isSandboxOverride = true;
        Id otherUserId = [SELECT OwnerId FROM Shipping_Address__c WHERE Label__c = :OTHER_USER].OwnerId;

        Test.startTest();
        List<ShippingAddressController.ShippingAddressRow> rows = ShippingAddressController.getAddresses(otherUserId);
        Test.stopTest();

        Assert.areEqual(1, rows.size(), 'Only the test user\'s own address (the test user has no account)');
        Assert.areEqual(OTHER_USER, rows[0].buildingName, 'Address owned by the test user');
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
