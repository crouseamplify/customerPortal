/**
 * Queries for the Order Allocation Manager (c/orderAllocationManager). Runs in system mode, like the
 * portal flows it replaces, so every query is limited to the running user's contact account. Only
 * OrderAllocationController should call this class.
 *
 * Order rules match CALM_Portal_Blanket_Sales_Order_Show_BSO_Details, minus the Primary Contact match
 * (being retired). Product, site and contact rules match CALM_Edit_Order_Allocations and
 * CALM_Portal_Order_Allocation_Modal.
 */
public without sharing class OrderAllocationDataService {

    private static final String AFFILIATION_STATUS_CURRENT = 'Current';
    private static final String REQUEST_STATUS_CANCELLED = 'Cancelled';
    private static final String SITE_STATUS_CANCELLED = 'Cancelled';
    private static final String VISIBILITY_HIDDEN = 'Hidden';
    private static final Set<String> HIDDEN_ORDER_STATUSES = new Set<String>{ 'Closed', 'Cancelled' };
    private static final Set<String> HIDDEN_SYNC_STATUSES = new Set<String>{
        'Error - Product ID', 'Error - Account Name', 'Error - Account & Product'
    };
    private static final String HIDDEN_OPPORTUNITY_TYPE = 'Depo';
    private static final String HIDDEN_OPPORTUNITY_RECORD_TYPE = 'Sample Order Form';
    private static final String HIDDEN_RMA_STATUS = 'RMA in Progress';
    private static final Integer MAX_ORDERS = 500;
    private static final Integer MAX_ROWS = 2000;

    /** Lets tests stand in for a portal user's contact account. */
    @TestVisible
    private static Id accountIdOverride;

    /**
     * The user whose orders to show (see PortalTestUser; testing only).
     * @param testUserId Test User ID from the component properties, or blank
     * @return User Id
     */
    public static Id getScopeUserId(String testUserId) {
        return PortalTestUser.resolve(testUserId);
    }

    /**
     * The user's contact account, or null for users without a contact.
     * @param userId User from getScopeUserId
     * @return Account Id or null
     */
    public static Id getAccountId(Id userId) {
        if (accountIdOverride != null) {
            return accountIdOverride;
        }
        List<User> users = [SELECT Contact.AccountId FROM User WHERE Id = :userId WITH SYSTEM_MODE LIMIT 1];
        return users.isEmpty() ? null : users[0].Contact?.AccountId;
    }

    /**
     * Orders the user can allocate, each with its latest request that isn't cancelled.
     * @param accountId The user's contact account
     * @return Orders, most recent end date first
     */
    public static List<Blanket_Sales_Orders__c> getOrders(Id accountId) {
        if (accountId == null) {
            return new List<Blanket_Sales_Orders__c>();
        }
        return [
            SELECT Id, PQ_Number__c, PO_Number__c, Customer_Quote_Number__c, Program__c, Order_End_Date__c,
                Delivery_Service_Level__c, Multi_Year__c, Total_Number_of_Years__c, Current_Year__c,
                Shipment_Status__c, Opportunity_Name__r.Customer_Portal_Quote_Token__c,
                (SELECT Id, Status__c FROM Order_Allocation_Requests__r
                    WHERE Status__c != :REQUEST_STATUS_CANCELLED ORDER BY CreatedDate DESC, Id DESC LIMIT 1)
            FROM Blanket_Sales_Orders__c
            WHERE Account_Name__c = :accountId
                AND Status__c NOT IN :HIDDEN_ORDER_STATUSES
                AND Sync_Status__c NOT IN :HIDDEN_SYNC_STATUSES
                AND Opportunity_Type__c != :HIDDEN_OPPORTUNITY_TYPE
                AND Opp_Record_Type__c != :HIDDEN_OPPORTUNITY_RECORD_TYPE
                AND Hide_BSO_From_Customer__c != :VISIBILITY_HIDDEN
                AND RMA_Status__c != :HIDDEN_RMA_STATUS
            WITH SYSTEM_MODE
            ORDER BY Order_End_Date__c DESC NULLS LAST, PQ_Number__c
            LIMIT :MAX_ORDERS
        ];
    }

    /**
     * One order, only if it is on the user's list.
     * @param accountId The user's contact account
     * @param orderId Blanket_Sales_Orders__c Id
     * @return The order with its latest request, or null when it isn't in scope
     */
    public static Blanket_Sales_Orders__c getOrder(Id accountId, Id orderId) {
        for (Blanket_Sales_Orders__c order : getOrders(accountId)) {
            if (order.Id == orderId) {
                return order;
            }
        }
        return null;
    }

    /**
     * Order lines still available to allocate (Remaining_Quantity__c above 0 or not set), as in the edit flow.
     * @param orderId Blanket_Sales_Orders__c Id
     * @return Order lines by product name
     */
    public static List<Blanket_Sales_Order_Product__c> getProducts(Id orderId) {
        return [
            SELECT Id, Product_Name__c, Product_ISBN__c, ISBN__c, Program__c, Available_Quantity_Calculated__c
            FROM Blanket_Sales_Order_Product__c
            WHERE Blanket_Sales_Order__c = :orderId
                AND (Remaining_Quantity__c > 0 OR Remaining_Quantity__c = null)
            WITH SYSTEM_MODE
            ORDER BY Product_Name__c, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The request's sites that aren't cancelled, with their quantities.
     * @param requestId Order_Allocation_Request__c Id
     * @return Sites in the order they were added
     */
    public static List<Order_Allocation__c> getSites(Id requestId) {
        return [
            SELECT Id, Name, Order_Allocation_Display_Name__c, Status__c, Order_Allocation_Editable__c,
                Delivery_Service_Level_Type__c, Shipping_Address__c, Shipping_Address__r.Label__c,
                Shipping_Address__r.Shipping_Street_1__c, Shipping_Address__r.Shipping_Street_2__c,
                Shipping_Address__r.Shipping_City__c, Shipping_Address__r.Shipping_State__c,
                Shipping_Address__r.Shipping_Zip_Postal_Code__c, Ship_To_Contact__c, Ship_To_Contact__r.Name,
                Ship_To_Contact__r.Phone, Don_t_Deliver_Before__c, Blackout_Start_Date__c, Blackout_End_Date__c,
                Fiscal_Year_Impact__c, Room_of_choice__c, Deliver_to_floor__c,
                (SELECT Blanket_Sales_Order_Product__c, Quantity__c FROM Order_Allocation_Products__r)
            FROM Order_Allocation__c
            WHERE Order_Allocation_Request__c = :requestId
                AND Status__c != :SITE_STATUS_CANCELLED
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Shipping addresses the user can pick: on the account or owned by the user, not superseded and active
     * (the same filter as ShippingAddressDataService.getAddressesInScope, for the scope user).
     * @param accountId The user's contact account, or null
     * @param userId User from getScopeUserId
     * @return Addresses by label
     */
    public static List<Shipping_Address__c> getShippingAddresses(Id accountId, Id userId) {
        Set<Id> accountIds = accountId == null ? new Set<Id>() : new Set<Id>{ accountId };
        return [
            SELECT Id, Label__c, Shipping_Street_1__c, Shipping_Street_2__c, Shipping_City__c, Shipping_State__c,
                Shipping_Zip_Postal_Code__c
            FROM Shipping_Address__c
            WHERE (Account_Name__c IN :accountIds OR OwnerId = :userId)
                AND Updated_Shipping_Address__c = null
                AND Inactive_Shipping_Addresse__c = false
            WITH SYSTEM_MODE
            ORDER BY Label__c NULLS LAST, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Contacts that can receive deliveries: on the account or with a current non-primary affiliation to it,
     * and with an email (as in the site modal flow).
     * @param accountId The order's account
     * @return Contacts by name
     */
    public static List<Contact> getShipToContacts(Id accountId) {
        Set<Id> affiliatedContactIds = new Set<Id>();
        for (Affiliations__c affiliation : [
            SELECT Contact__c
            FROM Affiliations__c
            WHERE Account__c = :accountId
                AND Status__c = :AFFILIATION_STATUS_CURRENT
                AND Primary__c = false
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ]) {
            affiliatedContactIds.add(affiliation.Contact__c);
        }
        return [
            SELECT Id, Name, Phone
            FROM Contact
            WHERE Email != null
                AND AccountId != null
                AND (AccountId = :accountId OR Id IN :affiliatedContactIds)
            WITH SYSTEM_MODE
            ORDER BY Name, Id
            LIMIT :MAX_ROWS
        ];
    }
}
