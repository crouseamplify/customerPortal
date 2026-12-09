/**
 * LWC controller for the portal Shipping Addresses components (list, add, edit, complete).
 * Ports the logic of the CALM Portal View, Add New and Edit Shipping Addresses flows.
 *
 * Data access is delegated to ShippingAddressDataService, which runs without sharing because the
 * flows run in system mode: portal users have no Order_Allocation__c access and both objects are
 * Private externally, and permissions can't be widened because of how Affiliation-based sharing
 * works. That service limits every read and write to one account the user picks: their contact's
 * account or an affiliated account (checked on every call).
 *
 * @example
 * List<ShippingAddressController.ShippingAddressRow> rows = ShippingAddressController.getAddresses();
 */
public with sharing class ShippingAddressController {

    private static final String YES = 'Yes';
    private static final String NO = 'No';
    private static final Integer MAX_BUILDING_NAME = 30;
    private static final Integer MAX_FLIGHTS_OF_STAIRS = 10;
    private static final Integer MAX_HOURS = 45;
    private static final Integer MAX_VAT_ID = 25;
    private static final Set<String> US_COUNTRY_VALUES = new Set<String>{ 'united states', 'us', 'usa' };
    private static final String GENERIC_ERROR = 'Something went wrong while saving the shipping address. Please try again or contact Support.';

    /** Portal_Analytics__c Page_Name__c for this section. */
    private static final String TRACKING_PAGE_NAME = 'Shipping addresses';

    /**
     * Tracking events (docs/superpowers/specs/2026-12-09-portal-lwc-tracking-design.md). VIEWED is a
     * one-off event; ADD_STARTED and EDIT_STARTED start a task that the save methods complete.
     */
    public enum TrackingEvent { VIEWED, ADD_STARTED, EDIT_STARTED, CREATED, EDITED, EDITED_ALLOCATIONS_UPDATED, DEACTIVATED }

    /**
     * Accounts the user can pick: their own account first (the default), then every affiliated account.
     * @param testUserId TESTING ONLY: Test User ID from the component properties (see PortalTestUser), or blank
     * @return Account choices; empty when the user has no contact
     */
    @AuraEnabled
    public static List<AccountOption> getAccountOptions(String testUserId) {
        try {
            ShippingAddressDataService.useTestUser(testUserId);
            return ShippingAddressDataService.getAccountOptions();
        } catch (Exception error) {
            throw toAuraException(error);
        }
    }

    /**
     * Returns the active, current shipping addresses on the selected account.
     * @return Rows sorted by building name; empty list when none.
     * @param accountId Account picked in the component (blank = the user's own account)
     * @param testUserId TESTING ONLY: Test User ID from the component properties (see PortalTestUser), or blank
     */
    @AuraEnabled
    public static List<ShippingAddressRow> getAddresses(Id accountId, String testUserId) {
        try {
            useScope(accountId, testUserId);
            List<Shipping_Address__c> addresses = ShippingAddressDataService.getAddressesInScope();
            Set<Id> addressIds = new Map<Id, Shipping_Address__c>(addresses).keySet();
            Map<Id, Integer> openCountById = ShippingAddressDataService.countOpenAllocations(addressIds);
            List<ShippingAddressRow> rows = new List<ShippingAddressRow>();
            for (Shipping_Address__c address : addresses) {
                rows.add(new ShippingAddressRow(address, openCountById.get(address.Id) ?? 0));
            }
            return rows;
        } catch (Exception error) {
            throw toAuraException(error);
        }
    }

    /**
     * Returns one shipping address for the edit and complete views.
     * @param addressId Shipping_Address__c Id
     * @return The address row, including its open order allocation count
     * @throws AuraHandledException when the address isn't available to the user
     * @param accountId Account picked in the component (blank = the user's own account)
     * @param testUserId TESTING ONLY: Test User ID from the component properties (see PortalTestUser), or blank
     */
    @AuraEnabled
    public static ShippingAddressRow getAddress(Id addressId, Id accountId, String testUserId) {
        try {
            useScope(accountId, testUserId);
            Shipping_Address__c address = ShippingAddressDataService.getAddressInScope(addressId);
            Integer openCount = ShippingAddressDataService.countOpenAllocations(new Set<Id>{ address.Id }).get(address.Id) ?? 0;
            return new ShippingAddressRow(address, openCount);
        } catch (Exception error) {
            throw toAuraException(error);
        }
    }

    /**
     * Picklist choices for the details form, read from the field definitions so the form stays in step
     * with the picklists (and doesn't depend on the portal user's field-level access).
     * @return Map with 'locationTypes' and 'deliveryDays', each a list of values in picklist order
     */
    @AuraEnabled(cacheable=true)
    public static Map<String, List<String>> getFormOptions() {
        return new Map<String, List<String>>{
            'locationTypes' => ShippingAddressDataService.getLocationTypes(),
            'deliveryDays' => ShippingAddressDataService.getDeliveryDays()
        };
    }

    /**
     * Records a tracking event when the list shows (VIEWED) or Add/Edit opens (ADD_STARTED, EDIT_STARTED).
     * Tracking never blocks the user: failures return null.
     * @param context Browser details from c/portalTracking
     * @param eventName VIEWED, ADD_STARTED or EDIT_STARTED
     * @param addressId Address being edited (EDIT_STARTED only), or null
     * @param accountId Account picked in the component (blank = the user's own account)
     * @param testUserId TESTING ONLY: Test User ID from the component properties (see PortalTestUser), or blank
     * @return Tracking event Id to pass to the save methods, or null
     */
    @AuraEnabled
    public static Id startTracking(PortalTrackingService.TrackingContext context, String eventName, Id addressId, Id accountId, String testUserId) {
        try {
            TrackingEvent event = TrackingEvent.valueOf(eventName);
            if (event == TrackingEvent.VIEWED) {
                return PortalTrackingService.logEvent(context, TRACKING_PAGE_NAME, trackingLabel(event));
            }
            Portal_Analytics__c related = null;
            if (event == TrackingEvent.EDIT_STARTED && addressId != null) {
                useScope(accountId, testUserId);
                related = new Portal_Analytics__c(Shipping_Address__c = ShippingAddressDataService.getAddressInScope(addressId).Id);
            } else if (event != TrackingEvent.ADD_STARTED) {
                return null;
            }
            return PortalTrackingService.startTask(context, TRACKING_PAGE_NAME, trackingLabel(event), related);
        } catch (Exception error) {
            // Tracking is best-effort (including an unknown event name or an address out of scope).
            return null;
        }
    }

    /**
     * Creates a new shipping address on the running user's account (Add flow).
     * @param input Verified address plus site details
     * @param trackingEventId Tracking event from startTracking (optional)
     * @param accountId Account picked in the component (blank = the user's own account)
     * @return Id of the new Shipping_Address__c
     * @param testUserId TESTING ONLY: Test User ID from the component properties (see PortalTestUser), or blank
     */
    @AuraEnabled
    public static Id createAddress(NewAddressInput input, Id trackingEventId, Id accountId, String testUserId) {
        try {
            useScope(accountId, testUserId);
            validateNewAddress(input);
            Shipping_Address__c address = new Shipping_Address__c(
                Account_Name__c = ShippingAddressDataService.getSelectedAccountId(),
                Shipping_Street_1__c = input.street1,
                Shipping_Street_2__c = input.street2,
                Shipping_City__c = input.city,
                Shipping_State__c = input.state,
                Shipping_Zip_Postal_Code__c = input.postalCode,
                Shipping_Country__c = input.country,
                // The org stores these two swapped: AddressStatusShipping__c holds the verified date and
                // LastVerifiedShipping__c holds the status. Kept as the Add flow writes them.
                AddressStatusShipping__c = input.verifiedDate,
                LastVerifiedShipping__c = input.verificationStatus,
                Created_on_Behalf_of_Customer__c = false
            );
            applyDetails(address, input.details);
            Id addressId = ShippingAddressDataService.insertAddress(address);
            endTracking(trackingEventId, TrackingEvent.CREATED, addressId);
            return addressId;
        } catch (Exception error) {
            throw toAuraException(error);
        }
    }

    /**
     * Saves site details for an existing address (Edit flow). If any order allocation uses the address,
     * a copy is created with the new details, the original points to it, and open allocations move to it.
     * Otherwise the address is updated in place.
     * @param addressId Shipping_Address__c Id
     * @param details Site details from the form
     * @param trackingEventId Tracking event from startTracking (optional)
     * @param accountId Account picked in the component (blank = the user's own account)
     * @return Result with the Id now in use and how many open allocations were moved
     * @param testUserId TESTING ONLY: Test User ID from the component properties (see PortalTestUser), or blank
     */
    @AuraEnabled
    public static SaveResult saveDetails(Id addressId, SiteDetails details, Id trackingEventId, Id accountId, String testUserId) {
        try {
            useScope(accountId, testUserId);
            Shipping_Address__c original = ShippingAddressDataService.getAddressInScope(addressId);
            validateDetails(details, requiresVat(original.Shipping_Country__c));
            Shipping_Address__c updated = new Shipping_Address__c(Id = original.Id);
            applyDetails(updated, details);
            SaveResult result = ShippingAddressDataService.saveDetails(original, updated);
            endTracking(
                trackingEventId,
                result.wasCopied ? TrackingEvent.EDITED_ALLOCATIONS_UPDATED : TrackingEvent.EDITED,
                original.Id
            );
            return result;
        } catch (Exception error) {
            throw toAuraException(error);
        }
    }

    /**
     * Deactivates an address so it no longer appears or can be used on new orders.
     * Matches the Edit flow: deactivation updates the record in place, never copies it.
     * @param addressId Shipping_Address__c Id
     * @param trackingEventId Tracking event from startTracking (optional)
     * @param accountId Account picked in the component (blank = the user's own account)
     * @param testUserId TESTING ONLY: Test User ID from the component properties (see PortalTestUser), or blank
     */
    @AuraEnabled
    public static void deactivateAddress(Id addressId, Id trackingEventId, Id accountId, String testUserId) {
        try {
            useScope(accountId, testUserId);
            Shipping_Address__c address = ShippingAddressDataService.getAddressInScope(addressId);
            ShippingAddressDataService.deactivate(address.Id);
            endTracking(trackingEventId, TrackingEvent.DEACTIVATED, address.Id);
        } catch (Exception error) {
            throw toAuraException(error);
        }
    }

    /**
     * VAT ID is asked only for addresses outside the US (same rule as the flows).
     * @param country Shipping country
     * @return True when a VAT ID is required
     */
    public static Boolean requiresVat(String country) {
        return String.isNotBlank(country) && !US_COUNTRY_VALUES.contains(country.trim().toLowerCase());
    }

    private static void validateNewAddress(NewAddressInput input) {
        if (input == null || String.isBlank(input.street1) || String.isBlank(input.city) || String.isBlank(input.country)) {
            throw new ShippingAddressException('Verify the address before saving.');
        }
        validateDetails(input.details, requiresVat(input.country));
    }

    private static void validateDetails(SiteDetails details, Boolean vatRequired) {
        if (details == null) {
            throw new ShippingAddressException('Answer the required questions before saving.');
        }
        List<String> problems = new List<String>();
        requireText(problems, details.buildingName, MAX_BUILDING_NAME, 'Building name');
        requireText(problems, details.flightsOfStairs, MAX_FLIGHTS_OF_STAIRS, 'Flights of stairs');
        requireText(problems, details.hours, MAX_HOURS, 'Delivery hours');
        if (!new Set<String>(ShippingAddressDataService.getLocationTypes()).contains(details.locationType)) {
            problems.add('Delivery location type is required.');
        }
        requireYesNo(problems, details.palletsAtGround, 'Pallets at ground level');
        requireYesNo(problems, details.loadingDock, 'Loading dock');
        requireYesNo(problems, details.elevator, 'Elevator');
        if (details.loadingDock == YES) {
            requireYesNo(problems, details.palletJack, 'Forklift or pallet jack');
        }
        if (details.deliveryDays == null || details.deliveryDays.isEmpty()
            || !new Set<String>(ShippingAddressDataService.getDeliveryDays()).containsAll(details.deliveryDays)) {
            problems.add('Select at least one delivery day.');
        }
        if (vatRequired) {
            requireText(problems, details.vatId, MAX_VAT_ID, 'VAT ID');
        }
        if (!problems.isEmpty()) {
            throw new ShippingAddressException(String.join(problems, ' '));
        }
    }

    private static void requireText(List<String> problems, String value, Integer maxLength, String label) {
        if (String.isBlank(value)) {
            problems.add(label + ' is required.');
            return;
        }
        if (value.length() > maxLength) {
            problems.add(label + ' must be ' + maxLength + ' characters or fewer.');
        }
    }

    private static void requireYesNo(List<String> problems, String value, String label) {
        if (value != YES && value != NO) {
            problems.add(label + ' is required.');
        }
    }

    /**
     * Copies form answers onto the record, including the flows' derived fields:
     * lift gate is required only without a loading dock, and no dock means no pallet jack.
     */
    private static void applyDetails(Shipping_Address__c address, SiteDetails details) {
        address.Label__c = details.buildingName.trim();
        address.Delivery_Location_Type__c = details.locationType;
        address.Can_Entryway_Receive_Pallets__c = details.palletsAtGround;
        address.High_Loading_Dock__c = details.loadingDock;
        address.Pallet_Jack__c = details.loadingDock == NO ? NO : details.palletJack;
        address.Lift_Gate_Required__c = details.loadingDock == YES ? NO : YES;
        address.Elevator_to_Move_Pallets__c = details.elevator;
        address.Flights_of_Stairs__c = details.flightsOfStairs.trim();
        address.Days_of_Operation__c = String.join(details.deliveryDays, ';');
        address.Hours_of_Operation__c = details.hours.trim();
        address.VAT_Foreign_Tax_ID__c = String.isBlank(details.vatId) ? null : details.vatId.trim();
    }

    /** Picks the user (test user in sandboxes) and the account; throws when the account isn't the user's. */
    private static void useScope(Id accountId, String testUserId) {
        ShippingAddressDataService.useTestUser(testUserId);
        ShippingAddressDataService.useAccount(accountId);
    }

    private static void endTracking(Id trackingEventId, TrackingEvent event, Id addressId) {
        PortalTrackingService.completeTask(new Portal_Analytics__c(
            Id = trackingEventId, Event_Type__c = trackingLabel(event), Shipping_Address__c = addressId
        ));
    }

    private static String trackingLabel(TrackingEvent event) {
        switch on event {
            when VIEWED { return 'Shipping Address Viewed'; }
            when ADD_STARTED { return 'New Shipping Address Started'; }
            when EDIT_STARTED { return 'Edit Shipping Address Started'; }
            when CREATED { return 'Shipping Address Created'; }
            when EDITED_ALLOCATIONS_UPDATED { return 'Shipping Address Edited - Open Order Allocations Updated'; }
            when DEACTIVATED { return 'Shipping Address Deactivated'; }
            when else { return 'Shipping Address Edited'; }
        }
    }

    private static AuraHandledException toAuraException(Exception error) {
        String message = error instanceof ShippingAddressException ? error.getMessage() : GENERIC_ERROR;
        AuraHandledException auraError = new AuraHandledException(message);
        auraError.setMessage(message);
        return auraError;
    }

    /**
     * Business error with a message that is safe to show to the customer.
     */
    public class ShippingAddressException extends Exception {}

    /**
     * One address as shown in the list and edit views.
     */
    public class ShippingAddressRow {
        @AuraEnabled public Id id;
        @AuraEnabled public String buildingName;
        @AuraEnabled public String locationType;
        @AuraEnabled public String street1;
        @AuraEnabled public String street2;
        @AuraEnabled public String city;
        @AuraEnabled public String state;
        @AuraEnabled public String postalCode;
        @AuraEnabled public String country;
        @AuraEnabled public String verifiedDate;
        @AuraEnabled public String verificationStatus;
        @AuraEnabled public String palletsAtGround;
        @AuraEnabled public String loadingDock;
        @AuraEnabled public String palletJack;
        @AuraEnabled public String elevator;
        @AuraEnabled public String flightsOfStairs;
        @AuraEnabled public List<String> deliveryDays;
        @AuraEnabled public String hours;
        @AuraEnabled public String vatId;
        @AuraEnabled public Boolean requiresVat;
        @AuraEnabled public Boolean isMissingDetails;
        @AuraEnabled public Integer openOrderCount;
        @AuraEnabled public DateTime lastModifiedDate;

        /**
         * @param address Queried Shipping_Address__c
         * @param openOrderCount Number of open order allocations using the address
         */
        public ShippingAddressRow(Shipping_Address__c address, Integer openOrderCount) {
            this.id = address.Id;
            this.buildingName = address.Label__c;
            this.locationType = address.Delivery_Location_Type__c;
            this.street1 = address.Shipping_Street_1__c;
            this.street2 = address.Shipping_Street_2__c;
            this.city = address.Shipping_City__c;
            this.state = address.Shipping_State__c;
            this.postalCode = address.Shipping_Zip_Postal_Code__c;
            this.country = address.Shipping_Country__c;
            this.verifiedDate = address.AddressStatusShipping__c;
            this.verificationStatus = address.LastVerifiedShipping__c;
            this.palletsAtGround = address.Can_Entryway_Receive_Pallets__c;
            this.loadingDock = address.High_Loading_Dock__c;
            this.palletJack = address.Pallet_Jack__c;
            this.elevator = address.Elevator_to_Move_Pallets__c;
            this.flightsOfStairs = address.Flights_of_Stairs__c;
            this.deliveryDays = String.isBlank(address.Days_of_Operation__c)
                ? new List<String>() : address.Days_of_Operation__c.split(';');
            this.hours = address.Hours_of_Operation__c;
            this.vatId = address.VAT_Foreign_Tax_ID__c;
            this.requiresVat = ShippingAddressController.requiresVat(address.Shipping_Country__c);
            this.openOrderCount = openOrderCount;
            this.lastModifiedDate = address.LastModifiedDate;
            this.isMissingDetails = String.isBlank(buildingName) || String.isBlank(locationType)
                || String.isBlank(palletsAtGround) || String.isBlank(loadingDock)
                || (loadingDock == YES && String.isBlank(palletJack))
                || String.isBlank(elevator) || String.isBlank(flightsOfStairs)
                || deliveryDays.isEmpty() || String.isBlank(hours)
                || (requiresVat && String.isBlank(vatId));
        }
    }

    /**
     * Site-detail answers from shippingAddressDetailsForm.
     */
    public class SiteDetails {
        @AuraEnabled public String buildingName { get; set; }
        @AuraEnabled public String locationType { get; set; }
        @AuraEnabled public String palletsAtGround { get; set; }
        @AuraEnabled public String loadingDock { get; set; }
        @AuraEnabled public String palletJack { get; set; }
        @AuraEnabled public String elevator { get; set; }
        @AuraEnabled public String flightsOfStairs { get; set; }
        @AuraEnabled public List<String> deliveryDays { get; set; }
        @AuraEnabled public String hours { get; set; }
        @AuraEnabled public String vatId { get; set; }
    }

    /**
     * New address: verified values from c-generic-addrexx plus site details.
     */
    public class NewAddressInput {
        @AuraEnabled public String street1 { get; set; }
        @AuraEnabled public String street2 { get; set; }
        @AuraEnabled public String city { get; set; }
        @AuraEnabled public String state { get; set; }
        @AuraEnabled public String postalCode { get; set; }
        @AuraEnabled public String country { get; set; }
        @AuraEnabled public String verifiedDate { get; set; }
        @AuraEnabled public String verificationStatus { get; set; }
        @AuraEnabled public SiteDetails details { get; set; }
    }

    /**
     * One account the user can pick.
     */
    public class AccountOption {
        @AuraEnabled public Id id;
        @AuraEnabled public String name;
        @AuraEnabled public Boolean isDefault;

        public AccountOption(Id id, String name, Boolean isDefault) {
            this.id = id;
            this.name = name;
            this.isDefault = isDefault;
        }
    }

    /**
     * Outcome of saveDetails.
     */
    public class SaveResult {
        @AuraEnabled public Id addressId;
        @AuraEnabled public Boolean wasCopied = false;
        @AuraEnabled public Integer allocationsMoved = 0;
    }
}
