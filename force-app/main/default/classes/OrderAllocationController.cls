/**
 * Order Allocation Manager data for the portal (c/orderAllocationManager): the user's orders, and for
 * one order its products, sites, quantities, shipping addresses and ship-to contacts. Read-only for now;
 * saving and submitting come later.
 *
 * Data access runs through OrderAllocationDataService, which uses the same system-mode scope as the
 * portal flows it replaces. In sandboxes, internal users can pass a Test User ID to see that user's data. Raw processing and sync statuses are internal, so
 * they reach the portal only as "Processing".
 */
public with sharing class OrderAllocationController {

    private static final String LOAD_ORDERS_ERROR = 'We couldn’t load your orders. Refresh the page or contact Support.';
    private static final String LOAD_ORDER_ERROR = 'We couldn’t load this order. Go back to your orders and try again.';
    private static final String SAVE_ERROR = 'We couldn’t save your changes. Try again, or contact Support if it keeps happening.';
    private static final String STATUS_NOT_STARTED = 'Not started';
    private static final String STATUS_PROCESSING = 'Processing';
    private static final String STATUS_SHIPPED = 'Shipped';
    private static final String REQUEST_STATUS_CANCELLED = 'Cancelled';
    private static final String REQUEST_STATUS_OPEN = 'Open';
    private static final Map<String, Integer> GRADE_RANKS = new Map<String, Integer>{ 'PRE K' => -1, 'PREK' => -1, 'K' => 0 };
    /** Statuses the portal shows as-is; any other request or site status shows as Processing. */
    private static final Set<String> SHOWN_STATUSES = new Set<String>{
        REQUEST_STATUS_OPEN, 'Submitted', 'New', 'In Progress', 'Confirmed'
    };

    /**
     * Organizations the user can pick: their contact's account (the default) and every account they have an
     * Affiliations__c record for. Same list as Shipping Addresses.
     * @param testUserId Test User ID from the component properties (sandbox, internal users only), or blank
     * @return Organizations, default first; empty for users without a contact
     * @throws AuraHandledException with a user-friendly message when loading fails
     * @example
     * List<ShippingAddressController.AccountOption> options = OrderAllocationController.getAccountOptions(null);
     */
    @AuraEnabled
    public static List<ShippingAddressController.AccountOption> getAccountOptions(String testUserId) {
        try {
            ShippingAddressDataService.useTestUser(testUserId);
            return ShippingAddressDataService.getAccountOptions();
        } catch (Exception e) {
            throw newAuraException(LOAD_ORDERS_ERROR, e);
        }
    }

    /**
     * Where the "Shipping Addresses" link in the Site Details panel goes, from the Automation_Default record's
     * Portal_Shipping_Addresses_URL__c (set per org, no code change needed).
     * @return The URL, or null to use the Experience site's /shipping-address page
     * @example
     * String url = OrderAllocationController.getShippingAddressesUrl();
     */
    @AuraEnabled(cacheable=true)
    public static String getShippingAddressesUrl() {
        CALM_Automation_Defaults__mdt defaults = CALM_Automation_Defaults__mdt.getInstance('Automation_Default');
        return String.isBlank(defaults?.Portal_Shipping_Addresses_URL__c) ? null : defaults.Portal_Shipping_Addresses_URL__c.trim();
    }

    /**
     * The selected organization's orders for the Manage Orders list.
     * @param accountId Organization chosen in the component, or null for the user's own account
     * @param testUserId Test User ID from the component properties (sandbox, internal users only), or blank
     * @return Orders, most recent end date first; empty when the organization has none
     * @throws AuraHandledException with a user-friendly message when loading fails
     * @example
     * List<OrderAllocationController.OrderSummary> orders = OrderAllocationController.getOrders(null, null);
     */
    @AuraEnabled
    public static List<OrderSummary> getOrders(Id accountId, String testUserId) {
        try {
            List<OrderSummary> orders = new List<OrderSummary>();
            Set<Id> accountIds = new Set<Id>{ OrderAllocationDataService.useAccount(accountId, testUserId) };
            for (Blanket_Sales_Orders__c order : OrderAllocationDataService.getOrders(accountIds)) {
                orders.add(new OrderSummary(order));
            }
            return orders;
        } catch (Exception e) {
            throw newAuraException(LOAD_ORDERS_ERROR, e);
        }
    }

    /**
     * One order's allocation grid.
     * @param orderId Blanket_Sales_Orders__c Id from getOrders
     * @param accountId Organization chosen in the component (from getAccountOptions), or null for the user's own account
     * @param testUserId Test User ID from the component properties (sandbox, internal users only), or blank
     * @return The order, its products and the latest request's sites and quantities
     * @throws AuraHandledException when the order isn't on the user's list or loading fails
     * @example
     * OrderAllocationController.OrderDetail detail = OrderAllocationController.getOrderDetail(orderId, null, null);
     */
    @AuraEnabled
    public static OrderDetail getOrderDetail(Id orderId, Id accountId, String testUserId) {
        try {
            return buildDetail(orderId, accountId, testUserId);
        } catch (Exception e) {
            throw newAuraException(LOAD_ORDER_ERROR, e);
        }
    }

    /**
     * Saves one site's details from the Site Details panel and confirms the site. A new site is created
     * first, with its grid quantities. Nothing is saved when the address is missing delivery details.
     * @param orderId Blanket_Sales_Orders__c Id
     * @param site The site's details (a new site has a temporary id)
     * @param quantities The grid's quantities (used only for a new site)
     * @param accountId Organization chosen in the component (from getAccountOptions), or null for the user's own account
     * @param testUserId Test User ID from the component properties (sandbox, internal users only), or blank
     * @return The saved site's Id and status, or the address details that are missing
     * @throws AuraHandledException with a user-friendly message when saving fails
     * @example
     * OrderAllocationSaveService.SiteResult result = OrderAllocationController.saveSite(orderId, site, quantities, null, null);
     */
    @AuraEnabled
    public static OrderAllocationSaveService.SiteResult saveSite(Id orderId, OrderAllocationSaveService.SiteInput site,
            List<OrderAllocationSaveService.QuantityInput> quantities, Id accountId, String testUserId) {
        try {
            return OrderAllocationSaveService.saveSite(orderId, site, quantities, accountId, testUserId);
        } catch (OrderAllocationSaveService.SaveException e) {
            throw newAuraException(e.getMessage(), e);
        } catch (Exception e) {
            throw newAuraException(SAVE_ERROR, e);
        }
    }

    /**
     * Save draft: creates new sites, saves every quantity and cancels removed sites.
     * @param draft The grid
     * @param accountId Organization chosen in the component (from getAccountOptions), or null for the user's own account
     * @param testUserId Test User ID from the component properties (sandbox, internal users only), or blank
     * @return The order reloaded after saving
     * @throws AuraHandledException with a user-friendly message when saving fails or someone else saved first
     * @example
     * OrderAllocationController.OrderDetail detail = OrderAllocationController.saveDraft(draft, null, null);
     */
    @AuraEnabled
    public static OrderDetail saveDraft(OrderAllocationSaveService.DraftInput draft, Id accountId, String testUserId) {
        try {
            OrderAllocationSaveService.saveDraft(draft, accountId, testUserId);
            return buildDetail(draft.orderId, accountId, testUserId);
        } catch (OrderAllocationSaveService.SaveException e) {
            throw newAuraException(e.getMessage(), e);
        } catch (Exception e) {
            throw newAuraException(SAVE_ERROR, e);
        }
    }

    /**
     * Submit order: saves the grid, then submits it unless something blocks it (unsaved site details,
     * over-allocation, or a user who isn't the Materials Contact). The draft is saved either way.
     * @param draft The grid
     * @param accountId Organization chosen in the component (from getAccountOptions), or null for the user's own account
     * @param testUserId Test User ID from the component properties (sandbox, internal users only), or blank
     * @return Whether it was submitted, what blocked it, and the reloaded order
     * @throws AuraHandledException with a user-friendly message when saving fails or someone else saved first
     * @example
     * OrderAllocationController.SubmitResult result = OrderAllocationController.submitOrder(draft, null, null);
     */
    @AuraEnabled
    public static SubmitResult submitOrder(OrderAllocationSaveService.DraftInput draft, Id accountId, String testUserId) {
        try {
            SubmitResult result = new SubmitResult();
            result.problems = OrderAllocationSaveService.submit(draft, accountId, testUserId);
            result.submitted = result.problems.isEmpty();
            result.detail = buildDetail(draft.orderId, accountId, testUserId);
            return result;
        } catch (OrderAllocationSaveService.SaveException e) {
            throw newAuraException(e.getMessage(), e);
        } catch (Exception e) {
            throw newAuraException(SAVE_ERROR, e);
        }
    }

    /** One order's grid, scoped to the selected organization. */
    private static OrderDetail buildDetail(Id orderId, Id selectedAccountId, String testUserId) {
        Id accountId = OrderAllocationDataService.useAccount(selectedAccountId, testUserId);
        Blanket_Sales_Orders__c order = OrderAllocationDataService.getOrder(new Set<Id>{ accountId }, orderId);
        if (order == null) {
            throw new OrderAllocationException('Order not in scope: ' + orderId);
        }
        OrderDetail detail = new OrderDetail(order);
        Order_Allocation_Request__c request = latestRequest(order);
        List<Order_Allocation__c> sites = request == null
            ? new List<Order_Allocation__c>()
            : OrderAllocationDataService.getSites(request.Id);
        Map<Id, Decimal> savedQuantityByProduct = addSites(detail, sites);
        for (Blanket_Sales_Order_Product__c product : OrderAllocationDataService.getProducts(orderId)) {
            detail.products.add(new ProductRow(product, savedQuantityByProduct.get(product.Id) ?? 0));
        }
        addOptions(detail, order.Account_Name__c, sites);
        return detail;
    }

    /**
     * Adds the sites and their quantities to the detail.
     * @return Quantity this request already holds per order line, which is added back to Available
     *         (Available_Quantity_Calculated__c subtracts every allocation, including this request's)
     */
    private static Map<Id, Decimal> addSites(OrderDetail detail, List<Order_Allocation__c> sites) {
        Map<Id, Decimal> savedQuantityByProduct = new Map<Id, Decimal>();
        for (Order_Allocation__c site : sites) {
            detail.sites.add(new SiteColumn(site));
            for (Order_Allocation_Product__c line : site.Order_Allocation_Products__r) {
                Decimal quantity = line.Quantity__c ?? 0;
                if (quantity == 0) {
                    continue;
                }
                detail.quantities.add(new QuantityCell(line.Blanket_Sales_Order_Product__c, site.Id, quantity));
                Decimal saved = savedQuantityByProduct.get(line.Blanket_Sales_Order_Product__c) ?? 0;
                savedQuantityByProduct.put(line.Blanket_Sales_Order_Product__c, saved + quantity);
            }
        }
        return savedQuantityByProduct;
    }

    /**
     * Address and contact choices, plus each site's current ones when they're outside the lists. Both come
     * from the order's account (the selected organization).
     */
    private static void addOptions(OrderDetail detail, Id accountId, List<Order_Allocation__c> sites) {
        Set<Id> addressIds = new Set<Id>();
        for (Shipping_Address__c address : OrderAllocationDataService.getShippingAddresses(new Set<Id>{ accountId })) {
            detail.shippingAddresses.add(new Option(address.Id, formatAddress(address), null));
            addressIds.add(address.Id);
        }
        Set<Id> contactIds = new Set<Id>();
        if (accountId != null) {
            for (Contact contact : OrderAllocationDataService.getShipToContacts(accountId)) {
                detail.contacts.add(new Option(contact.Id, contact.Name, contact.Phone));
                contactIds.add(contact.Id);
            }
        }
        for (Order_Allocation__c site : sites) {
            if (site.Shipping_Address__c != null && addressIds.add(site.Shipping_Address__c)) {
                detail.shippingAddresses.add(new Option(site.Shipping_Address__c, formatAddress(site.Shipping_Address__r), null));
            }
            if (site.Ship_To_Contact__c != null && contactIds.add(site.Ship_To_Contact__c)) {
                detail.contacts.add(new Option(site.Ship_To_Contact__c, site.Ship_To_Contact__r.Name, site.Ship_To_Contact__r.Phone));
            }
        }
    }

    private static Order_Allocation_Request__c latestRequest(Blanket_Sales_Orders__c order) {
        List<Order_Allocation_Request__c> requests = order.Order_Allocation_Requests__r;
        return requests == null || requests.isEmpty() ? null : requests[0];
    }

    /** "Label — street, city, ST zip", skipping blank parts. */
    private static String formatAddress(Shipping_Address__c address) {
        String street = String.join(new List<String>{ address.Shipping_Street_1__c ?? '', address.Shipping_Street_2__c ?? '' }, ' ').trim();
        String stateZip = String.join(new List<String>{ address.Shipping_State__c ?? '', address.Shipping_Zip_Postal_Code__c ?? '' }, ' ').trim();
        List<String> parts = new List<String>();
        for (String part : new List<String>{ street, address.Shipping_City__c, stateZip }) {
            if (String.isNotBlank(part)) {
                parts.add(part);
            }
        }
        String line = String.join(parts, ', ');
        if (String.isBlank(address.Label__c)) {
            return line;
        }
        return String.isBlank(line) ? address.Label__c : address.Label__c + ' — ' + line;
    }

    /**
     * Order years left including the current one, from the order's Current_Year__c and
     * Total_Number_of_Years__c formulas. Single-year orders, and orders past their end date or whose
     * current year can't be worked out, count as 1 (allocate everything).
     */
    private static Integer yearsRemaining(Blanket_Sales_Orders__c order) {
        if (!order.Multi_Year__c || order.Total_Number_of_Years__c == null || !(order.Current_Year__c ?? '').isNumeric()) {
            return 1;
        }
        Integer remaining = order.Total_Number_of_Years__c.intValue() - Integer.valueOf(order.Current_Year__c) + 1;
        return Math.max(1, remaining);
    }

    /** Portal status for a request or site; raw processing and sync statuses show as Processing. */
    private static String portalStatus(String status) {
        if (status == null) {
            return STATUS_NOT_STARTED;
        }
        return SHOWN_STATUSES.contains(status) ? status : STATUS_PROCESSING;
    }

    /**
     * As in the order-allocation-demo: a submitted request (not Open or Cancelled) on an order with a shipment
     * status link (BSO.Shipment_Status__c, set for Closed Won, non-Depo orders) has shipped.
     */
    @TestVisible
    private static Boolean isShipped(String requestStatus, String shipmentStatusLink, String token) {
        Boolean submitted = requestStatus != null && requestStatus != REQUEST_STATUS_OPEN && requestStatus != REQUEST_STATUS_CANCELLED;
        return submitted && String.isNotBlank(shipmentStatusLink) && String.isNotBlank(token);
    }

    private static AuraHandledException newAuraException(String message, Exception cause) {
        AuraHandledException auraException = new AuraHandledException(message);
        auraException.setMessage(message);
        auraException.initCause(cause);
        return auraException;
    }

    /** One row on the Manage Orders list. */
    public class OrderSummary {
        @AuraEnabled public Id id;
        @AuraEnabled public String pqNumber;
        @AuraEnabled public String customerQuote;
        @AuraEnabled public String poNumber;
        @AuraEnabled public String program;
        @AuraEnabled public Date orderEndDate;
        @AuraEnabled public String allocationStatus;
        @AuraEnabled public Id accountId;
        @AuraEnabled public String accountName;
        /** Sites in the latest request (its Total_Order_Allocations__c); 0 when there's no request yet. */
        @AuraEnabled public Integer siteCount;
        @AuraEnabled public Datetime lastUpdated;
        /** Why Amplify has the order locked (read-only), or null. */
        @AuraEnabled public String lockReason;
        /** Quote token for the Shipment Status Page link; set only when the order shows as Shipped. */
        @AuraEnabled public String shipmentToken;

        /**
         * @param order Queried order with its latest request
         */
        public OrderSummary(Blanket_Sales_Orders__c order) {
            this.id = order.Id;
            this.pqNumber = order.PQ_Number__c;
            this.customerQuote = order.Customer_Quote_Number__c;
            this.poNumber = order.PO_Number__c;
            this.program = order.Program__c;
            this.orderEndDate = order.Order_End_Date__c;
            this.accountId = order.Account_Name__c;
            this.accountName = order.Account_Name_Text__c;
            this.lastUpdated = order.Latest_Portal_Update_Timestamp__c;
            this.lockReason = OrderAllocationDataService.getLockReason(order);
            Order_Allocation_Request__c request = latestRequest(order);
            this.siteCount = request?.Total_Order_Allocations__c?.intValue() ?? 0;
            String requestStatus = request?.Status__c;
            String token = order.Opportunity_Name__r?.Customer_Portal_Quote_Token__c;
            if (isShipped(requestStatus, order.Shipment_Status__c, token)) {
                this.allocationStatus = STATUS_SHIPPED;
                this.shipmentToken = token;
            } else {
                this.allocationStatus = portalStatus(requestStatus);
            }
        }
    }

    /** The allocation grid for one order. */
    public class OrderDetail {
        @AuraEnabled public OrderSummary order;
        /** True while the request is Open (or there's none yet) and Amplify hasn't locked the order. */
        @AuraEnabled public Boolean canEdit;
        /** When this was loaded; sent back on save so a later save by someone else is caught. */
        @AuraEnabled public Datetime loadedAt;
        /** A draft has been saved (Allocation_Status__c set), so the grid isn't pre-filled again. */
        @AuraEnabled public Boolean draftSaved;
        /** Delivery service level for sites added in the portal. */
        @AuraEnabled public String deliveryServiceLevel;
        /** Order years left including this one (1 for single-year orders); sets the first site's starting share. */
        @AuraEnabled public Integer yearsRemaining;
        @AuraEnabled public List<ProductRow> products = new List<ProductRow>();
        @AuraEnabled public List<SiteColumn> sites = new List<SiteColumn>();
        @AuraEnabled public List<QuantityCell> quantities = new List<QuantityCell>();
        @AuraEnabled public List<Option> shippingAddresses = new List<Option>();
        @AuraEnabled public List<Option> contacts = new List<Option>();

        /**
         * @param order Queried order with its latest request
         */
        public OrderDetail(Blanket_Sales_Orders__c order) {
            this.order = new OrderSummary(order);
            // No request yet ("Not started") is editable too: the first save creates an Open request
            Order_Allocation_Request__c request = latestRequest(order);
            this.canEdit = (request == null || request.Status__c == REQUEST_STATUS_OPEN) && this.order.lockReason == null;
            this.loadedAt = Datetime.now();
            this.draftSaved = order.Allocation_Status__c != null;
            this.deliveryServiceLevel = order.Delivery_Service_Level__c;
            this.yearsRemaining = yearsRemaining(order);
        }
    }

    /** One order line. Available includes what this request already holds, as in the original grid. */
    public class ProductRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public String isbn;
        @AuraEnabled public String program;
        @AuraEnabled public Decimal available;
        /** Lowest grade on the product (Pre K = -1, K = 0, then 1–12) for Sort by Grade; null when it has none. */
        @AuraEnabled public Integer gradeRank;

        /**
         * @param product Queried order line
         * @param savedQuantity Quantity this request's sites already hold
         */
        public ProductRow(Blanket_Sales_Order_Product__c product, Decimal savedQuantity) {
            this.id = product.Id;
            this.name = product.Product_Name__c;
            this.isbn = product.Product_ISBN__c ?? product.ISBN__c;
            this.program = product.Program__c;
            this.available = (product.Available_Quantity_Calculated__c ?? 0) + savedQuantity;
            this.gradeRank = gradeRank(product.Product_ID__r?.Grade_Level__c);
        }
    }

    /**
     * The lowest grade in a Product2.Grade_Level__c value (multi-select, ";"-separated). Values that aren't a
     * grade are ignored, so a product with no grade gets null and sorts last.
     */
    @TestVisible
    private static Integer gradeRank(String gradeLevels) {
        Integer lowest;
        for (String grade : (gradeLevels ?? '').split(';')) {
            Integer rank = GRADE_RANKS.get(grade.trim().toUpperCase());
            if (rank == null && grade.trim().isNumeric()) {
                rank = Integer.valueOf(grade.trim());
            }
            if (rank != null && (lowest == null || rank < lowest)) {
                lowest = rank;
            }
        }
        return lowest;
    }

    /** One site (Order_Allocation__c) column. */
    public class SiteColumn {
        @AuraEnabled public Id id;
        @AuraEnabled public String displayName;
        @AuraEnabled public String status;
        @AuraEnabled public Boolean editable;
        @AuraEnabled public Boolean configured;
        /** Site Details were saved (Confirmed_Date__c set); every site must be confirmed before submitting. */
        @AuraEnabled public Boolean confirmed;
        @AuraEnabled public String deliveryServiceLevel;
        @AuraEnabled public Id addressId;
        @AuraEnabled public String addressLabel;
        @AuraEnabled public Id contactId;
        @AuraEnabled public String contactPhone;
        @AuraEnabled public Date doNotDeliverBefore;
        @AuraEnabled public Date blackoutStart;
        @AuraEnabled public Date blackoutEnd;
        @AuraEnabled public Date fiscalYearEnd;
        @AuraEnabled public String roomOfChoice;
        @AuraEnabled public Decimal floorNumber;

        /**
         * @param site Queried site with its address and contact
         */
        public SiteColumn(Order_Allocation__c site) {
            this.id = site.Id;
            this.displayName = String.isBlank(site.Order_Allocation_Display_Name__c) ? site.Name : site.Order_Allocation_Display_Name__c;
            this.status = portalStatus(site.Status__c);
            this.editable = site.Order_Allocation_Editable__c;
            this.configured = site.Shipping_Address__c != null && site.Ship_To_Contact__c != null;
            this.confirmed = site.Confirmed_Date__c != null;
            this.deliveryServiceLevel = site.Delivery_Service_Level_Type__c;
            this.addressId = site.Shipping_Address__c;
            this.addressLabel = site.Shipping_Address__c == null ? null : formatAddress(site.Shipping_Address__r);
            this.contactId = site.Ship_To_Contact__c;
            this.contactPhone = site.Ship_To_Contact__r?.Phone;
            this.doNotDeliverBefore = site.Don_t_Deliver_Before__c;
            this.blackoutStart = site.Blackout_Start_Date__c;
            this.blackoutEnd = site.Blackout_End_Date__c;
            this.fiscalYearEnd = site.Fiscal_Year_Impact__c;
            this.roomOfChoice = site.Room_of_choice__c;
            this.floorNumber = site.Deliver_to_floor__c;
        }
    }

    /** Submit order outcome. When submitted is false, problems says what to fix (the draft is saved). */
    public class SubmitResult {
        @AuraEnabled public Boolean submitted;
        @AuraEnabled public List<String> problems;
        @AuraEnabled public OrderDetail detail;
    }

    /** Quantity of one order line at one site. */
    public class QuantityCell {
        @AuraEnabled public Id productId;
        @AuraEnabled public Id siteId;
        @AuraEnabled public Decimal quantity;

        /**
         * @param productId Blanket_Sales_Order_Product__c Id
         * @param siteId Order_Allocation__c Id
         * @param quantity Allocated quantity
         */
        public QuantityCell(Id productId, Id siteId, Decimal quantity) {
            this.productId = productId;
            this.siteId = siteId;
            this.quantity = quantity;
        }
    }

    /** A combobox choice; phone is set for contacts. */
    public class Option {
        @AuraEnabled public String value;
        @AuraEnabled public String label;
        @AuraEnabled public String phone;

        /**
         * @param value Record Id
         * @param label Text shown
         * @param phone Contact phone, or null
         */
        public Option(Id value, String label, String phone) {
            this.value = value;
            this.label = label;
            this.phone = phone;
        }
    }

    /** Thrown inside the controller when an order isn't on the user's list. */
    public class OrderAllocationException extends Exception {}
}
