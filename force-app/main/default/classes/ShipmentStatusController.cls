/**
 * Shipment Status Page data (c/shipmentStatusPage). The page opens from the quote token link
 * (/shipment-status?token=…) that orders, emails and the Order Allocation Manager already use, so guests
 * and portal users both reach it. The token decodes to the opportunity's quote number, the same way as the
 * Community_Material_Status_v2 flow; anyone with the link sees that one quote's deliveries, as today.
 *
 * Deliveries are grouped by location: items still being prepared by their estimated delivery message, and
 * shipped items by tracking number.
 */
public with sharing class ShipmentStatusController {

    private static final String LOAD_ERROR = 'We couldn’t load this shipment status. Refresh the page or contact Customer Care.';
    private static final String STATUS_PREPARING = 'Preparing';
    private static final String STATUS_DELIVERED = 'Delivered';
    private static final String STATUS_SHIPPED = 'Shipped';
    private static final Pattern TOKEN_PATTERN = Pattern.compile('\\d{20,}');

    /**
     * Shipment status for the quote behind a token.
     * @param token The token query parameter (Opportunity.Customer_Portal_Quote_Token__c)
     * @return The quote's locations and deliveries; found is false when the token matches no quote
     * @throws AuraHandledException with a user-friendly message when loading fails
     * @example
     * ShipmentStatusController.ShipmentStatus status = ShipmentStatusController.getShipmentStatus('0426179559435853110605');
     */
    @AuraEnabled
    public static ShipmentStatus getShipmentStatus(String token) {
        try {
            ShipmentStatus status = new ShipmentStatus();
            String quoteNumber = toQuoteNumber(token);
            Opportunity opportunity = quoteNumber == null ? null : ShipmentStatusDataService.getOpportunity(quoteNumber);
            if (opportunity == null) {
                return status;
            }
            status.found = true;
            status.quoteNumber = opportunity.Quote_Number__c;
            status.accountName = opportunity.Account?.Name;
            status.customerPo = opportunity.PO__c;
            status.lastUpdated = ShipmentStatusDataService.getLastSynced();
            Map<String, Location> locationsByName = new Map<String, Location>();
            addPreparing(locationsByName, ShipmentStatusDataService.getPreparingItems(quoteNumber));
            addShipments(locationsByName, ShipmentStatusDataService.getTrackingLines(quoteNumber));
            status.locations = locationsByName.values();
            return status;
        } catch (Exception e) {
            AuraHandledException auraException = new AuraHandledException(LOAD_ERROR);
            auraException.setMessage(LOAD_ERROR);
            auraException.initCause(e);
            throw auraException;
        }
    }

    /**
     * Decodes a quote token to a quote number, as in the Community_Material_Status_v2 flow:
     * "PQ " + MID(t,3,3) + MID(t,18,3) + "-" + MID(t,13,3) + MID(t,8,3).
     * @return The quote number, or null when the token isn't a quote token
     */
    @TestVisible
    private static String toQuoteNumber(String token) {
        if (String.isBlank(token) || !TOKEN_PATTERN.matcher(token.trim()).matches()) {
            return null;
        }
        String digits = token.trim();
        return 'PQ ' + digits.mid(2, 3) + digits.mid(17, 3) + '-' + digits.mid(12, 3) + digits.mid(7, 3);
    }

    /** Adds items still being prepared, one delivery per location and estimated delivery message. */
    private static void addPreparing(Map<String, Location> locationsByName, List<Fulfillment_Sales_Order_Item__c> items) {
        for (Fulfillment_Sales_Order_Item__c item : items) {
            Fulfillment_Sales_Order__c salesOrder = item.Fulfillment_Sales_Order__r;
            Location location = getLocation(locationsByName, salesOrder.Ship_To_School__c);
            location.setAddress(salesOrder.Shipping_Street__c, salesOrder.Shipping_City__c, salesOrder.Shipping_State__c,
                salesOrder.Shipping_Postal_Code__c, salesOrder.Ship_To_Contact__c);
            Delivery delivery = location.getDelivery('prep:' + item.Delivery_Date_Display_Message__c);
            if (delivery.status == null) {
                delivery.status = STATUS_PREPARING;
                delivery.estimatedStart = item.Estimated_Delivery_Date_1__c;
                delivery.estimatedEnd = item.Estimated_Delivery_Date_2__c;
            }
            Decimal toShip = (item.Quantity_Ordered__c ?? 0) - (item.Quantity_Fulfilled__c ?? 0);
            delivery.lines.add(new Line(item.Product_ISBN__c, item.Product_Name__c, toShip));
        }
    }

    /** Adds shipped and delivered lines, one delivery per location and tracking number. */
    private static void addShipments(Map<String, Location> locationsByName, List<Tracking_Information__c> trackingLines) {
        for (Tracking_Information__c tracking : trackingLines) {
            Order_Fulfillment__c fulfillment = tracking.Fulfillment__r;
            Location location = getLocation(locationsByName, fulfillment.Ship_to_Account__c);
            location.setAddress(fulfillment.Shipping_Street__c, fulfillment.Shipping_City__c, fulfillment.Shipping_State__c,
                fulfillment.Shipping_Postal_Code__c, fulfillment.Ship_to_Contact__c);
            Delivery delivery = location.getDelivery('ship:' + tracking.Tracking_Number__c);
            if (delivery.status == null) {
                delivery.status = tracking.Portal_Status__c == STATUS_DELIVERED ? STATUS_DELIVERED : STATUS_SHIPPED;
                delivery.trackingNumber = tracking.Tracking_Number__c;
                delivery.trackingUrl = tracking.Tracking_Link_for_Portal__c;
                delivery.carrier = tracking.Carrier__c;
                delivery.shipDate = fulfillment.Shipment_Date__c;
                delivery.deliveredDate = fulfillment.Date_Delivered__c;
            }
            delivery.lines.add(new Line(
                tracking.Order_Fulfillment_Item__r?.FSO_Product_ISBN__c,
                tracking.Order_Fulfillment_Item__r?.FSO_Product_Name__c,
                tracking.Quantity__c ?? 0
            ));
        }
    }

    private static Location getLocation(Map<String, Location> locationsByName, String name) {
        String locationName = String.isBlank(name) ? 'Location not specified' : name;
        if (!locationsByName.containsKey(locationName)) {
            locationsByName.put(locationName, new Location(locationName));
        }
        return locationsByName.get(locationName);
    }

    /** The page's data. */
    public class ShipmentStatus {
        @AuraEnabled public Boolean found = false;
        @AuraEnabled public String quoteNumber;
        @AuraEnabled public String accountName;
        @AuraEnabled public String customerPo;
        @AuraEnabled public Datetime lastUpdated;
        @AuraEnabled public List<Location> locations = new List<Location>();
    }

    /** One delivery location (ship-to school). */
    public class Location {
        @AuraEnabled public String name;
        @AuraEnabled public String street;
        @AuraEnabled public String city;
        @AuraEnabled public String state;
        @AuraEnabled public String postalCode;
        @AuraEnabled public String contact;
        @AuraEnabled public List<Delivery> deliveries = new List<Delivery>();
        private Map<String, Delivery> deliveriesByKey = new Map<String, Delivery>();

        Location(String name) {
            this.name = name;
        }

        /** Keeps the first address and contact found for the location. */
        void setAddress(String street, String city, String state, String postalCode, String contact) {
            if (String.isBlank(this.street) && String.isNotBlank(street)) {
                this.street = street;
                this.city = city;
                this.state = state;
                this.postalCode = postalCode;
            }
            this.contact = String.isBlank(this.contact) ? contact : this.contact;
        }

        Delivery getDelivery(String key) {
            if (!deliveriesByKey.containsKey(key)) {
                Delivery delivery = new Delivery(name + '|' + key);
                deliveriesByKey.put(key, delivery);
                deliveries.add(delivery);
            }
            return deliveriesByKey.get(key);
        }
    }

    /** A shipment (tracking number) or a group of items in preparation. */
    public class Delivery {
        @AuraEnabled public String key;
        @AuraEnabled public String status;
        @AuraEnabled public String trackingNumber;
        @AuraEnabled public String trackingUrl;
        @AuraEnabled public String carrier;
        @AuraEnabled public Date shipDate;
        @AuraEnabled public Date deliveredDate;
        @AuraEnabled public Date estimatedStart;
        @AuraEnabled public Date estimatedEnd;
        @AuraEnabled public List<Line> lines = new List<Line>();

        Delivery(String key) {
            this.key = key;
        }
    }

    /** A product line in a delivery. Quantity is shipped units, or units still to ship while preparing. */
    public class Line {
        @AuraEnabled public String isbn;
        @AuraEnabled public String product;
        @AuraEnabled public Decimal quantity;

        Line(String isbn, String product, Decimal quantity) {
            this.isbn = isbn;
            this.product = product;
            this.quantity = quantity;
        }
    }
}
