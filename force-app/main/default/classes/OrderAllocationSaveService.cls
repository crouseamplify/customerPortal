/**
 * Saves for the Order Allocation Manager (c/orderAllocationManager): Site Details, Save draft and Submit order.
 * Matches the portal flows it replaces: CALM_Portal_Order_Allocation_Modal (site details),
 * CALM_Create_New_Order_Allocation (new sites), CALM_Create_Order_Allocation (first request),
 * CALM_Edit_Order_Allocations (draft, conflict check) and CALM_Portal_Submit_an_Allocation_Request (submit).
 *
 * Runs without sharing and writes in system mode, like those flows: portal users have no object access to
 * these records. Every write is limited to one order on the user's contact account whose latest request is
 * Open (or that has no request yet). Only OrderAllocationController should call this class.
 */
public without sharing class OrderAllocationSaveService {

    private static final String REQUEST_OPEN = 'Open';
    private static final String REQUEST_SUBMITTED = 'Submitted';
    private static final String SITE_NEW = 'New';
    private static final String SITE_CONFIRMED = 'Confirmed';
    private static final String SITE_SUBMITTED = 'Submitted';
    private static final String SITE_CANCELLED = 'Cancelled';
    private static final String LINE_IN_PROGRESS = 'In Progress';
    private static final String EMAIL_QUEUED = 'Queued';
    private static final String BSO_SAVED = 'Saved';
    private static final String BSO_SUBMITTED = 'Submitted';
    private static final String MATERIALS_CONTACT = 'Materials Contact';
    @TestVisible
    private static final String AFFILIATED_SUBMIT_MESSAGE = 'This order belongs to another school or organization you work with. Your draft is saved; their Materials Contact needs to submit it.';
    private static final String NEW_SITE_PREFIX = 'oa_new_';

    /** Lets tests act as a portal contact (tests run as internal users). */
    @TestVisible
    private static Id actingContactIdOverride;
    /** Address details a site needs before it can be confirmed (the modal flow's Required_Shipping_Fields_Missing). */
    private static final List<Schema.SObjectField> REQUIRED_ADDRESS_FIELDS = new List<Schema.SObjectField>{
        Shipping_Address__c.Label__c, Shipping_Address__c.Delivery_Location_Type__c,
        Shipping_Address__c.Can_Entryway_Receive_Pallets__c, Shipping_Address__c.Pallet_Jack__c,
        Shipping_Address__c.Elevator_to_Move_Pallets__c, Shipping_Address__c.Flights_of_Stairs__c,
        Shipping_Address__c.High_Loading_Dock__c, Shipping_Address__c.Lift_Gate_Required__c,
        Shipping_Address__c.Days_of_Operation__c, Shipping_Address__c.Hours_of_Operation__c
    };

    /**
     * Saves one site's details and confirms it. A new site (no saved Id yet) is created first, with its
     * quantities from the grid. Nothing is saved when the address is missing delivery details.
     * @param orderId Blanket_Sales_Orders__c Id
     * @param input The site's details
     * @param quantities The grid's quantities (only this site's are used, and only for a new site)
     * @param testUserId Test User ID (sandbox, internal users only), or blank
     * @return The saved site, or the address details that are missing
     * @throws SaveException when the order can't be changed or the input is invalid
     */
    public static SiteResult saveSite(Id orderId, SiteInput input, List<QuantityInput> quantities, String testUserId) {
        Context context = loadContext(orderId, testUserId);
        validateSite(context, input);
        Shipping_Address__c address = OrderAllocationDataService.getAddressDetails(input.addressId);
        SiteResult result = new SiteResult();
        result.missingAddressDetails = missingDetails(address);
        if (!result.missingAddressDetails.isEmpty()) {
            return result;
        }
        Order_Allocation__c site;
        if (isNewSite(input.id)) {
            ensureRequest(context);
            site = createSites(context, new List<SiteInput>{ input }).get(input.id);
            insertLines(context, new Map<String, Order_Allocation__c>{ input.id => site }, toQuantityMap(quantities));
        } else {
            site = new Order_Allocation__c(Id = input.id);
        }
        applyDetails(site, input, address);
        Database.update(site, true, AccessLevel.SYSTEM_MODE);
        if (input.contactId != null) {
            Database.update(new Contact(Id = input.contactId, Phone = input.contactPhone), true, AccessLevel.SYSTEM_MODE);
        }
        result.siteId = site.Id;
        result.status = SITE_CONFIRMED;
        return result;
    }

    /**
     * Saves the grid: creates new sites, writes every quantity, cancels removed sites, and marks the order Saved.
     * @param input The grid
     * @param testUserId Test User ID (sandbox, internal users only), or blank
     * @throws SaveException when the order can't be changed, someone else saved first, or the input is invalid
     */
    public static void saveDraft(DraftInput input, String testUserId) {
        Context context = loadContext(input.orderId, testUserId);
        persistDraft(context, input);
    }

    /**
     * Saves the grid, then submits the request when nothing blocks it. The draft stays saved either way.
     * @param input The grid
     * @param testUserId Test User ID (sandbox, internal users only), or blank
     * @return What blocks the submit; empty when the request was submitted
     * @throws SaveException when the order can't be changed, someone else saved first, or the input is invalid
     */
    public static List<String> submit(DraftInput input, String testUserId) {
        Context context = loadContext(input.orderId, testUserId);
        List<String> overAllocatedNames = persistDraft(context, input);
        List<Order_Allocation__c> sites = OrderAllocationDataService.getSites(context.request.Id);
        List<String> problems = submitProblems(context, sites, overAllocatedNames);
        if (problems.isEmpty()) {
            markSubmitted(context, sites);
        }
        return problems;
    }

    /** Who is saving, and the order they're saving, checked against their account. */
    private static Context loadContext(Id orderId, String testUserId) {
        Context context = new Context();
        context.scopeUserId = OrderAllocationDataService.getScopeUserId(testUserId);
        context.accountId = OrderAllocationDataService.getAccountId(context.scopeUserId);
        context.hierarchyAccountIds = OrderAllocationDataService.getHierarchyAccountIds(context.accountId);
        context.order = OrderAllocationDataService.getOrder(
            OrderAllocationDataService.getScopeAccountIds(context.scopeUserId, context.hierarchyAccountIds), orderId);
        if (context.order == null) {
            throw new SaveException('This order isn’t available to you. Go back to your orders and try again.');
        }
        List<Order_Allocation_Request__c> requests = context.order.Order_Allocation_Requests__r;
        context.request = requests == null || requests.isEmpty() ? null : requests[0];
        if (OrderAllocationDataService.getLockReason(context.order) != null) {
            throw new SaveException('Amplify is updating this order, so it can’t be changed right now.');
        }
        if (context.request != null && context.request.Status__c != REQUEST_OPEN) {
            throw new SaveException('This order has already been submitted, so it can’t be changed.');
        }
        // Internal users (testing with a Test User ID) act on the customer's behalf, as in the flows' internal path
        Id actingContactId = actingContactIdOverride ?? OrderAllocationDataService.getContactId(UserInfo.getUserId());
        context.isInternal = actingContactId == null;
        context.submitterContactId = actingContactId;
        context.onBehalfUserId = context.isInternal ? UserInfo.getUserId() : null;
        return context;
    }

    private static List<String> persistDraft(Context context, DraftInput input) {
        Datetime lastSaved = context.order.Latest_Portal_Update_Timestamp__c;
        if (lastSaved != null && input.loadedAt != null && lastSaved > input.loadedAt) {
            throw new SaveException('Someone else saved changes to this order after you opened it. Go back to your orders and open it again to see their changes.');
        }
        Map<String, Decimal> quantityByKey = toQuantityMap(input.quantities);
        Set<Id> removedIds = new Set<Id>(input.removedSiteIds ?? new List<Id>());
        List<Order_Allocation__c> savedSites = context.request == null
            ? new List<Order_Allocation__c>() : OrderAllocationDataService.getSites(context.request.Id);
        List<SiteInput> newSites = new List<SiteInput>();
        for (SiteInput site : input.sites ?? new List<SiteInput>()) {
            if (isNewSite(site.id)) {
                newSites.add(site);
            }
        }
        // Checked before any write, so rollups updating Available_Quantity_Calculated__c can't skew it
        List<String> overAllocatedNames = overAllocated(context, savedSites, newSites, quantityByKey, removedIds);
        ensureRequest(context);
        Map<String, Order_Allocation__c> createdByTempId = createSites(context, newSites);
        insertLines(context, createdByTempId, quantityByKey);
        updateLines(savedSites, quantityByKey, removedIds);
        cancelSites(savedSites, removedIds);
        Database.update(new Blanket_Sales_Orders__c(Id = context.order.Id, Allocation_Status__c = BSO_SAVED,
            Latest_Portal_Update_Timestamp__c = Datetime.now()), true, AccessLevel.SYSTEM_MODE);
        return overAllocatedNames;
    }

    /** Creates the request on first save, as CALM_Create_Order_Allocation does when an order has none. */
    private static void ensureRequest(Context context) {
        if (context.request != null) {
            return;
        }
        Order_Allocation_Request__c request = new Order_Allocation_Request__c(
            Blanket_Sales_Order__c = context.order.Id, Status__c = REQUEST_OPEN);
        Database.insert(request, true, AccessLevel.SYSTEM_MODE);
        context.request = OrderAllocationDataService.getRequest(request.Id);
    }

    /** New sites, numbered "<request name>-n" like CALM_Create_New_Order_Allocation. */
    private static Map<String, Order_Allocation__c> createSites(Context context, List<SiteInput> inputs) {
        Map<String, Order_Allocation__c> sitesByTempId = new Map<String, Order_Allocation__c>();
        if (inputs.isEmpty()) {
            return sitesByTempId;
        }
        Integer nextNumber = context.request.Total_Order_Allocations__c == null
            ? 1 : (context.request.Created_Order_Allocation__c ?? 0).intValue() + 1;
        for (SiteInput input : inputs) {
            sitesByTempId.put(input.id, new Order_Allocation__c(
                Order_Allocation_Display_Name__c = input.displayName,
                Order_Allocation_Request__c = context.request.Id,
                Order_Allocation_Number__c = context.request.Name + '-' + nextNumber++,
                Related_Blanket_Sales_Order__c = context.order.Id,
                Related_Opportunity__c = context.order.Opportunity_Name__c,
                Related_Account__c = context.order.Account_Name__c,
                Materials_Contact__c = context.order.Opportunity_Name__r?.Materials_Coordinator__c,
                Status__c = SITE_NEW
            ));
        }
        Database.insert(sitesByTempId.values(), true, AccessLevel.SYSTEM_MODE);
        return sitesByTempId;
    }

    /** One quantity line per available order line for each new site, with the grid's quantity (else 0). */
    private static void insertLines(Context context, Map<String, Order_Allocation__c> sitesByTempId, Map<String, Decimal> quantityByKey) {
        if (sitesByTempId.isEmpty()) {
            return;
        }
        List<Blanket_Sales_Order_Product__c> products = OrderAllocationDataService.getProducts(context.order.Id);
        List<Order_Allocation_Product__c> lines = new List<Order_Allocation_Product__c>();
        for (String tempId : sitesByTempId.keySet()) {
            for (Blanket_Sales_Order_Product__c product : products) {
                lines.add(new Order_Allocation_Product__c(
                    Order_Allocation__c = sitesByTempId.get(tempId).Id, Blanket_Sales_Order_Product__c = product.Id,
                    Product_ID__c = product.Product_ID__c, Name = product.ISBN__c, Status__c = LINE_IN_PROGRESS,
                    Quantity__c = quantityByKey.get(product.Id + '-' + tempId) ?? 0
                ));
            }
        }
        Database.insert(lines, true, AccessLevel.SYSTEM_MODE);
    }

    /** Writes the grid's quantities to the request's saved sites (cleared cells become 0). */
    private static void updateLines(List<Order_Allocation__c> savedSites, Map<String, Decimal> quantityByKey, Set<Id> removedIds) {
        List<Order_Allocation_Product__c> changed = new List<Order_Allocation_Product__c>();
        for (Order_Allocation__c site : savedSites) {
            if (removedIds.contains(site.Id)) {
                continue;
            }
            for (Order_Allocation_Product__c line : site.Order_Allocation_Products__r) {
                Decimal wanted = quantityByKey.get(line.Blanket_Sales_Order_Product__c + '-' + site.Id) ?? 0;
                if (wanted == (line.Quantity__c ?? 0)) {
                    continue;
                }
                if (!site.Order_Allocation_Editable__c) {
                    throw new SaveException('“' + (site.Order_Allocation_Display_Name__c ?? site.Name) + '” can’t be changed anymore.');
                }
                changed.add(new Order_Allocation_Product__c(Id = line.Id, Quantity__c = wanted));
            }
        }
        Database.update(changed, true, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Products whose sites will total more than Available, using the grid's math:
     * Available = Available_Quantity_Calculated__c + what this request's sites hold now.
     */
    private static List<String> overAllocated(Context context, List<Order_Allocation__c> savedSites,
            List<SiteInput> newSites, Map<String, Decimal> quantityByKey, Set<Id> removedIds) {
        Map<Id, Decimal> savedByProduct = new Map<Id, Decimal>();
        for (Order_Allocation__c site : savedSites) {
            for (Order_Allocation_Product__c line : site.Order_Allocation_Products__r) {
                addTo(savedByProduct, line.Blanket_Sales_Order_Product__c, line.Quantity__c ?? 0);
            }
        }
        List<String> siteIds = new List<String>();
        for (Order_Allocation__c site : savedSites) {
            if (!removedIds.contains(site.Id)) {
                siteIds.add(site.Id);
            }
        }
        for (SiteInput site : newSites) {
            siteIds.add(site.id);
        }
        List<String> names = new List<String>();
        for (Blanket_Sales_Order_Product__c product : OrderAllocationDataService.getProducts(context.order.Id)) {
            Decimal available = (product.Available_Quantity_Calculated__c ?? 0) + (savedByProduct.get(product.Id) ?? 0);
            Decimal total = 0;
            for (String siteId : siteIds) {
                total += quantityByKey.get(product.Id + '-' + siteId) ?? 0;
            }
            if (total > available) {
                names.add(product.Product_Name__c);
            }
        }
        return names;
    }

    private static void cancelSites(List<Order_Allocation__c> savedSites, Set<Id> removedIds) {
        List<Order_Allocation__c> cancelled = new List<Order_Allocation__c>();
        for (Order_Allocation__c site : savedSites) {
            if (removedIds.contains(site.Id)) {
                cancelled.add(new Order_Allocation__c(Id = site.Id, Status__c = SITE_CANCELLED));
            }
        }
        Database.update(cancelled, true, AccessLevel.SYSTEM_MODE);
    }

    /**
     * The submit flow's blocks: no sites, unconfirmed sites, over-allocation, and not a Materials Contact.
     * Materials Contacts can submit orders on their account and any account below it. Orders on an affiliated
     * account outside that hierarchy can be saved but only submitted by that account.
     */
    private static List<String> submitProblems(Context context, List<Order_Allocation__c> sites, List<String> overAllocated) {
        List<String> problems = new List<String>();
        List<String> unconfirmed = new List<String>();
        for (Order_Allocation__c site : sites) {
            if (site.Confirmed_Date__c == null) {
                unconfirmed.add(site.Order_Allocation_Display_Name__c ?? site.Name);
            }
        }
        if (sites.isEmpty()) {
            problems.add('Add at least one site.');
        }
        if (!unconfirmed.isEmpty()) {
            problems.add('Save the site details for: ' + String.join(unconfirmed, ', ') + '.');
        }
        if (!overAllocated.isEmpty()) {
            problems.add('These products are over-allocated: ' + String.join(overAllocated, ', ') + '.');
        }
        if (!context.isInternal && !context.hierarchyAccountIds.contains(context.order.Account_Name__c)) {
            problems.add(AFFILIATED_SUBMIT_MESSAGE);
        } else if (!context.isInternal && !isMaterialsContact(context.submitterContactId)) {
            problems.add('Only your organization’s Materials Contact can submit allocations. Your draft is saved; ask them to submit it.');
        }
        return problems;
    }

    private static Boolean isMaterialsContact(Id contactId) {
        String contactTypes = OrderAllocationDataService.getContactTypes(contactId);
        return contactTypes != null && contactTypes.contains(MATERIALS_CONTACT);
    }

    /** As CALM_Portal_Submit_an_Allocation_Request and CALM_Edit_Order_Allocations' Lock_Order_Allocations. */
    private static void markSubmitted(Context context, List<Order_Allocation__c> sites) {
        Database.update(new Order_Allocation_Request__c(
            Id = context.request.Id, Status__c = REQUEST_SUBMITTED, Submitted_By__c = context.submitterContactId,
            Submitted_Date__c = Date.today(), Order_Submitted_Email_Status__c = EMAIL_QUEUED,
            Submitted_on_Behalf_of_Customer_By__c = context.onBehalfUserId
        ), true, AccessLevel.SYSTEM_MODE);
        List<Order_Allocation__c> submitted = new List<Order_Allocation__c>();
        for (Order_Allocation__c site : sites) {
            submitted.add(new Order_Allocation__c(
                Id = site.Id, Status__c = SITE_SUBMITTED, Submission_Confirmation_Email_Status__c = EMAIL_QUEUED,
                Submitted_By_Contact__c = context.submitterContactId, Submitted_Date__c = Date.today(),
                Submitted_on_Behalf_of_Customer_By__c = context.onBehalfUserId, Lock_Allocation__c = true
            ));
        }
        Database.update(submitted, true, AccessLevel.SYSTEM_MODE);
        Database.update(new Blanket_Sales_Orders__c(Id = context.order.Id, Allocation_Status__c = BSO_SUBMITTED),
            true, AccessLevel.SYSTEM_MODE);
    }

    /** Checks the site belongs to this request and its address and contact are ones the user can pick. */
    private static void validateSite(Context context, SiteInput input) {
        if (String.isBlank(input.displayName) || input.addressId == null || input.contactId == null || String.isBlank(input.contactPhone)) {
            throw new SaveException('Fill in the site name, address, ship-to contact and phone.');
        }
        Order_Allocation__c current;
        if (!isNewSite(input.id)) {
            for (Order_Allocation__c site : context.request == null ? new List<Order_Allocation__c>() : OrderAllocationDataService.getSites(context.request.Id)) {
                current = site.Id == input.id ? site : current;
            }
            if (current == null || !current.Order_Allocation_Editable__c) {
                throw new SaveException('This site can’t be changed anymore.');
            }
        }
        Set<Id> addressIds = new Map<Id, Shipping_Address__c>(
            OrderAllocationDataService.getShippingAddresses(
                new Set<Id>{ context.accountId, context.order.Account_Name__c }, context.scopeUserId)).keySet().clone();
        Set<Id> contactIds = new Map<Id, Contact>(
            OrderAllocationDataService.getShipToContacts(context.order.Account_Name__c)).keySet().clone();
        addressIds.add(current?.Shipping_Address__c);
        contactIds.add(current?.Ship_To_Contact__c);
        if (!addressIds.contains(input.addressId) || !contactIds.contains(input.contactId)) {
            throw new SaveException('Choose an address and ship-to contact from the lists.');
        }
    }

    private static List<String> missingDetails(Shipping_Address__c address) {
        List<String> missing = new List<String>();
        for (Schema.SObjectField field : REQUIRED_ADDRESS_FIELDS) {
            if (String.isBlank(String.valueOf(address?.get(field)))) {
                missing.add(field.getDescribe().getLabel());
            }
        }
        return missing;
    }

    /** The modal flow's Assign_Delivery_Details_to_TEMP_OA and Set_Order_Allocation_Status_to_Confirmed. */
    private static void applyDetails(Order_Allocation__c site, SiteInput input, Shipping_Address__c address) {
        site.Order_Allocation_Display_Name__c = input.displayName;
        site.Shipping_Address__c = input.addressId;
        site.Ship_To_Contact__c = input.contactId;
        site.Don_t_Deliver_Before__c = input.doNotDeliverBefore;
        site.Blackout_Start_Date__c = input.blackoutStart;
        site.Blackout_End_Date__c = input.blackoutEnd;
        site.Fiscal_Year_Impact__c = input.fiscalYearEnd;
        site.Room_of_choice__c = input.roomOfChoice;
        site.Deliver_to_floor__c = input.floorNumber;
        site.Days_of_Operation__c = address.Days_of_Operation__c;
        site.Hours_of_Operation__c = address.Hours_of_Operation__c;
        site.Status__c = SITE_CONFIRMED;
        site.Confirmed_By__c = UserInfo.getName();
        site.Confirmed_Date__c = Date.today();
    }

    /** New sites carry the grid's temporary id ("oa_new_n") until they're saved. */
    private static Boolean isNewSite(String siteId) {
        return String.isBlank(siteId) || siteId.startsWith(NEW_SITE_PREFIX);
    }

    /** "productId-siteId" → quantity, rejecting negative or fractional quantities. */
    private static Map<String, Decimal> toQuantityMap(List<QuantityInput> quantities) {
        Map<String, Decimal> quantityByKey = new Map<String, Decimal>();
        for (QuantityInput cell : quantities ?? new List<QuantityInput>()) {
            Decimal quantity = cell.quantity ?? 0;
            if (quantity < 0 || quantity != quantity.round(System.RoundingMode.DOWN)) {
                throw new SaveException('Quantities must be whole numbers of 0 or more.');
            }
            quantityByKey.put(cell.productId + '-' + cell.siteId, quantity);
        }
        return quantityByKey;
    }

    private static void addTo(Map<Id, Decimal> totals, Id key, Decimal amount) {
        totals.put(key, (totals.get(key) ?? 0) + amount);
    }

    private class Context {
        Id scopeUserId;
        Id accountId;
        Set<Id> hierarchyAccountIds;
        Blanket_Sales_Orders__c order;
        Order_Allocation_Request__c request;
        Boolean isInternal;
        Id submitterContactId;
        Id onBehalfUserId;
    }

    /** One site from the Site Details panel. New sites have a temporary id (e.g. "oa_new_2"). */
    public class SiteInput {
        @AuraEnabled public String id { get; set; }
        @AuraEnabled public String displayName { get; set; }
        @AuraEnabled public Id addressId { get; set; }
        @AuraEnabled public Id contactId { get; set; }
        @AuraEnabled public String contactPhone { get; set; }
        @AuraEnabled public Date doNotDeliverBefore { get; set; }
        @AuraEnabled public Date blackoutStart { get; set; }
        @AuraEnabled public Date blackoutEnd { get; set; }
        @AuraEnabled public Date fiscalYearEnd { get; set; }
        @AuraEnabled public String roomOfChoice { get; set; }
        @AuraEnabled public Decimal floorNumber { get; set; }
    }

    /** One grid cell. siteId is a saved Id or a new site's temporary id. */
    public class QuantityInput {
        @AuraEnabled public String productId { get; set; }
        @AuraEnabled public String siteId { get; set; }
        @AuraEnabled public Decimal quantity { get; set; }
    }

    /** The whole grid, for Save draft and Submit order. */
    public class DraftInput {
        @AuraEnabled public Id orderId { get; set; }
        @AuraEnabled public List<SiteInput> sites { get; set; }
        @AuraEnabled public List<QuantityInput> quantities { get; set; }
        @AuraEnabled public List<Id> removedSiteIds { get; set; }
        /** When the user loaded the order; a later save by someone else blocks this one. */
        @AuraEnabled public Datetime loadedAt { get; set; }
    }

    /** Result of saving a site. When missingAddressDetails isn't empty, nothing was saved. */
    public class SiteResult {
        @AuraEnabled public Id siteId;
        @AuraEnabled public String status;
        @AuraEnabled public List<String> missingAddressDetails = new List<String>();
    }

    /** A problem the user can fix; its message is shown as-is. */
    public class SaveException extends Exception {}
}
