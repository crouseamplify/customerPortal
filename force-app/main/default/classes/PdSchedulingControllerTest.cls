/**
 * Tests for PdSchedulingController and PdSchedulingDataService.
 *
 * PD Service Appointments need a Work Order Line Item parent whose product is in the Professional
 * Services category, and FSL_SA_Set_Territory_on_Create needs the "Inside/Small Accounts" territory
 * for Tier 3T accounts, so the setup builds that chain. The user-details flow is replaced by
 * PdSchedulingDataService.scopeAccountIdsOverride except in the flow test.
 */
@IsTest
private class PdSchedulingControllerTest {

    private static final String IN_SCOPE_ACCOUNT = 'PD Scheduling Test District';
    private static final String OTHER_ACCOUNT = 'PD Scheduling Other District';
    private static final String STRENGTHEN_PRODUCT = 'CKLA Strengthen Training (1/2 Day Remote)';
    private static final String COACH_PRODUCT = 'CKLA Coaching Session (1 Day Onsite)';
    private static final String STRENGTHEN_DESCRIPTION = 'Strengthen sessions deepen understanding.';
    private static final String FAMILY = 'CKLA';
    private static final String HALF_DAY = '1/2 day';
    private static final String FULL_DAY = '1 day';
    private static final String STRENGTHEN = 'Strengthen';
    private static final String COACH = 'Coach';
    private static final String TOPIC_KEY = FAMILY + '|' + HALF_DAY + '|' + STRENGTHEN;
    private static final String MATCHING_TOPIC = 'writing'; // The picklist's stored value is lowercase
    private static final String SITE_NAME = 'Central Office';
    private static final Date COMPLETED_ON = Date.newInstance(2026, 7, 14);
    private static final Integer DRAFT_STEP = 2;
    private static final Integer BULK_COUNT = 251;
    private static final String PD_CONTACT_TYPE = 'Professional Development Contact';
    private static final String OTHER_CONTACT_TYPE = 'Principal';

    @TestSetup
    static void setupTestData() {
        Account inScope = new Account(Name = IN_SCOPE_ACCOUNT, Tier__c = '3T');
        Account other = new Account(Name = OTHER_ACCOUNT, Tier__c = '3T');
        insert new List<Account>{ inScope, other };

        OperatingHours hours = new OperatingHours(Name = 'PD Test Hours', TimeZone = 'America/New_York');
        insert hours;
        insert new ServiceTerritory(Name = 'Inside/Small Accounts', IsActive = true, OperatingHoursId = hours.Id);

        Product2 strengthen = buildProduct(STRENGTHEN_PRODUCT, HALF_DAY, STRENGTHEN);
        strengthen.Description = STRENGTHEN_DESCRIPTION;
        Product2 coach = buildProduct(COACH_PRODUCT, FULL_DAY, COACH);
        insert new List<Product2>{ strengthen, coach };

        WorkOrderLineItem strengthenItem = insertLineItem(inScope.Id, strengthen.Id);
        WorkOrderLineItem coachItem = insertLineItem(inScope.Id, coach.Id);
        WorkOrderLineItem otherItem = insertLineItem(other.Id, coach.Id);

        ServiceAppointment completed = buildAppointment(strengthenItem, strengthen.Id, 'Completed');
        completed.Date_to_Schedule__c = COMPLETED_ON;
        ServiceAppointment draft = buildAppointment(coachItem, coach.Id, 'Draft');
        draft.Draft_Step__c = DRAFT_STEP;
        insert new List<ServiceAppointment>{
            buildAppointment(strengthenItem, strengthen.Id, 'Available to Schedule'),
            draft,
            buildAppointment(coachItem, coach.Id, 'Request Submitted'),
            buildAppointment(coachItem, coach.Id, 'Scheduled'),
            completed,
            buildAppointment(coachItem, coach.Id, 'Awaiting Customer Response'),
            buildAppointment(otherItem, coach.Id, 'Available to Schedule')
        };

        insert new List<PD_Session_Topic__c>{
            buildTopic(HALF_DAY, MATCHING_TOPIC, true),
            buildTopic(FULL_DAY, 'Other duration topic', true),
            buildTopic(HALF_DAY, 'Inactive topic', false)
        };

        insert new Shipping_Address__c(
            Account_Name__c = inScope.Id, Label__c = SITE_NAME,
            Shipping_Street_1__c = '1000 Broadway', Shipping_City__c = 'Oakland',
            Shipping_State__c = 'CA', Shipping_Zip_Postal_Code__c = '94607', Shipping_Country__c = 'United States'
        );
    }

    @IsTest
    static void shouldReturnSessionsWithPortalStatuses_WhenAccountInScope() {
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        PdSchedulingController.Dashboard dashboard = PdSchedulingController.getDashboard();
        Test.stopTest();

        Map<String, Integer> countByStatus = new Map<String, Integer>();
        for (PdSchedulingController.SessionRow session : dashboard.sessions) {
            countByStatus.put(session.status, (countByStatus.get(session.status) ?? 0) + 1);
        }
        Assert.areEqual(5, dashboard.sessions.size(), 'Awaiting Customer Response and other accounts should be left out');
        for (String status : new List<String>{ 'toSchedule', 'incomplete', 'requestSubmitted', 'scheduled', 'completed' }) {
            Assert.areEqual(1, countByStatus.get(status), 'One session should map to ' + status);
        }
    }

    @IsTest
    static void shouldMapDraftStepAndCompletedDate_WhenLoading() {
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        Map<String, PdSchedulingController.SessionRow> sessionByStatus = sessionsByStatus(PdSchedulingController.getDashboard());
        Test.stopTest();

        Assert.areEqual(DRAFT_STEP, sessionByStatus.get('incomplete').step, 'Draft should carry its saved step');
        Assert.areEqual(COMPLETED_ON, sessionByStatus.get('completed').completedDate, 'Completed should carry its date');
        Assert.isNull(sessionByStatus.get('scheduled').completedDate, 'Only completed sessions get a completed date');
    }

    @IsTest
    static void shouldMapProductDetails_WhenStrengthenSession() {
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        PdSchedulingController.SessionRow session = sessionsByStatus(PdSchedulingController.getDashboard()).get('toSchedule');
        Test.stopTest();

        Assert.areEqual(STRENGTHEN_PRODUCT, session.title, 'Title should be the delivered product name');
        Assert.areEqual(STRENGTHEN_DESCRIPTION, session.description, 'Description should come from the product');
        Assert.areEqual(HALF_DAY, session.length, 'Length should be the product session duration');
        Assert.areEqual(STRENGTHEN, session.category, 'Category should come from the product');
        Assert.areEqual(TOPIC_KEY, session.topicKey, 'Strengthen sessions should get a topic key');
    }

    @IsTest
    static void shouldLeaveTopicKeyEmpty_WhenNotStrengthen() {
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        PdSchedulingController.SessionRow session = sessionsByStatus(PdSchedulingController.getDashboard()).get('scheduled');
        Test.stopTest();

        Assert.areEqual(COACH, session.category, 'The scheduled session is a Coach session');
        Assert.isNull(session.topicKey, 'Only Strengthen sessions get a topic key');
    }

    @IsTest
    static void shouldReturnOnlyActiveMatchingTopics_WhenStrengthenSessionsExist() {
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        PdSchedulingController.Dashboard dashboard = PdSchedulingController.getDashboard();
        Test.stopTest();

        Assert.areEqual(1, dashboard.topics.size(), 'Only the active topic for the same family, duration and category should return');
        PdSchedulingController.TopicOption topic = dashboard.topics[0];
        Assert.areEqual(TOPIC_KEY, topic.key, 'Topic should carry the session topic key');
        Assert.areEqual(FAMILY, topic.program, 'Program is the customer-facing product family');
        Assert.areEqual('K-2', topic.gradeBand, 'Grade band should be mapped');
        Assert.areEqual(MATCHING_TOPIC, topic.topic, 'Topic should be the customer-facing topic');
    }

    @IsTest
    static void shouldReturnAccountAddresses_WhenLoading() {
        useScope(IN_SCOPE_ACCOUNT);
        // Addresses come from the user's own account (their contact's account).
        ShippingAddressDataService.testContact = new Contact(
            AccountId = [SELECT Id FROM Account WHERE Name = :IN_SCOPE_ACCOUNT LIMIT 1].Id
        );

        Test.startTest();
        PdSchedulingController.Dashboard dashboard = PdSchedulingController.getDashboard();
        Test.stopTest();

        Assert.areEqual(1, dashboard.addresses.size(), 'The account\'s address should return');
        Assert.areEqual(SITE_NAME, dashboard.addresses[0].name, 'Address name is the building label');
        Assert.areEqual('1000 Broadway', dashboard.addresses[0].street, 'Street should be trimmed when line 2 is blank');
    }

    @IsTest
    static void shouldReturnEmptyContact_WhenUserHasNoContact() {
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        PdSchedulingController.ContactInfo contact = PdSchedulingController.getDashboard().contact;
        Test.stopTest();

        Assert.isNull(contact.firstName, 'Internal test user has no contact to prefill');
        Assert.areEqual('', contact.role, 'Role always starts blank');
    }

    @IsTest
    static void shouldHideToScheduleSession_WhenLineItemExpired() {
        useScope(OTHER_ACCOUNT);
        Id accountId = [SELECT Id FROM Account WHERE Name = :OTHER_ACCOUNT LIMIT 1].Id;
        Id productId = [SELECT Id FROM Product2 WHERE Name = :COACH_PRODUCT LIMIT 1].Id;
        // Created already expired: expiring an existing line item runs automation that completes its appointments.
        WorkOrderLineItem expiredItem = insertLineItem(accountId, productId, 'Expired');
        insert buildAppointment(expiredItem, productId, 'Available to Schedule');

        Test.startTest();
        List<PdSchedulingController.SessionRow> sessions = PdSchedulingController.getDashboard().sessions;
        Test.stopTest();

        Assert.areEqual(1, sessions.size(), 'Only the session on the open line item should show, not the expired one');
    }

    @IsTest
    static void shouldHideDraftSession_WhenWorkOrderClosed() {
        useScope(IN_SCOPE_ACCOUNT);
        WorkOrder coachOrder = [SELECT Id FROM WorkOrder WHERE Id IN (SELECT WorkOrderId FROM WorkOrderLineItem WHERE PricebookEntry.Product2.Name = :COACH_PRODUCT AND WorkOrder.Account.Name = :IN_SCOPE_ACCOUNT) LIMIT 1];
        coachOrder.Status = 'Closed';
        update coachOrder;

        Test.startTest();
        Map<String, PdSchedulingController.SessionRow> sessionByStatus = sessionsByStatus(PdSchedulingController.getDashboard());
        Test.stopTest();

        Assert.isFalse(sessionByStatus.containsKey('incomplete'), 'A draft on a closed work order is hidden');
        Assert.isTrue(sessionByStatus.containsKey('scheduled'), 'Scheduled sessions on the same work order still show');
    }

    @IsTest
    static void shouldMapChangeRequestAndTimes_WhenChangeRequestSubmitted() {
        useScope(OTHER_ACCOUNT);
        WorkOrderLineItem otherItem = [
            SELECT Id, WorkOrderId, PricebookEntry.Product2Id FROM WorkOrderLineItem WHERE WorkOrder.Account.Name = :OTHER_ACCOUNT LIMIT 1
        ];
        Datetime startTime = Datetime.newInstanceGmt(2027, 2, 2, 14, 0, 0);
        ServiceAppointment changeRequest = buildAppointment(otherItem, otherItem.PricebookEntry.Product2Id, 'Change Request Submitted');
        changeRequest.EarliestStartTime = startTime.addDays(-30);
        changeRequest.DueDate = startTime.addDays(30);
        changeRequest.SchedStartTime = startTime;
        changeRequest.SchedEndTime = startTime.addHours(3);
        insert changeRequest;

        Test.startTest();
        PdSchedulingController.SessionRow session = sessionsByStatus(PdSchedulingController.getDashboard()).get('changeRequested');
        Test.stopTest();

        Assert.isNotNull(session, 'Change Request Submitted should map to changeRequested');
        Assert.areEqual(startTime, session.scheduledStart, 'Scheduled start should be returned');
        Assert.areEqual(startTime.addHours(3), session.scheduledEnd, 'Scheduled end should be returned');
    }

    @IsTest
    static void shouldReturnNoSessions_WhenUserHasNoAccounts() {
        PdSchedulingDataService.scopeAccountIdsOverride = new Set<Id>();

        Test.startTest();
        PdSchedulingController.Dashboard dashboard = PdSchedulingController.getDashboard();
        Test.stopTest();

        Assert.isTrue(dashboard.sessions.isEmpty(), 'No accounts means no sessions');
        Assert.isTrue(dashboard.topics.isEmpty(), 'No Strengthen sessions means no topics');
    }

    @IsTest
    static void shouldReturnEverySession_WhenAccountHasMoreThanOneBatch() {
        useScope(OTHER_ACCOUNT);
        WorkOrderLineItem otherItem = [
            SELECT Id, WorkOrderId, PricebookEntry.Product2Id FROM WorkOrderLineItem WHERE WorkOrder.Account.Name = :OTHER_ACCOUNT LIMIT 1
        ];
        List<ServiceAppointment> bulkAppointments = new List<ServiceAppointment>();
        for (Integer index = 1; index < BULK_COUNT; index++) {
            bulkAppointments.add(buildAppointment(otherItem, otherItem.PricebookEntry.Product2Id, 'Available to Schedule'));
        }
        insert bulkAppointments;

        Test.startTest();
        PdSchedulingController.Dashboard dashboard = PdSchedulingController.getDashboard();
        Test.stopTest();

        Assert.areEqual(BULK_COUNT, dashboard.sessions.size(), 'Every session on the account should return');
    }

    @IsTest
    static void shouldSkipEmptyAccountIds_WhenScopeComesFromFlow() {
        Test.startTest();
        Set<Id> accountIds = PdSchedulingDataService.getScopeAccountIds();
        Test.stopTest();

        Assert.isFalse(accountIds.contains(null), 'The flow can return an empty contact account, which should be dropped');
    }

    @IsTest
    static void shouldReturnOnlyActivePdContacts_WhenOnScopeAccount() {
        Map<String, Id> accountIds = accountIdsByName();
        insert new List<Contact>{
            buildContact('Pick', accountIds.get(IN_SCOPE_ACCOUNT), PD_CONTACT_TYPE, 'Active'),
            buildContact('Inactive', accountIds.get(IN_SCOPE_ACCOUNT), PD_CONTACT_TYPE, 'Inactive'),
            buildContact('NotPd', accountIds.get(IN_SCOPE_ACCOUNT), OTHER_CONTACT_TYPE, 'Active'),
            buildContact('OtherAccount', accountIds.get(OTHER_ACCOUNT), PD_CONTACT_TYPE, 'Active')
        };
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        List<PdSchedulingController.ContactOption> contacts = PdSchedulingController.getDashboard().contacts;
        Test.stopTest();

        Assert.areEqual(1, contacts.size(), 'Only the active PD contact on the scope account should be offered');
        Assert.areEqual('Test Pick', contacts[0].name, 'The active PD contact should be offered');
        Assert.areEqual('pick@example.com', contacts[0].email, 'Email should show read-only');
        Assert.areEqual('(555) 555-0100', contacts[0].phone, 'Phone should show read-only');
    }

    @IsTest
    static void shouldIncludeAffiliatedPdContact_WhenAffiliationIsCurrent() {
        Map<String, Id> accountIds = accountIdsByName();
        Contact current = buildContact('Current', accountIds.get(OTHER_ACCOUNT), PD_CONTACT_TYPE, 'Active');
        Contact former = buildContact('Former', accountIds.get(OTHER_ACCOUNT), PD_CONTACT_TYPE, 'Active');
        insert new List<Contact>{ current, former };
        insert new List<Affiliations__c>{
            buildAffiliation(current.Id, accountIds.get(IN_SCOPE_ACCOUNT), 'Current'),
            buildAffiliation(former.Id, accountIds.get(IN_SCOPE_ACCOUNT), 'Former')
        };
        useScope(IN_SCOPE_ACCOUNT);

        Test.startTest();
        List<PdSchedulingController.ContactOption> contacts = PdSchedulingController.getDashboard().contacts;
        Test.stopTest();

        Assert.areEqual(1, contacts.size(), 'Only the current affiliation should add a contact');
        Assert.areEqual(current.Id, contacts[0].id, 'The contact with the current affiliation should be offered');
    }

    @IsTest
    static void shouldReturnNoContacts_WhenUserHasNoAccounts() {
        Assert.isTrue(PdSchedulingDataService.getTrainingContacts(new Set<Id>()).isEmpty(), 'No accounts means no contacts');
    }

    private static void useScope(String accountName) {
        PdSchedulingDataService.scopeAccountIdsOverride = new Set<Id>{ [SELECT Id FROM Account WHERE Name = :accountName LIMIT 1].Id };
    }

    private static Map<String, Id> accountIdsByName() {
        Map<String, Id> accountIds = new Map<String, Id>();
        for (Account account : [SELECT Id, Name FROM Account WHERE Name IN (:IN_SCOPE_ACCOUNT, :OTHER_ACCOUNT)]) {
            accountIds.put(account.Name, account.Id);
        }
        return accountIds;
    }

    private static Contact buildContact(String firstName, Id accountId, String contactType, String status) {
        return new Contact(
            FirstName = 'Test', LastName = firstName, AccountId = accountId, Contact_Type__c = contactType,
            Contact_Status__c = status, Email = firstName.toLowerCase() + '@example.com', Phone = '(555) 555-0100'
        );
    }

    private static Affiliations__c buildAffiliation(Id contactId, Id accountId, String status) {
        return new Affiliations__c(
            Contact__c = contactId, Account__c = accountId, Status__c = status, Primary__c = false
        );
    }

    private static Map<String, PdSchedulingController.SessionRow> sessionsByStatus(PdSchedulingController.Dashboard dashboard) {
        Map<String, PdSchedulingController.SessionRow> sessionByStatus = new Map<String, PdSchedulingController.SessionRow>();
        for (PdSchedulingController.SessionRow session : dashboard.sessions) {
            sessionByStatus.put(session.status, session);
        }
        return sessionByStatus;
    }

    private static Product2 buildProduct(String name, String duration, String category) {
        return new Product2(
            Name = name, Family = FAMILY, IsActive = true, Product_Category__c = 'Professional Services',
            Professional_Services_Session_Duration__c = duration, Professional_Services_Session_Category__c = category
        );
    }

    /** A PD work order with one line item; a trigger creates the product's standard price book entry. */
    private static WorkOrderLineItem insertLineItem(Id accountId, Id productId) {
        return insertLineItem(accountId, productId, 'New');
    }

    /** As above, with a line item status; Expired also needs the Expiration flag (validation rule). */
    private static WorkOrderLineItem insertLineItem(Id accountId, Id productId, String status) {
        PricebookEntry entry = [SELECT Id, Pricebook2Id FROM PricebookEntry WHERE Product2Id = :productId LIMIT 1];
        WorkOrder workOrder = new WorkOrder(AccountId = accountId, Service_Type__c = 'PD', Pricebook2Id = entry.Pricebook2Id);
        insert workOrder;
        WorkOrderLineItem lineItem = new WorkOrderLineItem(WorkOrderId = workOrder.Id, PricebookEntryId = entry.Id, Quantity = 1, Status = status, Expiration__c = status == 'Expired');
        insert lineItem;
        return lineItem;
    }

    private static ServiceAppointment buildAppointment(WorkOrderLineItem lineItem, Id productId, String customerStatus) {
        return new ServiceAppointment(
            ParentRecordId = lineItem.Id, Work_Order__c = lineItem.WorkOrderId, Service_Type__c = 'PD',
            Customer_Status__c = customerStatus, Training_Product_Delivered__c = productId
        );
    }

    private static PD_Session_Topic__c buildTopic(String duration, String topic, Boolean active) {
        return new PD_Session_Topic__c(
            Active__c = active, Customer_Facing__c = true, Family__c = FAMILY, Duration__c = duration,
            Category__c = STRENGTHEN, Grade_Band__c = 'K-2', Customer_Facing_Product_Family__c = FAMILY,
            Customer_Facing_Topic__c = topic
        );
    }
}
