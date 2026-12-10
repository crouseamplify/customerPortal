/**
 * Tests for OrderAllocationController and OrderAllocationDataService.
 * Test data is built by private helpers: the org already has several TestDataFactory classes
 * (some managed), so a new one would collide. The portal user's account is stood in for with
 * OrderAllocationDataService.accountIdOverride.
 */
@IsTest
private class OrderAllocationControllerTest {

    private static final String DISTRICT = 'Allocation Test District';
    private static final String OTHER_DISTRICT = 'Other Test District';
    private static final String PQ_OPEN = 'PQ OPEN';
    private static final String PQ_PROCESSING = 'PQ PROCESSING';
    private static final String PQ_NOT_STARTED = 'PQ NOT STARTED';
    private static final String PQ_HIDDEN = 'PQ HIDDEN';
    private static final String PQ_CLOSED = 'PQ CLOSED';
    private static final String PQ_OTHER_ACCOUNT = 'PQ OTHER ACCOUNT';
    private static final String PQ_CHILD = 'PQ CHILD';
    private static final String PQ_GRANDCHILD = 'PQ GRANDCHILD';
    private static final String SITE_IN_PROGRESS = 'Lower Campus';
    private static final String SITE_CANCELLED = 'Closed Campus';
    private static final String PRODUCT_ALLOCATED = 'Grade K Student Edition';
    private static final String PRODUCT_USED_UP = 'Grade K Teacher Edition';
    private static final Decimal ALLOCATED_QUANTITY = 40;
    private static final Integer BULK_LINE_COUNT = 251;

    @TestSetup
    static void setupTestData() {
        Account district = new Account(Name = DISTRICT);
        Account otherDistrict = new Account(Name = OTHER_DISTRICT);
        insert new List<Account>{ district, otherDistrict };

        Contact shipTo = new Contact(AccountId = district.Id, LastName = 'Receiver', Email = 'receiver@example.com', Phone = '(510) 555-0100');
        Contact noEmail = new Contact(AccountId = district.Id, LastName = 'No Email');
        Contact affiliated = new Contact(AccountId = otherDistrict.Id, LastName = 'Affiliated', Email = 'affiliated@example.com');
        Contact outsider = new Contact(AccountId = otherDistrict.Id, LastName = 'Outsider', Email = 'outsider@example.com', Phone = '(510) 555-0199');
        insert new List<Contact>{ shipTo, noEmail, affiliated, outsider };
        insert new Affiliations__c(Account__c = district.Id, Contact__c = affiliated.Id, Status__c = 'Current', Primary__c = false);

        Blanket_Sales_Orders__c openOrder = buildOrder(district.Id, PQ_OPEN);
        Blanket_Sales_Orders__c processingOrder = buildOrder(district.Id, PQ_PROCESSING);
        Blanket_Sales_Orders__c notStartedOrder = buildOrder(district.Id, PQ_NOT_STARTED);
        Blanket_Sales_Orders__c hiddenOrder = buildOrder(district.Id, PQ_HIDDEN);
        hiddenOrder.Hide_BSO_From_Customer__c = 'Hidden';
        Blanket_Sales_Orders__c closedOrder = buildOrder(district.Id, PQ_CLOSED);
        closedOrder.Status__c = 'Closed';
        Blanket_Sales_Orders__c otherOrder = buildOrder(otherDistrict.Id, PQ_OTHER_ACCOUNT);
        insert new List<Blanket_Sales_Orders__c>{ openOrder, processingOrder, notStartedOrder, hiddenOrder, closedOrder, otherOrder };

        Order_Allocation_Request__c openRequest = new Order_Allocation_Request__c(Blanket_Sales_Order__c = openOrder.Id, Status__c = 'Open');
        Order_Allocation_Request__c syncedRequest = new Order_Allocation_Request__c(Blanket_Sales_Order__c = processingOrder.Id, Status__c = 'Sync Completed');
        insert new List<Order_Allocation_Request__c>{ openRequest, syncedRequest };

        Product2 studentEdition = new Product2(Name = PRODUCT_ALLOCATED, Family = 'CKLA', IsActive = true);
        Product2 teacherEdition = new Product2(Name = PRODUCT_USED_UP, Family = 'CKLA', IsActive = true);
        insert new List<Product2>{ studentEdition, teacherEdition };
        Blanket_Sales_Order_Product__c allocatedLine = buildLine(openOrder.Id, studentEdition.Id, 100);
        Blanket_Sales_Order_Product__c usedUpLine = buildLine(openOrder.Id, teacherEdition.Id, 10);
        usedUpLine.Remaining_Quantity__c = 0;
        insert new List<Blanket_Sales_Order_Product__c>{ allocatedLine, usedUpLine };

        Shipping_Address__c address = new Shipping_Address__c(
            Account_Name__c = district.Id, Label__c = 'Main Office', Shipping_Street_1__c = '1000 Broadway',
            Shipping_City__c = 'Oakland', Shipping_State__c = 'CA', Shipping_Zip_Postal_Code__c = '94607',
            Shipping_Country__c = 'United States'
        );
        insert address;

        Order_Allocation__c inProgressSite = new Order_Allocation__c(
            Order_Allocation_Request__c = openRequest.Id, Related_Blanket_Sales_Order__c = openOrder.Id,
            Order_Allocation_Display_Name__c = SITE_IN_PROGRESS, Status__c = 'In Progress',
            Shipping_Address__c = address.Id, Ship_To_Contact__c = outsider.Id, Delivery_Service_Level_Type__c = 'Premium'
        );
        Order_Allocation__c cancelledSite = new Order_Allocation__c(
            Order_Allocation_Request__c = openRequest.Id, Related_Blanket_Sales_Order__c = openOrder.Id,
            Order_Allocation_Display_Name__c = SITE_CANCELLED, Status__c = 'Cancelled'
        );
        Order_Allocation__c syncedSite = new Order_Allocation__c(
            Order_Allocation_Request__c = syncedRequest.Id, Related_Blanket_Sales_Order__c = processingOrder.Id,
            Status__c = 'Sync Completed', Lock_Allocation__c = true
        );
        insert new List<Order_Allocation__c>{ inProgressSite, cancelledSite, syncedSite };
        insert new Order_Allocation_Product__c(
            Order_Allocation__c = inProgressSite.Id, Blanket_Sales_Order_Product__c = allocatedLine.Id,
            Product_ID__c = studentEdition.Id, Quantity__c = ALLOCATED_QUANTITY
        );
    }

    @IsTest
    static void shouldListOnlyVisibleOrdersOnUsersAccount_WhenLoadingOrders() {
        useDistrictAccount();

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        Map<String, String> statusByPq = new Map<String, String>();
        for (OrderAllocationController.OrderSummary order : orders) {
            statusByPq.put(order.pqNumber, order.allocationStatus);
        }
        Assert.areEqual(
            new Set<String>{ PQ_OPEN, PQ_PROCESSING, PQ_NOT_STARTED, PQ_HIDDEN }, statusByPq.keySet(),
            'Closed and other-account orders are left out; hidden orders are listed as locked'
        );
        Assert.areEqual('Open', statusByPq.get(PQ_OPEN), 'Open request shows as Open');
    }

    @IsTest
    static void shouldListOnlySelectedOrganizationOrders_WhenUserHasAffiliation() {
        useAffiliatedContact();
        Id districtId = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;

        Test.startTest();
        List<ShippingAddressController.AccountOption> options = OrderAllocationController.getAccountOptions(null);
        List<OrderAllocationController.OrderSummary> ownOrders = OrderAllocationController.getOrders(null, null);
        List<OrderAllocationController.OrderSummary> affiliatedOrders = OrderAllocationController.getOrders(districtId, null);
        Test.stopTest();

        Assert.areEqual(2, options.size(), 'The contact\'s own account and the affiliated account');
        Assert.isTrue(options[0].isDefault, 'The contact\'s own account comes first and is the default');
        Assert.areEqual(1, ownOrders.size(), 'The default shows only the own account\'s orders');
        findOrder(ownOrders, PQ_OTHER_ACCOUNT);
        Assert.areEqual(4, affiliatedOrders.size(), 'Picking the affiliated account shows only its listed orders');
    }

    @IsTest
    static void shouldShowAccountSitesAndLastUpdated_WhenLoadingOrders() {
        useDistrictAccount();
        Datetime updatedAt = Datetime.now();
        update new Blanket_Sales_Orders__c(Id = orderId(PQ_OPEN), Latest_Portal_Update_Timestamp__c = updatedAt);
        Blanket_Sales_Orders__c saved = [
            SELECT Account_Name_Text__c,
                (SELECT Total_Order_Allocations__c FROM Order_Allocation_Requests__r)
            FROM Blanket_Sales_Orders__c WHERE Id = :orderId(PQ_OPEN)
        ];

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        OrderAllocationController.OrderSummary order = findOrder(orders, PQ_OPEN);
        Assert.areEqual(saved.Account_Name_Text__c, order.accountName, 'Account name from the order');
        Assert.areEqual(saved.Order_Allocation_Requests__r[0].Total_Order_Allocations__c?.intValue() ?? 0, order.siteCount,
            'Site count from the latest request');
        Assert.areEqual(updatedAt, order.lastUpdated, 'Last portal update');
        Assert.areEqual(0, findOrder(orders, PQ_NOT_STARTED).siteCount, 'No request means no sites');
    }

    @IsTest
    static void shouldThrow_WhenOrganizationIsNotTheUsers() {
        useAffiliatedContact();
        Account unrelated = new Account(Name = 'Unrelated Allocation District');
        insert unrelated;

        Test.startTest();
        try {
            OrderAllocationController.getOrders(unrelated.Id, null);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('couldn’t load your orders'), 'User-friendly message');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldNotListChildAccountOrders_WhenAccountHasChildren() {
        useDistrictAccount();
        Id districtId = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;
        Account school = new Account(Name = 'Child School', ParentId = districtId);
        insert school;
        Account classroom = new Account(Name = 'Grandchild Program', ParentId = school.Id);
        insert classroom;
        insert new List<Blanket_Sales_Orders__c>{ buildOrder(school.Id, PQ_CHILD), buildOrder(classroom.Id, PQ_GRANDCHILD) };

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        Assert.areEqual(4, orders.size(), 'Only the selected organization\'s own orders, not accounts below it');
    }

    @IsTest
    static void shouldNotListParentOrders_WhenUserIsOnChildAccount() {
        Id districtId = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;
        Account school = new Account(Name = 'Child School', ParentId = districtId);
        insert school;
        OrderAllocationDataService.accountIdOverride = school.Id;

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        Assert.isTrue(orders.isEmpty(), 'Parent account orders aren\'t included');
    }

    @IsTest
    static void shouldLockWithAdjustmentReason_WhenHiddenFromCustomer() {
        useDistrictAccount();

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        Assert.areEqual('Adjustment in progress', findOrder(orders, PQ_HIDDEN).lockReason, 'Hidden orders show as locked');
        Assert.isNull(findOrder(orders, PQ_OPEN).lockReason, 'Other orders aren\'t locked');
    }

    @IsTest
    static void shouldLockWithReturnReasonAndReadOnlyGrid_WhenRmaInProgress() {
        useDistrictAccount();
        update new Blanket_Sales_Orders__c(Id = orderId(PQ_OPEN), RMA_Status__c = 'RMA in Progress');

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_OPEN), null, null);
        Test.stopTest();

        Assert.areEqual('Return in progress', detail.order.lockReason, 'RMA in progress shows as a return');
        Assert.isFalse(detail.canEdit, 'Locked orders are read-only even while the request is Open');
    }

    @IsTest
    static void shouldShowProcessing_WhenRequestIsSynced() {
        useDistrictAccount();

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        Assert.areEqual('Processing', findOrder(orders, PQ_PROCESSING).allocationStatus, 'Raw sync status is hidden');
    }

    @IsTest
    static void shouldShowNotStarted_WhenOrderHasNoRequest() {
        useDistrictAccount();

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        Assert.areEqual('Not started', findOrder(orders, PQ_NOT_STARTED).allocationStatus, 'No request yet');
    }

    @IsTest
    static void shouldHaveNoOrganizations_WhenUserHasNoContact() {
        Test.startTest();
        List<ShippingAddressController.AccountOption> options = OrderAllocationController.getAccountOptions(null);
        Test.stopTest();

        Assert.isTrue(options.isEmpty(), 'Internal users without a contact have no organizations to pick');
    }

    @IsTest
    static void shouldAddBackSavedQuantity_WhenCalculatingAvailable() {
        useDistrictAccount();
        Blanket_Sales_Order_Product__c line = [
            SELECT Id, Available_Quantity_Calculated__c FROM Blanket_Sales_Order_Product__c WHERE Product_ID__r.Name = :PRODUCT_ALLOCATED
        ];

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_OPEN), null, null);
        Test.stopTest();

        Assert.areEqual(1, detail.products.size(), 'Lines with nothing remaining are left out');
        Assert.areEqual(
            (line.Available_Quantity_Calculated__c ?? 0) + ALLOCATED_QUANTITY, detail.products[0].available,
            'Available includes what this request already holds'
        );
        Assert.areEqual(1, detail.quantities.size(), 'One saved quantity');
        Assert.areEqual(ALLOCATED_QUANTITY, detail.quantities[0].quantity, 'Saved quantity is returned');
        Assert.areEqual(line.Id, detail.quantities[0].productId, 'Quantity is keyed by order line');
    }

    @IsTest
    static void shouldReturnEditableSitesWithoutCancelled_WhenRequestOpen() {
        useDistrictAccount();

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_OPEN), null, null);
        Test.stopTest();

        Assert.isTrue(detail.canEdit, 'Open request is editable');
        Assert.areEqual(1, detail.sites.size(), 'Cancelled sites are left out');
        OrderAllocationController.SiteColumn site = detail.sites[0];
        Assert.areEqual(SITE_IN_PROGRESS, site.displayName, 'Display name is used');
        Assert.isTrue(site.configured, 'Site with an address is configured');
        Assert.areEqual('Main Office — 1000 Broadway, Oakland, CA 94607', site.addressLabel, 'Address is formatted');
        Assert.areEqual('(510) 555-0199', site.contactPhone, 'Phone comes from the ship-to contact');
    }

    @IsTest
    static void shouldListShipToContactsWithEmail_IncludingAffiliatedAndCurrent() {
        useDistrictAccount();

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_OPEN), null, null);
        Test.stopTest();

        Set<String> names = new Set<String>();
        for (OrderAllocationController.Option option : detail.contacts) {
            names.add(option.label);
        }
        Assert.areEqual(
            new Set<String>{ 'Receiver', 'Affiliated', 'Outsider' }, names,
            'Account and affiliated contacts with an email, plus the site\'s current contact'
        );
    }

    @IsTest
    static void shouldBeReadOnlyWithProcessingSites_WhenRequestSynced() {
        useDistrictAccount();

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_PROCESSING), null, null);
        Test.stopTest();

        Assert.isFalse(detail.canEdit, 'Synced request is read-only');
        Assert.areEqual('Processing', detail.sites[0].status, 'Raw sync status is hidden');
        Assert.isFalse(detail.sites[0].editable, 'Locked site is not editable');
    }

    @IsTest
    static void shouldReturnEditableEmptyGrid_WhenOrderHasNoRequest() {
        useDistrictAccount();

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_NOT_STARTED), null, null);
        Test.stopTest();

        Assert.isTrue(detail.canEdit, 'Not started orders are editable; the first save creates the request');
        Assert.isTrue(detail.sites.isEmpty(), 'No sites without a request');
    }

    @IsTest
    static void shouldThrow_WhenOrderIsOnAnotherAccount() {
        useDistrictAccount();
        Id otherOrderId = orderId(PQ_OTHER_ACCOUNT);

        Test.startTest();
        try {
            OrderAllocationController.getOrderDetail(otherOrderId, null, null);
            Assert.fail('Expected AuraHandledException');
        } catch (AuraHandledException e) {
            Assert.isTrue(e.getMessage().contains('couldn’t load this order'), 'User-friendly message');
        }
        Test.stopTest();
    }

    @IsTest
    static void shouldReturnEveryLine_WhenOrderHasManyLines() {
        useDistrictAccount();
        Id openOrderId = orderId(PQ_OPEN);
        Id productId = [SELECT Id FROM Product2 WHERE Name = :PRODUCT_ALLOCATED].Id;
        List<Blanket_Sales_Order_Product__c> lines = new List<Blanket_Sales_Order_Product__c>();
        for (Integer i = 0; i < BULK_LINE_COUNT; i++) {
            lines.add(buildLine(openOrderId, productId, 5));
        }
        insert lines;

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(openOrderId, null, null);
        Test.stopTest();

        Assert.areEqual(BULK_LINE_COUNT + 1, detail.products.size(), 'All open lines are returned');
    }

    @IsTest
    static void shouldAllocateEverything_WhenSingleYearOrder() {
        useDistrictAccount();

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_OPEN), null, null);
        Test.stopTest();

        Assert.areEqual(1, detail.yearsRemaining, 'Single-year orders have one year left');
    }

    @IsTest
    static void shouldCountYearsLeft_WhenMultiYearOrderInSecondYear() {
        useDistrictAccount();
        Integer thisYear = Date.today().year();
        // Started last year, ends in two years: 3 years in total, now in year 2, so 2 years left.
        update new Blanket_Sales_Orders__c(
            Id = orderId(PQ_OPEN), Multi_Year__c = true,
            Order_Start_Date__c = Date.newInstance(thisYear - 1, 7, 1), Order_End_Date__c = Date.newInstance(thisYear + 2, 6, 30)
        );

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_OPEN), null, null);
        Test.stopTest();

        Assert.areEqual(2, detail.yearsRemaining, 'Years left include the current year');
    }

    @IsTest
    static void shouldUseTestUser_WhenInternalUserInSandbox() {
        PortalTestUser.isSandboxOverride = true;
        Id testUserId = createStandardUser().Id;

        Test.startTest();
        Id scopeUserId = OrderAllocationDataService.getScopeUserId(testUserId);
        Test.stopTest();

        Assert.areEqual(testUserId, scopeUserId, 'Internal users in a sandbox can view as the test user');
    }

    @IsTest
    static void shouldIgnoreTestUser_WhenNotSandbox() {
        PortalTestUser.isSandboxOverride = false;
        Id testUserId = createStandardUser().Id;

        Test.startTest();
        Id scopeUserId = OrderAllocationDataService.getScopeUserId(testUserId);
        Test.stopTest();

        Assert.areEqual(UserInfo.getUserId(), scopeUserId, 'Production always uses the running user');
    }

    @IsTest
    static void shouldListAccountAddresses_WhenLoadingDetail() {
        useDistrictAccount();

        Test.startTest();
        OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId(PQ_OPEN), null, null);
        Test.stopTest();

        Assert.areEqual(1, detail.shippingAddresses.size(), 'The account\'s active address');
        Assert.areEqual('Main Office — 1000 Broadway, Oakland, CA 94607', detail.shippingAddresses[0].label, 'Address is formatted');
    }

    @IsTest
    static void shouldRankByLowestGrade_WhenProductHasGrades() {
        Assert.areEqual(0, OrderAllocationController.gradeRank('3;K;1'), 'Lowest grade wins; K is 0');
        Assert.areEqual(-1, OrderAllocationController.gradeRank('Pre K;K'), 'Pre K comes before K');
        Assert.areEqual(12, OrderAllocationController.gradeRank('12'), 'Numbered grades rank by number');
    }

    @IsTest
    static void shouldHaveNoGradeRank_WhenProductHasNoGrade() {
        Assert.isNull(OrderAllocationController.gradeRank(null), 'No grade level');
        Assert.isNull(OrderAllocationController.gradeRank('Adult'), 'Values that aren\'t grades are ignored');
    }

    @IsTest
    static void shouldBeShipped_WhenSubmittedRequestHasShipmentLink() {
        Assert.isTrue(OrderAllocationController.isShipped('Sync Completed', 'link', '0426179559435853110605'),
            'A submitted request with a shipment link has shipped');
    }

    @IsTest
    static void shouldNotBeShipped_WhenRequestOpen() {
        Assert.isFalse(OrderAllocationController.isShipped('Open', 'link', '0426179559435853110605'),
            'Open requests are still being allocated');
    }

    @IsTest
    static void shouldNotBeShipped_WhenNoShipmentLink() {
        Assert.isFalse(OrderAllocationController.isShipped('Submitted', '', '0426179559435853110605'),
            'No shipment link (not Closed Won, or Depo) means not shipped');
    }

    @IsTest
    static void shouldNotBeShipped_WhenNoRequest() {
        Assert.isFalse(OrderAllocationController.isShipped(null, 'link', '0426179559435853110605'),
            'Orders without a request are not started');
    }

    @IsTest
    static void shouldListFullyShippedOrders_WhenLoadingOrders() {
        useDistrictAccount();
        update new Blanket_Sales_Orders__c(Id = orderId(PQ_PROCESSING), Status__c = 'Fully Shipped');

        Test.startTest();
        List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
        Test.stopTest();

        findOrder(orders, PQ_PROCESSING);
    }

    private static User createStandardUser() {
        Profile standardProfile = [SELECT Id FROM Profile WHERE Name = 'Standard User' LIMIT 1];
        String unique = String.valueOf(Crypto.getRandomInteger()).replace('-', '');
        User testUser = new User(
            ProfileId = standardProfile.Id, LastName = 'Allocation Test', Alias = 'oamtst',
            Email = 'allocation.test@example.com', Username = 'allocation.test' + unique + '@example.com',
            TimeZoneSidKey = 'America/New_York', LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
        insert testUser;
        return testUser;
    }

    @IsTest
    static void shouldReturnConfiguredUrlOrNull_WhenGettingShippingAddressesUrl() {
        CALM_Automation_Defaults__mdt defaults = CALM_Automation_Defaults__mdt.getInstance('Automation_Default');

        Test.startTest();
        String url = OrderAllocationController.getShippingAddressesUrl();
        Test.stopTest();

        Assert.areEqual(String.isBlank(defaults?.Portal_Shipping_Addresses_URL__c) ? null : defaults.Portal_Shipping_Addresses_URL__c.trim(),
            url, 'The configured URL, or null to fall back to the site page');
    }

    /** Runs as the 'Affiliated' contact: own account Other District, affiliated to District. */
    private static void useAffiliatedContact() {
        ShippingAddressDataService.testContact = [SELECT Id, AccountId, Account.Name FROM Contact WHERE LastName = 'Affiliated'];
    }

    private static void useDistrictAccount() {
        OrderAllocationDataService.accountIdOverride = [SELECT Id FROM Account WHERE Name = :DISTRICT].Id;
    }

    private static Id orderId(String pqNumber) {
        return [SELECT Id FROM Blanket_Sales_Orders__c WHERE PQ_Number__c = :pqNumber].Id;
    }

    private static OrderAllocationController.OrderSummary findOrder(List<OrderAllocationController.OrderSummary> orders, String pqNumber) {
        for (OrderAllocationController.OrderSummary order : orders) {
            if (order.pqNumber == pqNumber) {
                return order;
            }
        }
        Assert.fail('Order not found: ' + pqNumber);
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
        return new Blanket_Sales_Order_Product__c(
            Blanket_Sales_Order__c = orderId, Product_ID__c = productId, Quantity__c = quantity
        );
    }
}
