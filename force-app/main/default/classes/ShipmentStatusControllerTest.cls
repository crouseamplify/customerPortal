@IsTest
private class ShipmentStatusControllerTest {

    private static final String PO_NUMBER = 'PO-7781';
    private static final String NORTH = 'North Elementary';
    private static final String SOUTH = 'South Middle';
    private static final String TRACKING_DELIVERED = '1Z0000000000000001';
    private static final String TRACKING_SHIPPED = '1Z0000000000000002';
    private static final Datetime LAST_SYNCED = Datetime.newInstanceGmt(2026, 12, 1, 15, 30, 0);

    @TestSetup
    static void setupData() {
        Account account = new Account(Name = 'Shipment Status Test District');
        insert account;
        Product2 reader = new Product2(Name = 'Reader A', ProductCode = 'RA-1', ISBN__c = '9780000000011');
        Product2 guide = new Product2(Name = 'Teacher Guide', ProductCode = 'TG-1', ISBN__c = '9780000000022');
        insert new List<Product2>{ reader, guide };
        Opportunity opportunity = new Opportunity(AccountId = account.Id, Name = 'Shipment Status Test', StageName = 'Discovery',
            CloseDate = Date.today(), PO__c = PO_NUMBER);
        insert opportunity;
        insert new Integration_Data_Sync__c(Name = 'Order and Fulfillment Data', Source_System__c = 'Netsuite',
            Date_and_Time_Last_Synced__c = LAST_SYNCED);

        Fulfillment_Sales_Order__c salesOrder = new Fulfillment_Sales_Order__c(Name = 'SO-1', Opportunity__c = opportunity.Id,
            Ship_To_School__c = NORTH, Ship_To_Contact__c = 'Pat Lee', Shipping_Street__c = '1 North St',
            Shipping_City__c = 'Oakland', Shipping_State__c = 'CA', Shipping_Postal_Code__c = '94601',
            Status__c = 'Partially Fulfilled');
        insert salesOrder;
        Fulfillment_Sales_Order_Item__c partlyShipped = new Fulfillment_Sales_Order_Item__c(Name = 'I-1',
            Fulfillment_Sales_Order__c = salesOrder.Id, Product__c = reader.Id, Quantity_Ordered__c = 30,
            Quantity_Fulfilled__c = 10, Estimated_Delivery_Date_1__c = Date.newInstance(2026, 9, 24),
            Estimated_Delivery_Date_2__c = Date.newInstance(2026, 10, 9));
        Fulfillment_Sales_Order_Item__c notShipped = new Fulfillment_Sales_Order_Item__c(Name = 'I-2',
            Fulfillment_Sales_Order__c = salesOrder.Id, Product__c = guide.Id, Quantity_Ordered__c = 2,
            Quantity_Fulfilled__c = 0, Estimated_Delivery_Date_1__c = Date.newInstance(2026, 9, 24),
            Estimated_Delivery_Date_2__c = Date.newInstance(2026, 10, 9));
        Fulfillment_Sales_Order_Item__c fullyShipped = new Fulfillment_Sales_Order_Item__c(Name = 'I-3',
            Fulfillment_Sales_Order__c = salesOrder.Id, Product__c = guide.Id, Quantity_Ordered__c = 5,
            Quantity_Fulfilled__c = 5);
        insert new List<Fulfillment_Sales_Order_Item__c>{ partlyShipped, notShipped, fullyShipped };

        Order_Fulfillment__c delivered = newFulfillment(opportunity.Id, salesOrder.Id, NORTH, 'Delivered');
        Order_Fulfillment__c inTransit = newFulfillment(opportunity.Id, salesOrder.Id, SOUTH, 'In Transit');
        insert new List<Order_Fulfillment__c>{ delivered, inTransit };
        Order_Fulfillment_Items__c deliveredItem = new Order_Fulfillment_Items__c(Order_Fulfillment__c = delivered.Id,
            Fulfillment_Sales_Order_Item__c = partlyShipped.Id, Ordered_Quantity__c = 30);
        Order_Fulfillment_Items__c shippedItem = new Order_Fulfillment_Items__c(Order_Fulfillment__c = inTransit.Id,
            Fulfillment_Sales_Order_Item__c = fullyShipped.Id, Ordered_Quantity__c = 5);
        insert new List<Order_Fulfillment_Items__c>{ deliveredItem, shippedItem };
        insert new List<Tracking_Information__c>{
            new Tracking_Information__c(Fulfillment__c = delivered.Id, Order_Fulfillment_Item__c = deliveredItem.Id,
                Tracking_Number__c = TRACKING_DELIVERED, Carrier__c = 'UPS GROUND', Carrier_Code__c = 'UPS', Quantity__c = 10),
            new Tracking_Information__c(Fulfillment__c = inTransit.Id, Order_Fulfillment_Item__c = shippedItem.Id,
                Tracking_Number__c = TRACKING_SHIPPED, Carrier__c = 'UPS GROUND', Carrier_Code__c = 'UPS', Quantity__c = 3),
            new Tracking_Information__c(Fulfillment__c = inTransit.Id, Order_Fulfillment_Item__c = shippedItem.Id,
                Tracking_Number__c = TRACKING_SHIPPED, Carrier__c = 'UPS GROUND', Carrier_Code__c = 'UPS', Quantity__c = 2)
        };
    }

    private static Order_Fulfillment__c newFulfillment(Id opportunityId, Id salesOrderId, String location, String overallStatus) {
        return new Order_Fulfillment__c(Name = 'F-' + location, Opportunity__c = opportunityId,
            Fulfillment_Sales_Order__c = salesOrderId, Ship_to_Account__c = location, Ship_to_Contact__c = 'Sam Diaz',
            Shipping_Street__c = '9 ' + location, Shipping_City__c = 'Oakland', Shipping_State__c = 'CA',
            Shipping_Postal_Code__c = '94602', Overall_Shipment_Status__c = overallStatus, Status__c = 'Shipped',
            Shipment_Date__c = Date.newInstance(2026, 8, 20));
    }

    /** Builds a token the page's decode reads back as the quote number (the inverse of toQuoteNumber). */
    private static String toToken(String quoteNumber) {
        String digits = quoteNumber.remove('PQ ').remove('-');
        List<String> token = '0000000000000000000000'.split('');
        List<Integer> positions = new List<Integer>{ 2, 3, 4, 17, 18, 19, 12, 13, 14, 7, 8, 9 };
        for (Integer index = 0; index < positions.size(); index++) {
            token[positions[index]] = digits.substring(index, index + 1);
        }
        return String.join(token, '');
    }

    private static ShipmentStatusController.ShipmentStatus loadStatus() {
        Opportunity opportunity = [SELECT Quote_Number__c FROM Opportunity LIMIT 1];
        Test.startTest();
        ShipmentStatusController.ShipmentStatus status = ShipmentStatusController.getShipmentStatus(toToken(opportunity.Quote_Number__c));
        Test.stopTest();
        return status;
    }

    private static ShipmentStatusController.Location findLocation(ShipmentStatusController.ShipmentStatus status, String name) {
        for (ShipmentStatusController.Location location : status.locations) {
            if (location.name == name) {
                return location;
            }
        }
        Assert.fail('Location missing: ' + name);
        return null;
    }

    @IsTest
    static void shouldDecodeQuoteNumber_WhenTokenIsValid() {
        Assert.areEqual('PQ 261106-585559', ShipmentStatusController.toQuoteNumber('0426179559435853110605'),
            'Token should decode the same way as the Community_Material_Status_v2 flow');
    }

    @IsTest
    static void shouldReturnHeader_WhenTokenMatchesQuote() {
        ShipmentStatusController.ShipmentStatus status = loadStatus();

        Opportunity opportunity = [SELECT Quote_Number__c FROM Opportunity LIMIT 1];
        Assert.isTrue(status.found, 'Quote should be found');
        Assert.areEqual(opportunity.Quote_Number__c, status.quoteNumber, 'Quote number');
        Assert.areEqual('Shipment Status Test District', status.accountName, 'Account name');
        Assert.areEqual(PO_NUMBER, status.customerPo, 'Customer PO');
        Assert.areEqual(LAST_SYNCED, status.lastUpdated, 'Last updated comes from the NetSuite sync record');
        Assert.areEqual(2, status.locations.size(), 'One location per ship-to school');
    }

    @IsTest
    static void shouldGroupPreparingItems_ByDeliveryMessage() {
        ShipmentStatusController.Location north = findLocation(loadStatus(), NORTH);

        ShipmentStatusController.Delivery preparing = north.deliveries[0];
        Assert.areEqual('Preparing', preparing.status, 'Items not fully shipped are in preparation');
        Assert.areEqual(2, preparing.lines.size(), 'Fully shipped items are left out');
        Assert.areEqual(20, preparing.lines[0].quantity, 'Quantity is what is still to ship (30 ordered - 10 shipped)');
        Assert.areEqual(Date.newInstance(2026, 10, 9), preparing.estimatedEnd, 'Estimated window end');
        Assert.areEqual('1 North St', north.street, 'Address comes from the sales order');
        Assert.areEqual('Pat Lee', north.contact, 'Contact comes from the sales order');
    }

    @IsTest
    static void shouldMarkShipmentDelivered_WhenFulfillmentDelivered() {
        ShipmentStatusController.Location north = findLocation(loadStatus(), NORTH);

        ShipmentStatusController.Delivery shipment = north.deliveries[1];
        Assert.areEqual('Delivered', shipment.status, 'Delivered fulfillment');
        Assert.areEqual(TRACKING_DELIVERED, shipment.trackingNumber, 'Tracking number');
        Assert.areEqual('UPS GROUND', shipment.carrier, 'Carrier');
        Assert.areEqual(Date.newInstance(2026, 8, 20), shipment.shipDate, 'Ship date');
        Assert.isTrue(shipment.trackingUrl.contains(TRACKING_DELIVERED), 'Tracking link includes the tracking number');
        Assert.areEqual(10, shipment.lines[0].quantity, 'Shipped quantity');
        Assert.areEqual('Reader A', shipment.lines[0].product, 'Product name');
    }

    @IsTest
    static void shouldGroupTrackingLines_ByTrackingNumber() {
        ShipmentStatusController.Location south = findLocation(loadStatus(), SOUTH);

        Assert.areEqual(1, south.deliveries.size(), 'Lines with one tracking number are one shipment');
        Assert.areEqual('Shipped', south.deliveries[0].status, 'Not yet delivered shows as Shipped');
        Assert.areEqual(2, south.deliveries[0].lines.size(), 'Both tracking lines are in the shipment');
        Assert.areEqual('9 South Middle', south.street, 'Address comes from the fulfillment');
    }

    @IsTest
    static void shouldReturnNotFound_WhenTokenBlank() {
        Test.startTest();
        ShipmentStatusController.ShipmentStatus status = ShipmentStatusController.getShipmentStatus(' ');
        Test.stopTest();

        Assert.isFalse(status.found, 'Blank token finds nothing');
        Assert.isTrue(status.locations.isEmpty(), 'No locations');
    }

    @IsTest
    static void shouldReturnNotFound_WhenTokenNotNumeric() {
        Test.startTest();
        ShipmentStatusController.ShipmentStatus status = ShipmentStatusController.getShipmentStatus('abc\' OR Name != \'');
        Test.stopTest();

        Assert.isFalse(status.found, 'Only numeric tokens are decoded');
    }

    @IsTest
    static void shouldReturnNotFound_WhenNoQuoteMatches() {
        Test.startTest();
        ShipmentStatusController.ShipmentStatus status = ShipmentStatusController.getShipmentStatus(toToken('PQ 999999-999999'));
        Test.stopTest();

        Assert.isFalse(status.found, 'Unknown quote finds nothing');
    }

    @IsTest
    static void shouldNameLocation_WhenShipToBlank() {
        update new Order_Fulfillment__c(Id = [SELECT Id FROM Order_Fulfillment__c WHERE Ship_to_Account__c = :SOUTH].Id,
            Ship_to_Account__c = null);

        ShipmentStatusController.ShipmentStatus status = loadStatus();

        findLocation(status, 'Location not specified');
    }
}
