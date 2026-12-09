/**
 * Queries for the Order Allocation Manager (c/orderAllocationManager). Runs in system mode, like the
 * portal flows it replaces, so every query is limited to the user's accounts: their contact account and every
 * account below it in the hierarchy (Account.ParentId), plus accounts their contact has a current Affiliation to. Only OrderAllocationController and
 * OrderAllocationSaveService should call this class.
 *
 * Order rules match CALM_Portal_Blanket_Sales_Order_Show_BSO_Details, except: orders with an RMA in progress or
 * hidden from the customer are listed as locked (read-only, with a reason) instead of left out; and the scope: affiliated accounts
 * replace the Primary Contact match (being retired). Product, site and contact rules match
 * CALM_Edit_Order_Allocations and CALM_Portal_Order_Allocation_Modal.
 */
public without sharing class OrderAllocationDataService {

    private static final String AFFILIATION_STATUS_CURRENT = 'Current';
    private static final String REQUEST_STATUS_CANCELLED = 'Cancelled';
    private static final String SITE_STATUS_CANCELLED = 'Cancelled';
    private static final String VISIBILITY_HIDDEN = 'Hidden';
    private static final String LOCK_REASON_RETURN = 'Return in progress';
    private static final String LOCK_REASON_ADJUSTMENT = 'Adjustment in progress';
    private static final Set<String> HIDDEN_ORDER_STATUSES = new Set<String>{ 'Closed', 'Cancelled' };
    private static final Set<String> HIDDEN_SYNC_STATUSES = new Set<String>{
        'Error - Product ID', 'Error - Account Name', 'Error - Account & Product'
    };
    private static final String HIDDEN_OPPORTUNITY_TYPE = 'Depo';
    private static final String HIDDEN_OPPORTUNITY_RECORD_TYPE = 'Sample Order Form';
    private static final String RMA_IN_PROGRESS = 'RMA in Progress';
    private static final Integer MAX_ORDERS = 500;
    private static final Integer MAX_ROWS = 2000;

    /** Lets tests stand in for a portal user's contact account and affiliated accounts. */
    @TestVisible
    private static Id accountIdOverride;
    @TestVisible
    private static Set<Id> affiliatedAccountIdsOverride;
    @TestVisible
    private static Set<Id> hierarchyAccountIdsOverride;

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
     * Accounts the user's contact has a current Affiliation to. Only the account itself, not accounts below it.
     * @param userId User from getScopeUserId
     * @return Account Ids (empty for users without a contact)
     */
    public static Set<Id> getAffiliatedAccountIds(Id userId) {
        if (affiliatedAccountIdsOverride != null) {
            return affiliatedAccountIdsOverride;
        }
        Set<Id> accountIds = new Set<Id>();
        Id contactId = getContactId(userId);
        if (contactId == null) {
            return accountIds;
        }
        for (Affiliations__c affiliation : [
            SELECT Account__c
            FROM Affiliations__c
            WHERE Contact__c = :contactId AND Status__c = :AFFILIATION_STATUS_CURRENT AND Account__c != null
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ]) {
            accountIds.add(affiliation.Account__c);
        }
        return accountIds;
    }

    /**
     * The user's contact account and every account below it, down to five levels (Account.ParentId). Materials
     * Contacts can submit orders on any of these.
     * @param ownAccountId The user's contact account (from getAccountId)
     * @return Account Ids (empty for users without a contact account)
     */
    public static Set<Id> getHierarchyAccountIds(Id ownAccountId) {
        if (hierarchyAccountIdsOverride != null) {
            return hierarchyAccountIdsOverride.clone();
        }
        Set<Id> accountIds = new Set<Id>();
        if (ownAccountId == null) {
            return accountIds;
        }
        accountIds.add(ownAccountId);
        // Five levels is as deep as SOQL can follow the parent relationship in one query
        for (Account child : [
            SELECT Id
            FROM Account
            WHERE ParentId = :ownAccountId
                OR Parent.ParentId = :ownAccountId
                OR Parent.Parent.ParentId = :ownAccountId
                OR Parent.Parent.Parent.ParentId = :ownAccountId
                OR Parent.Parent.Parent.Parent.ParentId = :ownAccountId
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ]) {
            accountIds.add(child.Id);
        }
        return accountIds;
    }

    /**
     * The accounts whose orders the user can manage: their hierarchy plus current affiliations.
     * @param userId User from getScopeUserId
     * @param hierarchyAccountIds From getHierarchyAccountIds
     * @return Account Ids (empty for users without a contact account)
     */
    public static Set<Id> getScopeAccountIds(Id userId, Set<Id> hierarchyAccountIds) {
        if (hierarchyAccountIds.isEmpty()) {
            return new Set<Id>();
        }
        Set<Id> accountIds = hierarchyAccountIds.clone();
        accountIds.addAll(getAffiliatedAccountIds(userId));
        return accountIds;
    }

    /**
     * Orders the user can allocate, each with its latest request that isn't cancelled.
     * @param accountIds The user's own and affiliated accounts
     * @return Orders, most recent end date first
     */
    public static List<Blanket_Sales_Orders__c> getOrders(Set<Id> accountIds) {
        accountIds.remove(null);
        if (accountIds.isEmpty()) {
            return new List<Blanket_Sales_Orders__c>();
        }
        return [
            SELECT Id, PQ_Number__c, PO_Number__c, Customer_Quote_Number__c, Program__c, Order_End_Date__c,
                Delivery_Service_Level__c, Multi_Year__c, Total_Number_of_Years__c, Current_Year__c,
                Shipment_Status__c, Opportunity_Name__r.Customer_Portal_Quote_Token__c, Account_Name__c,
                Account_Name_Text__c, Opportunity_Name__c, Opportunity_Name__r.Materials_Coordinator__c,
                Latest_Portal_Update_Timestamp__c, Allocation_Status__c, RMA_Status__c, Hide_BSO_From_Customer__c,
                (SELECT Id, Name, Status__c, Created_Order_Allocation__c, Total_Order_Allocations__c
                    FROM Order_Allocation_Requests__r
                    WHERE Status__c != :REQUEST_STATUS_CANCELLED
                    ORDER BY CreatedDate DESC, Id DESC LIMIT 1)
            FROM Blanket_Sales_Orders__c
            WHERE Account_Name__c IN :accountIds
                AND Status__c NOT IN :HIDDEN_ORDER_STATUSES
                AND Sync_Status__c NOT IN :HIDDEN_SYNC_STATUSES
                AND Opportunity_Type__c != :HIDDEN_OPPORTUNITY_TYPE
                AND Opp_Record_Type__c != :HIDDEN_OPPORTUNITY_RECORD_TYPE
            WITH SYSTEM_MODE
            ORDER BY Order_End_Date__c DESC NULLS LAST, PQ_Number__c
            LIMIT :MAX_ORDERS
        ];
    }

    /**
     * Why Amplify has the order locked, or null when it isn't. Locked orders are read-only in the portal.
     * @param order Order from getOrders
     * @return "Return in progress" (RMA in progress), "Adjustment in progress" (hidden from the customer), or null
     */
    public static String getLockReason(Blanket_Sales_Orders__c order) {
        if (order.RMA_Status__c == RMA_IN_PROGRESS) {
            return LOCK_REASON_RETURN;
        }
        return order.Hide_BSO_From_Customer__c == VISIBILITY_HIDDEN ? LOCK_REASON_ADJUSTMENT : null;
    }

    /**
     * One order, only if it is on the user's list.
     * @param accountIds The user's own and affiliated accounts
     * @param orderId Blanket_Sales_Orders__c Id
     * @return The order with its latest request, or null when it isn't in scope
     */
    public static Blanket_Sales_Orders__c getOrder(Set<Id> accountIds, Id orderId) {
        for (Blanket_Sales_Orders__c order : getOrders(accountIds)) {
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
            SELECT Id, Product_Name__c, Product_ISBN__c, ISBN__c, Program__c, Available_Quantity_Calculated__c, Product_ID__c,
                Product_ID__r.Grade_Level__c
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
                Fiscal_Year_Impact__c, Room_of_choice__c, Deliver_to_floor__c, Confirmed_Date__c,
                (SELECT Id, Blanket_Sales_Order_Product__c, Quantity__c FROM Order_Allocation_Products__r)
            FROM Order_Allocation__c
            WHERE Order_Allocation_Request__c = :requestId
                AND Status__c != :SITE_STATUS_CANCELLED
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Shipping addresses the user can pick: on the given accounts or owned by the user, not superseded and active
     * (the same filter as ShippingAddressDataService.getAddressesInScope, for the scope user).
     * @param accountIds The user's contact account and the order's account
     * @param userId User from getScopeUserId
     * @return Addresses by label
     */
    public static List<Shipping_Address__c> getShippingAddresses(Set<Id> accountIds, Id userId) {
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

    /**
     * A request with the fields used to number new sites.
     * @param requestId Order_Allocation_Request__c Id
     * @return The request
     */
    public static Order_Allocation_Request__c getRequest(Id requestId) {
        return [
            SELECT Id, Name, Status__c, Created_Order_Allocation__c, Total_Order_Allocations__c
            FROM Order_Allocation_Request__c
            WHERE Id = :requestId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    /**
     * A shipping address's delivery details, checked before a site is confirmed.
     * @param addressId Shipping_Address__c Id
     * @return The address, or null
     */
    public static Shipping_Address__c getAddressDetails(Id addressId) {
        List<Shipping_Address__c> addresses = [
            SELECT Id, Label__c, Delivery_Location_Type__c, Can_Entryway_Receive_Pallets__c, Pallet_Jack__c,
                Elevator_to_Move_Pallets__c, Flights_of_Stairs__c, High_Loading_Dock__c, Lift_Gate_Required__c,
                Days_of_Operation__c, Hours_of_Operation__c
            FROM Shipping_Address__c
            WHERE Id = :addressId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return addresses.isEmpty() ? null : addresses[0];
    }

    /**
     * The user's contact, or null for internal users.
     * @param userId User Id
     * @return Contact Id or null
     */
    public static Id getContactId(Id userId) {
        List<User> users = [SELECT ContactId FROM User WHERE Id = :userId WITH SYSTEM_MODE LIMIT 1];
        return users.isEmpty() ? null : users[0].ContactId;
    }

    /**
     * A contact's Contact_Type__c values (multi-select, ";"-separated).
     * @param contactId Contact Id
     * @return The values, or null
     */
    public static String getContactTypes(Id contactId) {
        List<Contact> contacts = [SELECT Contact_Type__c FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE LIMIT 1];
        return contacts.isEmpty() ? null : contacts[0].Contact_Type__c;
    }
}
