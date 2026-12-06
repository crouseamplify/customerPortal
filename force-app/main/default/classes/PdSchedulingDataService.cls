/**
 * Data access for PdSchedulingController.
 *
 * Runs without sharing and in system mode on purpose, matching the PD portal flows
 * (PD_Request_New_Customer_Portal_Input, PD_Request_Customer_Portal_Change_Request and
 * PD_Requests_Show_Completed_Service_Appointments, all System Mode Without Sharing). Portal users
 * can't read Service Appointments, Work Orders or PD Session Topics directly, and permissions can't
 * be widened because of how Affiliation-based sharing works. Every query is limited to the flows'
 * scope instead: the accounts returned by CALM_Portal_Get_User_Details (the user's contact account,
 * its child accounts and current affiliations). Only PdSchedulingController should call this class.
 */
public without sharing class PdSchedulingDataService {

    private static final String USER_DETAILS_FLOW = 'CALM_Portal_Get_User_Details';
    private static final String ACCOUNT_IDS_OUTPUT = 'OUTPUT_Account_Ids';
    private static final String SERVICE_TYPE_PD = 'PD';
    private static final Integer MAX_SESSIONS = 500;
    private static final Integer MAX_TOPICS = 2000;
    private static final Integer MAX_CONTACTS = 1000;
    private static final String CONTACT_STATUS_ACTIVE = 'Active';
    private static final String AFFILIATION_STATUS_CURRENT = 'Current';
    /** Work order and line item statuses that end scheduling, as in PD_Request_New_Customer_Portal_Input. */
    private static final Set<String> ENDED_STATUSES = new Set<String>{ 'Expired', 'Closed' };

    /** Accounts injected by tests instead of running the user-details flow. */
    @TestVisible
    private static Set<Id> scopeAccountIdsOverride;

    /**
     * Accounts the running user may see PD sessions for, from the same subflow the PD portal flows use.
     * @return Account Ids; empty when the user has none
     */
    public static Set<Id> getScopeAccountIds() {
        if (scopeAccountIdsOverride != null) {
            return scopeAccountIdsOverride;
        }
        Flow.Interview interview = Flow.Interview.createInterview(USER_DETAILS_FLOW, new Map<String, Object>());
        interview.start();
        Set<Id> accountIds = new Set<Id>();
        List<Object> values = (List<Object>) interview.getVariableValue(ACCOUNT_IDS_OUTPUT);
        for (Object value : values ?? new List<Object>()) {
            // The flow adds the contact account even when it's empty, so the list can hold a null.
            if (value != null) {
                accountIds.add(Id.valueOf(String.valueOf(value)));
            }
        }
        return accountIds;
    }

    /**
     * PD Service Appointments on the given accounts with one of the given portal statuses.
     * @param accountIds Accounts in the user's scope
     * @param customerStatuses Customer_Status__c values to include
     * @return Appointments with their delivered product, ordered by product name
     */
    public static List<ServiceAppointment> getSessions(Set<Id> accountIds, Set<String> customerStatuses) {
        if (accountIds == null || accountIds.isEmpty() || customerStatuses == null || customerStatuses.isEmpty()) {
            return new List<ServiceAppointment>();
        }
        return [
            SELECT Id, ParentRecordId, Customer_Status__c, Draft_Step__c, Training_Product_Delivered_Name__c,
                Professional_Services_Session_Category__c, Product_Family__c, PO_Number__c, PQ_Number__c,
                Date_to_Schedule__c, SchedStartTime, SchedEndTime, Training_Product_Delivered__c,
                Training_Product_Delivered__r.Description,
                Training_Product_Delivered__r.Family,
                Training_Product_Delivered__r.Professional_Services_Session_Duration__c
            FROM ServiceAppointment
            WHERE AccountId IN :accountIds
                AND Service_Type__c = :SERVICE_TYPE_PD
                AND Customer_Status__c IN :customerStatuses
            WITH SYSTEM_MODE
            ORDER BY Training_Product_Delivered_Name__c NULLS LAST, Id
            LIMIT :MAX_SESSIONS
        ];
    }

    /**
     * The given line items that can still be scheduled: neither the line item nor its work order is
     * Expired or Closed.
     * @param lineItemIds Work Order Line Item Ids (Service Appointment parents)
     * @return The open line item Ids
     */
    public static Set<Id> getOpenLineItemIds(Set<Id> lineItemIds) {
        if (lineItemIds == null || lineItemIds.isEmpty()) {
            return new Set<Id>();
        }
        return new Map<Id, WorkOrderLineItem>([
            SELECT Id
            FROM WorkOrderLineItem
            WHERE Id IN :lineItemIds
                AND Status NOT IN :ENDED_STATUSES
                AND WorkOrder.Status NOT IN :ENDED_STATUSES
            WITH SYSTEM_MODE
        ]).keySet();
    }

    /**
     * Active customer-facing topics for the given product families, durations and categories, the same
     * records SessionTopicControllerLWR offers. The caller matches each topic to its exact combination.
     * @param families Product2.Family values
     * @param durations Product2.Professional_Services_Session_Duration__c values
     * @param categories Product2.Professional_Services_Session_Category__c values
     * @return Topics ordered by program, grade band and topic
     */
    public static List<PD_Session_Topic__c> getTopics(Set<String> families, Set<String> durations, Set<String> categories) {
        if (families == null || families.isEmpty()) {
            return new List<PD_Session_Topic__c>();
        }
        return [
            SELECT Id, Family__c, Duration__c, Category__c, Grade_Band__c,
                Customer_Facing_Product_Family__c, Customer_Facing_Topic__c
            FROM PD_Session_Topic__c
            WHERE Active__c = true
                AND Customer_Facing__c = true
                AND Family__c IN :families
                AND Duration__c IN :durations
                AND Category__c IN :categories
            WITH SYSTEM_MODE
            ORDER BY Customer_Facing_Product_Family__c, Grade_Band__c, Customer_Facing_Topic__c
            LIMIT :MAX_TOPICS
        ];
    }

    /**
     * Active Professional Development contacts the user can pick as a training contact: contacts on the
     * scope accounts or with a current (non-primary) affiliation to them, whose Contact Type includes
     * Professional Development Contact.
     * @param accountIds Accounts in the user's scope
     * @return Contacts ordered by last and first name
     */
    public static List<Contact> getTrainingContacts(Set<Id> accountIds) {
        if (accountIds == null || accountIds.isEmpty()) {
            return new List<Contact>();
        }
        Set<Id> affiliatedContactIds = new Set<Id>();
        for (Affiliations__c affiliation : [
            SELECT Contact__c
            FROM Affiliations__c
            WHERE Account__c IN :accountIds
                AND Status__c = :AFFILIATION_STATUS_CURRENT
                AND Primary__c = false
            WITH SYSTEM_MODE
            LIMIT :MAX_CONTACTS
        ]) {
            affiliatedContactIds.add(affiliation.Contact__c);
        }
        return [
            SELECT Id, Name, Title, Email, Phone
            FROM Contact
            WHERE Contact_Status__c = :CONTACT_STATUS_ACTIVE
                AND Contact_Type__c INCLUDES ('Professional Development Contact')
                AND (AccountId IN :accountIds OR Id IN :affiliatedContactIds)
            WITH SYSTEM_MODE
            ORDER BY LastName, FirstName, Id
            LIMIT :MAX_CONTACTS
        ];
    }

    /**
     * The running user's contact, used to prefill the training contact.
     * @return The contact, or null for users without one
     */
    public static Contact getUserContact() {
        List<User> users = [
            SELECT Contact.Id, Contact.FirstName, Contact.LastName, Contact.Email, Contact.Phone
            FROM User
            WHERE Id = :UserInfo.getUserId()
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return users.isEmpty() ? null : users[0].Contact;
    }
}
