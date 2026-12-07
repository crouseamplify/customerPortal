/**
 * Tests for saving in the Order Allocation Manager: OrderAllocationSaveService and the controller's saveSite,
 * saveDraft and submitOrder. Built with private helpers like OrderAllocationControllerTest (the org's
 * TestDataFactory classes would collide). Tests run as an internal user; actingContactIdOverride stands in
 * for a portal contact where the Materials Contact rule matters.
 */
@IsTest
private class OrderAllocationSaveServiceTest {

    private static final String DISTRICT = 'Save Test District';
    private static final String PQ_OPEN = 'PQ SAVE OPEN';
    private static final String PQ_NOT_STARTED = 'PQ SAVE NOT STARTED';
    private static final String SITE_NAME = 'North Campus';
    private static final String COMPLETE_ADDRESS = 'Main Office';
    private static final String INCOMPLETE_ADDRESS = 'Annex';
    private static final String NEW_PHONE = '(510) 555-0142';
    private static final Decimal BIG_LINE_QUANTITY = 100;
    private static final Decimal SMALL_LINE_QUANTITY = 10;

    @TestSetup
    static void setupTestData() {
        Account district = new Account(Name = DISTRICT);
        insert district;
        Contact materials = new Contact(AccountId = district.Id, LastName = 'Materials', Email = 'materials@example.com',
            Phone = '(510) 555-0100', Contact_Type__c = 'Materials Contact');
        Contact teacher = new Contact(AccountId = district.Id, LastName = 'Teacher', Email = 'teacher@example.com');
        insert new List<Contact>{ materials, teacher };

        Blanket_Sales_Orders__c openOrder = buildOrder(district.Id, PQ_OPEN);
        Blanket_Sales_Orders__c notStarted = buildOrder(district.Id, PQ_NOT_STARTED);
        insert new List<Blanket_Sales_Orders__c>{ openOrder, notStarted };
        Order_Allocation_Request__c request = new Order_Allocation_Request__c(Blanket_Sales_Order__c = openOrder.Id, Status__c = 'Open');
        insert request;

        Product2 reader = new Product2(Name = 'Reader', Family = 'CKLA', IsActive = true);
        Product2 guide = new Product2(Name = 'Guide', Family = 'CKLA', IsActive = true);
        insert new List<Product2>{ reader, guide };
        Blanket_Sales_Order_Product__c bigLine = buildLine(openOrder.Id, reader.Id, BIG_LINE_QUANTITY);
        Blanket_Sales_Order_Product__c smallLine = buildLine(openOrder.Id, guide.Id, SMALL_LINE_QUANTITY);
        Blanket_Sales_Order_Product__c notStartedLine = buildLine(notStarted.Id, reader.Id, BIG_LINE_QUANTITY);
        insert new List<Blanket_Sales_Order_Product__c>{ bigLine, smallLine, notStartedLine };

        insert new List<Shipping_Address__c>{
            new Shipping_Address__c(Account_Name__c = district.Id, Label__c = COMPLETE_ADDRESS, Shipping_Street_1__c = '1000 Broadway',
                Shipping_City__c = 'Oakland', Shipping_State__c = 'CA', Shipping_Zip_Postal_Code__c = '94607',
                Shipping_Country__c = 'United States', Delivery_Location_Type__c = 'School', Can_Entryway_Receive_Pallets__c = 'Yes',
                Pallet_Jack__c = 'Yes', Elevator_to_Move_Pallets__c = 'No', Flights_of_Stairs__c = '0', High_Loading_Dock__c = 'No',
                Lift_Gate_Required__c = 'Yes', Days_of_Operation__c = 'Monday;Tuesday', Hours_of_Operation__c = '8am-4pm'),
            new Shipping_Address__c(Account_Name__c = district.Id, Label__c = INCOMPLETE_ADDRESS, Shipping_Street_1__c = '2 Annex Way',
                Shipping_City__c = 'Oakland', Shipping_State__c = 'CA', Shipping_Zip_Postal_Code__c = '94607',
                Shipping_Country__c = 'United States')
        };

        Order_Allocation__c site = new Order_Allocation__c(Order_Allocation_Request__c = request.Id,
            Related_Blanket_Sales_Order__c = openOrder.Id, Order_Allocation_Display_Name__c = SITE_NAME, Status__c = 'In Progress');
        insert site;
        insert new List<Order_Allocation_Product__c>{
            new Order_Allocation_Product__c(Order_Allocation__c = site.Id, Blanket_Sales_Order_Product__c = bigLine.Id,
                Product_ID__c = reader.Id, Quantity__c = 40),
            new Order_Allocation_Product__c(Order_Allocation__c = site.Id, Blanket_Sales_Order_Product__c = smallLine.Id,
                Product_ID__c = guide.Id, Quantity__c = 0)
        };
    }

    // ---------------- Site Details ----------------

    @IsTest
    static void shouldConfirmSiteAndUpdatePhone_WhenSavingSiteDetails() {
        useDistrict();
        OrderAllocationSaveService.SiteInput input = siteInput(siteId(), addressId(COMPLETE_ADDRESS));

        Test.startTest();
        OrderAllocationSaveService.SiteResult result = OrderAllocationController.saveSite(orderId(PQ_OPEN), input, null, null);
        Test.stopTest();

        Order_Allocation__c site = [SELECT Status__c, Confirmed_Date__c, Shipping_Address__c, Hours_of_Operation__c
            FROM Order_Allocation__c WHERE Id = :siteId()];
        Assert.isTrue(result.missingAddressDetails.isEmpty(), 'Complete address has nothing missing');
        Assert.areEqual('Confirmed', site.Status__c, 'Saved site is confirmed');
        Assert.areEqual(Date.today(), site.Confirmed_Date__c, 'Confirmed today');
        Assert.areEqual('8am-4pm', site.Hours_of_Operation__c, 'Hours come from the address');
        Assert.areEqual(NEW_PHONE, [SELECT Phone FROM Contact WHERE LastName = 'Materials'].Phone, 'Contact phone is updated');
    }

    @IsTest
    static void shouldSaveNothing_WhenAddressMissingDetails() {
        useDistrict();
        OrderAllocationSaveService.SiteInput input = siteInput(siteId(), addressId(INCOMPLETE_ADDRESS));

        Test.startTest();
        OrderAllocationSaveService.SiteResult result = OrderAllocationController.saveSite(orderId(PQ_OPEN), input, null, null);
        Test.stopTest();

        Assert.isFalse(result.missingAddressDetails.isEmpty(), 'Missing delivery details are listed');
        Assert.isNull(result.siteId, 'Nothing was saved');
        Assert.areEqual('In Progress', [SELECT Status__c FROM Order_Allocation__c WHERE Id = :siteId()].Status__c, 'Site is unchanged');
    }

    @IsTest
    static void shouldCreateSiteWithQuantities_WhenSavingNewSite() {
        useDistrict();
        OrderAllocationSaveService.SiteInput input = siteInput('oa_new_2', addressId(COMPLETE_ADDRESS));
        input.displayName = 'South Campus';
        List<OrderAllocationSaveService.QuantityInput> quantities = new List<OrderAllocationSaveService.QuantityInput>{
            quantity(lineId(BIG_LINE_QUANTITY), 'oa_new_2', 25)
        };

        Test.startTest();
        OrderAllocationSaveService.SiteResult result = OrderAllocationController.saveSite(orderId(PQ_OPEN), input, quantities, null);
        Test.stopTest();

        Order_Allocation__c site = [SELECT Status__c, Order_Allocation_Number__c,
            (SELECT Quantity__c, Blanket_Sales_Order_Product__c FROM Order_Allocation_Products__r)
            FROM Order_Allocation__c WHERE Id = :result.siteId];
        Assert.areEqual('Confirmed', site.Status__c, 'New site is created and confirmed');
        Assert.isNotNull(site.Order_Allocation_Number__c, 'New site is numbered from the request');
        Assert.areEqual(2, site.Order_Allocation_Products__r.size(), 'One quantity line per available order line');
        Assert.areEqual(25, quantityFor(site.Order_Allocation_Products__r, lineId(BIG_LINE_QUANTITY)), 'Grid quantity is kept');
    }

    @IsTest
    static void shouldRejectContact_WhenNotInUsersChoices() {
        useDistrict();
        Contact outsider = new Contact(AccountId = insertOtherAccount(), LastName = 'Outsider', Email = 'outsider@example.com');
        insert outsider;
        OrderAllocationSaveService.SiteInput input = siteInput(siteId(), addressId(COMPLETE_ADDRESS));
        input.contactId = outsider.Id;

        Test.startTest();
        String message = saveSiteError(input);
        Test.stopTest();

        Assert.isTrue(message.contains('Choose an address and ship-to contact'), 'Contacts outside the user\'s list are rejected');
    }

    // ---------------- Save draft ----------------

    @IsTest
    static void shouldSaveQuantitiesAndMarkSaved_WhenSavingDraft() {
        useDistrict();
        OrderAllocationSaveService.DraftInput draft = draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>{
            quantity(lineId(BIG_LINE_QUANTITY), siteId(), 60), quantity(lineId(SMALL_LINE_QUANTITY), siteId(), 5)
        });

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.saveDraft(draft, null);
        Test.stopTest();

        List<Order_Allocation_Product__c> lines = [SELECT Quantity__c, Blanket_Sales_Order_Product__c FROM Order_Allocation_Product__c];
        Assert.areEqual(60, quantityFor(lines, lineId(BIG_LINE_QUANTITY)), 'Changed quantity is saved');
        Assert.areEqual(5, quantityFor(lines, lineId(SMALL_LINE_QUANTITY)), 'New quantity is saved');
        Assert.areEqual('Saved', [SELECT Allocation_Status__c FROM Blanket_Sales_Orders__c WHERE Id = :orderId(PQ_OPEN)].Allocation_Status__c,
            'Order is marked Saved');
        Assert.isNotNull(detail.loadedAt, 'Reloaded detail carries a new load time');
    }

    @IsTest
    static void shouldBlockSave_WhenSomeoneElseSavedFirst() {
        useDistrict();
        update new Blanket_Sales_Orders__c(Id = orderId(PQ_OPEN), Latest_Portal_Update_Timestamp__c = Datetime.now().addMinutes(5));
        OrderAllocationSaveService.DraftInput draft = draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>());

        Test.startTest();
        String message = saveDraftError(draft);
        Test.stopTest();

        Assert.isTrue(message.contains('Someone else saved'), 'Later saves by others block this one');
    }

    @IsTest
    static void shouldCreateOpenRequest_WhenOrderNotStarted() {
        useDistrict();
        OrderAllocationSaveService.DraftInput draft = draft(PQ_NOT_STARTED, new List<OrderAllocationSaveService.QuantityInput>());
        OrderAllocationSaveService.SiteInput newSite = new OrderAllocationSaveService.SiteInput();
        newSite.id = 'oa_new_1';
        newSite.displayName = 'Site 1';
        draft.sites = new List<OrderAllocationSaveService.SiteInput>{ newSite };
        draft.quantities.add(quantity(notStartedLineId(), 'oa_new_1', 30));

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.saveDraft(draft, null);
        Test.stopTest();

        Order_Allocation_Request__c request = [SELECT Status__c FROM Order_Allocation_Request__c WHERE Blanket_Sales_Order__c = :orderId(PQ_NOT_STARTED)];
        Assert.areEqual('Open', request.Status__c, 'First save creates an Open request');
        Assert.areEqual(1, detail.sites.size(), 'The new site is saved');
        Assert.areEqual(30, detail.quantities[0].quantity, 'Its quantity is saved');
    }

    @IsTest
    static void shouldCancelSite_WhenRemoved() {
        useDistrict();
        OrderAllocationSaveService.DraftInput draft = draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>());
        draft.removedSiteIds = new List<Id>{ siteId() };

        Test.startTest();
        OrderAllocationController.saveDraft(draft, null);
        Test.stopTest();

        Assert.areEqual('Cancelled', [SELECT Status__c FROM Order_Allocation__c WHERE Id = :siteId()].Status__c, 'Removed site is cancelled');
    }

    @IsTest
    static void shouldRejectFractionalQuantity_WhenSavingDraft() {
        useDistrict();
        OrderAllocationSaveService.DraftInput draft = draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>{
            quantity(lineId(BIG_LINE_QUANTITY), siteId(), 2.5)
        });

        Test.startTest();
        String message = saveDraftError(draft);
        Test.stopTest();

        Assert.isTrue(message.contains('whole numbers'), 'Fractional quantities are rejected');
    }

    // ---------------- Submit ----------------

    @IsTest
    static void shouldSubmitAndLock_WhenEverythingReady() {
        useDistrict();
        confirmSite();
        OrderAllocationSaveService.DraftInput draft = draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>{
            quantity(lineId(BIG_LINE_QUANTITY), siteId(), 40)
        });

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(draft, null);
        Test.stopTest();

        Order_Allocation__c site = [SELECT Status__c, Lock_Allocation__c, Submitted_on_Behalf_of_Customer_By__c FROM Order_Allocation__c WHERE Id = :siteId()];
        Assert.isTrue(result.submitted, 'Submitted: ' + result.problems);
        Assert.areEqual('Submitted', [SELECT Status__c FROM Order_Allocation_Request__c].Status__c, 'Request is submitted');
        Assert.areEqual('Submitted', site.Status__c, 'Site is submitted');
        Assert.isTrue(site.Lock_Allocation__c, 'Site is locked');
        Assert.areEqual(UserInfo.getUserId(), site.Submitted_on_Behalf_of_Customer_By__c, 'Internal users submit on the customer\'s behalf');
        Assert.isFalse(result.detail.canEdit, 'Submitted order is read-only');
    }

    @IsTest
    static void shouldBlockSubmit_WhenSiteNotConfirmed() {
        useDistrict();
        OrderAllocationSaveService.DraftInput draft = draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>());

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(draft, null);
        Test.stopTest();

        Assert.isFalse(result.submitted, 'Unconfirmed sites block submit');
        Assert.isTrue(String.join(result.problems, ' ').contains(SITE_NAME), 'The unconfirmed site is named');
        Assert.areEqual('Open', [SELECT Status__c FROM Order_Allocation_Request__c].Status__c, 'Request stays Open');
    }

    @IsTest
    static void shouldBlockSubmitButKeepDraft_WhenOverAllocated() {
        useDistrict();
        confirmSite();
        OrderAllocationSaveService.DraftInput draft = draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>{
            quantity(lineId(SMALL_LINE_QUANTITY), siteId(), SMALL_LINE_QUANTITY + 5)
        });

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(draft, null);
        Test.stopTest();

        Assert.isFalse(result.submitted, 'Over-allocation blocks submit');
        Assert.isTrue(String.join(result.problems, ' ').contains('over-allocated'), 'Over-allocation is explained');
        Assert.areEqual(SMALL_LINE_QUANTITY + 5,
            quantityFor([SELECT Quantity__c, Blanket_Sales_Order_Product__c FROM Order_Allocation_Product__c], lineId(SMALL_LINE_QUANTITY)),
            'The draft is still saved');
    }

    @IsTest
    static void shouldBlockSubmit_WhenNotMaterialsContact() {
        useDistrict();
        confirmSite();
        OrderAllocationSaveService.actingContactIdOverride = [SELECT Id FROM Contact WHERE LastName = 'Teacher'].Id;

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(
            draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>()), null);
        Test.stopTest();

        Assert.isFalse(result.submitted, 'Only Materials Contacts can submit');
        Assert.isTrue(String.join(result.problems, ' ').contains('Materials Contact'), 'The rule is explained');
    }

    @IsTest
    static void shouldBlockSubmitButKeepDraft_WhenOrderOnAffiliatedAccount() {
        Id districtId = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;
        OrderAllocationDataService.accountIdOverride = insertOtherAccount();
        OrderAllocationDataService.affiliatedAccountIdsOverride = new Set<Id>{ districtId };
        confirmSite();
        OrderAllocationSaveService.actingContactIdOverride = [SELECT Id FROM Contact WHERE LastName = 'Materials'].Id;

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(
            draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>()), null);
        Test.stopTest();

        Assert.isFalse(result.submitted, 'Affiliated orders can\'t be submitted by this user');
        Assert.isTrue(result.problems.contains(OrderAllocationSaveService.AFFILIATED_SUBMIT_MESSAGE), 'The rule is explained');
        Assert.areEqual('Saved', [SELECT Allocation_Status__c FROM Blanket_Sales_Orders__c WHERE Id = :orderId(PQ_OPEN)].Allocation_Status__c,
            'The draft is still saved');
    }

    @IsTest
    static void shouldSubmit_WhenMaterialsContactOnParentAccount() {
        Id districtId = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;
        Account parent = new Account(Name = 'Parent Save District');
        insert parent;
        update new Account(Id = districtId, ParentId = parent.Id);
        OrderAllocationDataService.accountIdOverride = parent.Id;
        confirmSite();
        OrderAllocationSaveService.actingContactIdOverride = [SELECT Id FROM Contact WHERE LastName = 'Materials'].Id;

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(
            draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>{ quantity(lineId(BIG_LINE_QUANTITY), siteId(), 40) }), null);
        Test.stopTest();

        Assert.isTrue(result.submitted, 'Materials Contacts can submit orders below their account: ' + result.problems);
    }

    @IsTest
    static void shouldBlockSubmit_WhenNotMaterialsContactOnParentAccount() {
        Id districtId = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;
        Account parent = new Account(Name = 'Parent Save District');
        insert parent;
        update new Account(Id = districtId, ParentId = parent.Id);
        OrderAllocationDataService.accountIdOverride = parent.Id;
        confirmSite();
        OrderAllocationSaveService.actingContactIdOverride = [SELECT Id FROM Contact WHERE LastName = 'Teacher'].Id;

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(
            draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>()), null);
        Test.stopTest();

        Assert.isFalse(result.submitted, 'Hierarchy orders still need a Materials Contact');
        Assert.isTrue(String.join(result.problems, ' ').contains('Materials Contact'), 'The rule is explained');
    }

    @IsTest
    static void shouldRefuseSave_WhenAmplifyLockedOrder() {
        useDistrict();
        update new Blanket_Sales_Orders__c(Id = orderId(PQ_OPEN), RMA_Status__c = 'RMA in Progress');

        Test.startTest();
        String error = saveDraftError(draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>()));
        Test.stopTest();

        Assert.isTrue(error.contains('Amplify is updating this order'), 'Locked orders can\'t be saved: ' + error);
    }

    @IsTest
    static void shouldSubmitAsContact_WhenMaterialsContact() {
        useDistrict();
        confirmSite();
        Id materialsId = [SELECT Id FROM Contact WHERE LastName = 'Materials'].Id;
        OrderAllocationSaveService.actingContactIdOverride = materialsId;

        Test.startTest();
        OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(
            draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>{ quantity(lineId(BIG_LINE_QUANTITY), siteId(), 40) }), null);
        Test.stopTest();

        Assert.isTrue(result.submitted, 'Materials Contacts can submit: ' + result.problems);
        Assert.areEqual(materialsId, [SELECT Submitted_By__c FROM Order_Allocation_Request__c].Submitted_By__c, 'Submitter is recorded');
    }

    @IsTest
    static void shouldRejectChanges_WhenAlreadySubmitted() {
        useDistrict();
        update new Order_Allocation_Request__c(Id = [SELECT Id FROM Order_Allocation_Request__c].Id, Status__c = 'Submitted');

        Test.startTest();
        String message = saveDraftError(draft(PQ_OPEN, new List<OrderAllocationSaveService.QuantityInput>()));
        Test.stopTest();

        Assert.isTrue(message.contains('already been submitted'), 'Submitted orders can\'t change');
    }

    // ---------------- Helpers ----------------

    private static void useDistrict() {
        OrderAllocationDataService.accountIdOverride = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;
    }

    private static void confirmSite() {
        update new Order_Allocation__c(Id = siteId(), Status__c = 'Confirmed', Confirmed_Date__c = Date.today());
    }

    private static Id insertOtherAccount() {
        Account other = new Account(Name = 'Other Save District');
        insert other;
        return other.Id;
    }

    private static Id orderId(String pqNumber) {
        return [SELECT Id FROM Blanket_Sales_Orders__c WHERE PQ_Number__c = :pqNumber].Id;
    }

    private static Id siteId() {
        return [SELECT Id FROM Order_Allocation__c WHERE Order_Allocation_Display_Name__c = :SITE_NAME].Id;
    }

    private static Id addressId(String label) {
        return [SELECT Id FROM Shipping_Address__c WHERE Label__c = :label].Id;
    }

    private static Id lineId(Decimal quantity) {
        return [SELECT Id FROM Blanket_Sales_Order_Product__c
            WHERE Quantity__c = :quantity AND Blanket_Sales_Order__r.PQ_Number__c = :PQ_OPEN].Id;
    }

    private static Id notStartedLineId() {
        return [SELECT Id FROM Blanket_Sales_Order_Product__c WHERE Blanket_Sales_Order__r.PQ_Number__c = :PQ_NOT_STARTED].Id;
    }

    private static Decimal quantityFor(List<Order_Allocation_Product__c> lines, Id productLineId) {
        for (Order_Allocation_Product__c line : lines) {
            if (line.Blanket_Sales_Order_Product__c == productLineId) {
                return line.Quantity__c;
            }
        }
        return null;
    }

    private static OrderAllocationSaveService.SiteInput siteInput(String id, Id addressId) {
        OrderAllocationSaveService.SiteInput input = new OrderAllocationSaveService.SiteInput();
        input.id = id;
        input.displayName = SITE_NAME;
        input.addressId = addressId;
        input.contactId = [SELECT Id FROM Contact WHERE LastName = 'Materials'].Id;
        input.contactPhone = NEW_PHONE;
        input.doNotDeliverBefore = Date.today().addDays(30);
        return input;
    }

    private static OrderAllocationSaveService.QuantityInput quantity(Id productLineId, String siteId, Decimal value) {
        OrderAllocationSaveService.QuantityInput cell = new OrderAllocationSaveService.QuantityInput();
        cell.productId = productLineId;
        cell.siteId = siteId;
        cell.quantity = value;
        return cell;
    }

    private static OrderAllocationSaveService.DraftInput draft(String pqNumber, List<OrderAllocationSaveService.QuantityInput> quantities) {
        OrderAllocationSaveService.DraftInput draft = new OrderAllocationSaveService.DraftInput();
        draft.orderId = orderId(pqNumber);
        draft.sites = new List<OrderAllocationSaveService.SiteInput>();
        draft.quantities = quantities;
        draft.removedSiteIds = new List<Id>();
        draft.loadedAt = Datetime.now();
        return draft;
    }

    private static String saveSiteError(OrderAllocationSaveService.SiteInput input) {
        try {
            OrderAllocationController.saveSite(orderId(PQ_OPEN), input, null, null);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
        return null;
    }

    private static String saveDraftError(OrderAllocationSaveService.DraftInput draft) {
        try {
            OrderAllocationController.saveDraft(draft, null);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            return e.getMessage();
        }
        return null;
    }

    private static Blanket_Sales_Orders__c buildOrder(Id accountId, String pqNumber) {
        return new Blanket_Sales_Orders__c(
            Account_Name__c = accountId, PQ_Number__c = pqNumber, PO_Number__c = 'PO-1',
            Status__c = 'In Progress - Year 1', Hide_BSO_From_Customer__c = 'Visible',
            Order_End_Date__c = Date.today().addYears(1), Delivery_Service_Level__c = 'Standard'
        );
    }

    private static Blanket_Sales_Order_Product__c buildLine(Id orderId, Id productId, Decimal quantity) {
        return new Blanket_Sales_Order_Product__c(Blanket_Sales_Order__c = orderId, Product_ID__c = productId, Quantity__c = quantity);
    }
}
