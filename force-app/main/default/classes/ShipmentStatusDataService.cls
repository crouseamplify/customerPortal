/**
 * Queries for the Shipment Status Page (c/shipmentStatusPage). The page opens from a quote token link
 * (also for guests), so this runs in system mode and every query is limited to one quote number, like
 * OrderStatusController and the Community_Material_Status_v2 flow it replaces. Only
 * ShipmentStatusController should call this class.
 */
public without sharing class ShipmentStatusDataService {

    /** Same cutoff as the current page: older fulfillment records aren't shown. */
    private static final Datetime CREATED_CUTOFF = Datetime.newInstanceGmt(2023, 1, 1, 5, 0, 0);
    private static final String STATUS_UNKNOWN = 'UNKNOWN';
    private static final String SYNC_RECORD_NAME = 'Order and Fulfillment Data';
    private static final String SYNC_SOURCE = 'Netsuite';
    private static final Integer MAX_ROWS = 20000;

    /**
     * The opportunity for a quote number.
     * @param quoteNumber Opportunity.Quote_Number__c, e.g. "PQ 250812-462541"
     * @return The opportunity, or null when there is none
     */
    public static Opportunity getOpportunity(String quoteNumber) {
        List<Opportunity> opportunities = [
            SELECT Id, Quote_Number__c, PO__c, Account.Name
            FROM Opportunity
            WHERE Quote_Number__c = :quoteNumber
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT 1
        ];
        return opportunities.isEmpty() ? null : opportunities[0];
    }

    /**
     * Sales order items not yet fully shipped, as on the current page (the item's Portal_Status__c formula
     * is UNKNOWN once an item is fully shipped, or for licenses, services and shipping lines).
     * @param quoteNumber Opportunity.Quote_Number__c
     * @return Sales order items by location, delivery message and product
     */
    public static List<Fulfillment_Sales_Order_Item__c> getPreparingItems(String quoteNumber) {
        return [
            SELECT Id, Product_Name__c, Product_ISBN__c, Quantity_Ordered__c, Quantity_Fulfilled__c,
                Delivery_Date_Display_Message__c, Estimated_Delivery_Date_1__c, Estimated_Delivery_Date_2__c,
                Fulfillment_Sales_Order__r.Ship_To_School__c,
                Fulfillment_Sales_Order__r.Shipping_Street__c, Fulfillment_Sales_Order__r.Shipping_City__c,
                Fulfillment_Sales_Order__r.Shipping_State__c, Fulfillment_Sales_Order__r.Shipping_Postal_Code__c,
                Fulfillment_Sales_Order__r.Ship_To_Contact__c
            FROM Fulfillment_Sales_Order_Item__c
            WHERE Fulfillment_Sales_Order__r.Opportunity__r.Quote_Number__c = :quoteNumber
                AND CreatedDate >= :CREATED_CUTOFF
                AND Portal_Status__c != :STATUS_UNKNOWN
                AND (Product__c != null OR Parent_ISBN__c != null)
            WITH SYSTEM_MODE
            ORDER BY Fulfillment_Sales_Order__r.Ship_To_School__c, Estimated_Delivery_Date_1__c NULLS LAST, Product_Name__c
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Shipped and delivered lines with tracking numbers, as on the current page.
     * @param quoteNumber Opportunity.Quote_Number__c
     * @return Tracking lines by location, tracking number and product
     */
    public static List<Tracking_Information__c> getTrackingLines(String quoteNumber) {
        return [
            SELECT Id, Tracking_Number__c, Carrier__c, Tracking_Link_for_Portal__c, Portal_Status__c, Quantity__c,
                Order_Fulfillment_Item__r.FSO_Product_Name__c, Order_Fulfillment_Item__r.FSO_Product_ISBN__c,
                Fulfillment__r.Shipment_Date__c, Fulfillment__r.Date_Delivered__c, Fulfillment__r.Ship_to_Account__c, Fulfillment__r.Shipping_Street__c,
                Fulfillment__r.Shipping_City__c, Fulfillment__r.Shipping_State__c, Fulfillment__r.Shipping_Postal_Code__c,
                Fulfillment__r.Ship_to_Contact__c
            FROM Tracking_Information__c
            WHERE Fulfillment__r.Opportunity__r.Quote_Number__c = :quoteNumber
                AND CreatedDate >= :CREATED_CUTOFF
                AND Portal_Status__c != :STATUS_UNKNOWN
            WITH SYSTEM_MODE
            ORDER BY Fulfillment__r.Ship_to_Account__c, Tracking_Number__c NULLS LAST, Order_Fulfillment_Item__r.FSO_Product_Name__c
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * When order and fulfillment data last synced from NetSuite ("Data last updated").
     * @return Last sync time, or null
     */
    public static Datetime getLastSynced() {
        List<Integration_Data_Sync__c> syncs = [
            SELECT Date_and_Time_Last_Synced__c
            FROM Integration_Data_Sync__c
            WHERE Name = :SYNC_RECORD_NAME AND Source_System__c = :SYNC_SOURCE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return syncs.isEmpty() ? null : syncs[0].Date_and_Time_Last_Synced__c;
    }
}
