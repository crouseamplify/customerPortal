/**
 * Data access for ShippingAddressController.
 *
 * Runs without sharing and in system mode on purpose, matching the CALM Portal shipping address flows
 * (System Mode Without Sharing). Portal users have no Order_Allocation__c access and both objects are
 * Private externally; permissions can't be widened because of how Affiliation-based sharing works.
 * Every method limits itself to one account instead: the account picked with useAccount, which must be the
 * user's contact account or an account on one of the contact's Affiliations__c records (any status, for now).
 * Only ShippingAddressController should call this class.
 */
public without sharing class ShippingAddressDataService {

    private static final String STATUS_IN_PROGRESS = 'In Progress';
    // Open allocations as defined by the Edit flow. 'New' is not a current picklist value but the flow
    // checks for it, so it stays for parity.
    private static final Set<String> OPEN_ALLOCATION_STATUSES = new Set<String>{ 'New', STATUS_IN_PROGRESS, 'Confirmed' };
    private static final String NOT_AVAILABLE = 'This shipping address is no longer available. Refresh the page and try again.';

    private static final String NO_ACCESS = 'You don\'t have access to this organization.';

    /** Stands in for the running user's contact in tests (portal users can't be created cheaply). */
    @TestVisible
    private static Contact testContact;

    /** User whose addresses to use; the running user unless useTestUser picked a test user. */
    private static Id scopeUserId;
    private static Contact scopeContact;
    private static Boolean contactResolved = false;
    private static List<ShippingAddressController.AccountOption> accountOptions;
    private static Id selectedAccountId;

    /**
     * TESTING ONLY (see PortalTestUser): use a test portal user's account and addresses for this request.
     * @param testUserId Test User ID from the component properties, or blank
     */
    public static void useTestUser(String testUserId) {
        scopeUserId = PortalTestUser.resolve(testUserId);
        contactResolved = false;
        accountOptions = null;
        selectedAccountId = null;
    }

    /**
     * Accounts the user can work in: the contact's own account first (the default), then the account on
     * every Affiliations__c record for the contact, each once, by name. Empty for users without a contact.
     * @return Account choices
     */
    public static List<ShippingAddressController.AccountOption> getAccountOptions() {
        if (accountOptions != null) {
            return accountOptions;
        }
        accountOptions = new List<ShippingAddressController.AccountOption>();
        Contact contact = getScopeContact();
        if (contact == null) {
            return accountOptions;
        }
        Set<Id> added = new Set<Id>();
        if (contact.AccountId != null) {
            accountOptions.add(new ShippingAddressController.AccountOption(contact.AccountId, contact.Account.Name, true));
            added.add(contact.AccountId);
        }
        for (Affiliations__c affiliation : [
            SELECT Account__c, Account__r.Name
            FROM Affiliations__c
            WHERE Contact__c = :contact.Id AND Account__c != null
            WITH SYSTEM_MODE
            ORDER BY Account__r.Name
            LIMIT 1000
        ]) {
            if (added.add(affiliation.Account__c)) {
                accountOptions.add(new ShippingAddressController.AccountOption(affiliation.Account__c, affiliation.Account__r.Name, false));
            }
        }
        return accountOptions;
    }

    /**
     * Limits this request to one account. Blank means the default (the contact's own account).
     * @param accountId Account picked in the component, or null
     * @throws ShippingAddressController.ShippingAddressException when the account isn't one of the user's choices
     */
    public static void useAccount(Id accountId) {
        Id requested = accountId ?? getScopeContact()?.AccountId;
        for (ShippingAddressController.AccountOption option : getAccountOptions()) {
            if (option.id == requested) {
                selectedAccountId = requested;
                return;
            }
        }
        throw new ShippingAddressController.ShippingAddressException(NO_ACCESS);
    }

    /**
     * Limits this request to the user's own account (contact account), without an account choice.
     * Used by callers that don't offer one (PD Scheduling). Nothing matches for users without a contact.
     */
    public static void useDefaultAccount() {
        selectedAccountId = getScopeContact()?.AccountId;
    }

    /**
     * The account this request works in (set by useAccount); new addresses are saved under it.
     * @return Account Id, or null before useAccount
     */
    public static Id getSelectedAccountId() {
        return selectedAccountId;
    }

    /**
     * Same filter as the View flow, limited to the selected account: not superseded, active.
     * @return Addresses ordered by building name
     */
    public static List<Shipping_Address__c> getAddressesInScope() {
        Set<Id> accountIds = scopeAccountIds();
        return [
            SELECT Id, Label__c, Delivery_Location_Type__c, Shipping_Street_1__c, Shipping_Street_2__c,
                Shipping_City__c, Shipping_State__c, Shipping_Zip_Postal_Code__c, Shipping_Country__c,
                AddressStatusShipping__c, LastVerifiedShipping__c, Can_Entryway_Receive_Pallets__c,
                High_Loading_Dock__c, Pallet_Jack__c, Elevator_to_Move_Pallets__c, Flights_of_Stairs__c,
                Days_of_Operation__c, Hours_of_Operation__c, VAT_Foreign_Tax_ID__c, Confirmed__c,
                Account_Name__c, LastModifiedDate
            FROM Shipping_Address__c
            WHERE Account_Name__c IN :accountIds
                AND Updated_Shipping_Address__c = null
                AND Inactive_Shipping_Addresse__c = false
            WITH SYSTEM_MODE
            ORDER BY Label__c NULLS LAST, Id
            LIMIT 2000
        ];
    }

    /**
     * One address, only if it is in the user's scope and still current and active.
     * @param addressId Shipping_Address__c Id
     * @return The address
     * @throws ShippingAddressController.ShippingAddressException when out of scope or missing
     */
    public static Shipping_Address__c getAddressInScope(Id addressId) {
        if (addressId == null) {
            throw new ShippingAddressController.ShippingAddressException(NOT_AVAILABLE);
        }
        Set<Id> accountIds = scopeAccountIds();
        List<Shipping_Address__c> addresses = [
            SELECT Id, Label__c, Delivery_Location_Type__c, Shipping_Street_1__c, Shipping_Street_2__c,
                Shipping_City__c, Shipping_State__c, Shipping_Zip_Postal_Code__c, Shipping_Country__c,
                AddressStatusShipping__c, LastVerifiedShipping__c, Can_Entryway_Receive_Pallets__c,
                High_Loading_Dock__c, Pallet_Jack__c, Elevator_to_Move_Pallets__c, Flights_of_Stairs__c,
                Days_of_Operation__c, Hours_of_Operation__c, VAT_Foreign_Tax_ID__c, Confirmed__c,
                Account_Name__c, LastModifiedDate
            FROM Shipping_Address__c
            WHERE Id = :addressId
                AND Account_Name__c IN :accountIds
                AND Updated_Shipping_Address__c = null
                AND Inactive_Shipping_Addresse__c = false
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (addresses.isEmpty()) {
            throw new ShippingAddressController.ShippingAddressException(NOT_AVAILABLE);
        }
        return addresses[0];
    }

    /**
     * Open order allocations per address (Status New, In Progress, Confirmed or blank).
     * @param addressIds Address Ids
     * @return Count by address Id; addresses with none are absent
     */
    public static Map<Id, Integer> countOpenAllocations(Set<Id> addressIds) {
        Map<Id, Integer> countById = new Map<Id, Integer>();
        if (addressIds == null || addressIds.isEmpty()) {
            return countById;
        }
        for (AggregateResult result : [
            SELECT Shipping_Address__c addressId, COUNT(Id) total
            FROM Order_Allocation__c
            WHERE Shipping_Address__c IN :addressIds
                AND (Status__c IN :OPEN_ALLOCATION_STATUSES OR Status__c = null)
            WITH SYSTEM_MODE
            GROUP BY Shipping_Address__c
        ]) {
            countById.put((Id) result.get('addressId'), (Integer) result.get('total'));
        }
        return countById;
    }

    /**
     * Inserts a new address owned by the running user.
     * @param address Address to insert
     * @return New record Id
     */
    public static Id insertAddress(Shipping_Address__c address) {
        Database.SaveResult result = Database.insert(address, true, AccessLevel.SYSTEM_MODE);
        return result.getId();
    }

    /**
     * Edit flow save rule. If any order allocation (any status) uses the address: create a copy with the
     * new details, point the original's Updated_Shipping_Address__c at it, and move open allocations to the
     * copy (Status In Progress, confirmation cleared, unlocked, days and hours copied). Otherwise update in
     * place. Runs as one transaction.
     * @param original Current address, already scope-checked
     * @param updated Id plus the new detail values
     * @return Save outcome
     */
    public static ShippingAddressController.SaveResult saveDetails(Shipping_Address__c original, Shipping_Address__c updated) {
        ShippingAddressController.SaveResult result = new ShippingAddressController.SaveResult();
        List<Order_Allocation__c> allocations = [
            SELECT Id, Status__c FROM Order_Allocation__c WHERE Shipping_Address__c = :original.Id WITH SYSTEM_MODE
        ];
        if (allocations.isEmpty()) {
            Database.update(updated, true, AccessLevel.SYSTEM_MODE);
            result.addressId = original.Id;
            return result;
        }

        Savepoint beforeCopy = Database.setSavepoint();
        try {
            Shipping_Address__c copy = buildCopy(original, updated);
            Database.insert(copy, true, AccessLevel.SYSTEM_MODE);
            Database.update(
                new Shipping_Address__c(Id = original.Id, Updated_Shipping_Address__c = copy.Id),
                true,
                AccessLevel.SYSTEM_MODE
            );
            List<Order_Allocation__c> moved = moveOpenAllocations(allocations, copy);
            if (!moved.isEmpty()) {
                Database.update(moved, true, AccessLevel.SYSTEM_MODE);
            }
            result.addressId = copy.Id;
            result.wasCopied = true;
            result.allocationsMoved = moved.size();
            return result;
        } catch (DmlException error) {
            Database.rollback(beforeCopy);
            throw error;
        }
    }

    /**
     * Marks an address inactive in place.
     * @param addressId Scope-checked address Id
     */
    public static void deactivate(Id addressId) {
        Database.update(
            new Shipping_Address__c(Id = addressId, Inactive_Shipping_Addresse__c = true),
            true,
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Active Delivery_Location_Type__c values.
     * @return Picklist values in picklist order
     */
    public static List<String> getLocationTypes() {
        return picklistValues(Shipping_Address__c.Delivery_Location_Type__c.getDescribe());
    }

    /**
     * Active Days_of_Operation__c values.
     * @return Picklist values in picklist order
     */
    public static List<String> getDeliveryDays() {
        return picklistValues(Shipping_Address__c.Days_of_Operation__c.getDescribe());
    }

    private static Id getScopeUserId() {
        return scopeUserId ?? UserInfo.getUserId();
    }

    private static Contact getScopeContact() {
        if (contactResolved) {
            return scopeContact;
        }
        if (Test.isRunningTest() && testContact != null && getScopeUserId() == UserInfo.getUserId()) {
            scopeContact = testContact;
        } else {
            List<User> users = [
                SELECT ContactId, Contact.AccountId, Contact.Account.Name
                FROM User WHERE Id = :getScopeUserId() WITH SYSTEM_MODE LIMIT 1
            ];
            scopeContact = users.isEmpty() ? null : users[0].Contact;
        }
        contactResolved = true;
        return scopeContact;
    }

    private static Set<Id> scopeAccountIds() {
        // An empty set (not a null bind) so nothing matches before an account is selected.
        return selectedAccountId == null ? new Set<Id>() : new Set<Id>{ selectedAccountId };
    }

    /**
     * Same fields as the Edit flow's Create_Cloned_Shipping_Address transform. Name is an auto-number,
     * so the flow's Name mapping does not apply.
     */
    private static Shipping_Address__c buildCopy(Shipping_Address__c original, Shipping_Address__c updated) {
        return new Shipping_Address__c(
            Account_Name__c = original.Account_Name__c,
            Shipping_Street_1__c = original.Shipping_Street_1__c,
            Shipping_Street_2__c = original.Shipping_Street_2__c,
            Shipping_City__c = original.Shipping_City__c,
            Shipping_State__c = original.Shipping_State__c,
            Shipping_Zip_Postal_Code__c = original.Shipping_Zip_Postal_Code__c,
            Shipping_Country__c = original.Shipping_Country__c,
            AddressStatusShipping__c = original.AddressStatusShipping__c,
            LastVerifiedShipping__c = original.LastVerifiedShipping__c,
            Confirmed__c = original.Confirmed__c,
            Label__c = updated.Label__c,
            Delivery_Location_Type__c = updated.Delivery_Location_Type__c,
            Can_Entryway_Receive_Pallets__c = updated.Can_Entryway_Receive_Pallets__c,
            High_Loading_Dock__c = updated.High_Loading_Dock__c,
            Pallet_Jack__c = updated.Pallet_Jack__c,
            Lift_Gate_Required__c = updated.Lift_Gate_Required__c,
            Elevator_to_Move_Pallets__c = updated.Elevator_to_Move_Pallets__c,
            Flights_of_Stairs__c = updated.Flights_of_Stairs__c,
            Days_of_Operation__c = updated.Days_of_Operation__c,
            Hours_of_Operation__c = updated.Hours_of_Operation__c,
            VAT_Foreign_Tax_ID__c = updated.VAT_Foreign_Tax_ID__c
        );
    }

    private static List<Order_Allocation__c> moveOpenAllocations(List<Order_Allocation__c> allocations, Shipping_Address__c copy) {
        List<Order_Allocation__c> moved = new List<Order_Allocation__c>();
        for (Order_Allocation__c allocation : allocations) {
            if (allocation.Status__c != null && !OPEN_ALLOCATION_STATUSES.contains(allocation.Status__c)) {
                continue;
            }
            moved.add(new Order_Allocation__c(
                Id = allocation.Id,
                Status__c = STATUS_IN_PROGRESS,
                Shipping_Address__c = copy.Id,
                Confirmed_By__c = null,
                Confirmed_Date__c = null,
                Lock_Allocation__c = false,
                Days_of_Operation__c = copy.Days_of_Operation__c,
                Hours_of_Operation__c = copy.Hours_of_Operation__c
            ));
        }
        return moved;
    }

    private static List<String> picklistValues(Schema.DescribeFieldResult field) {
        List<String> values = new List<String>();
        for (Schema.PicklistEntry entry : field.getPicklistValues()) {
            if (entry.isActive()) {
                values.add(entry.getValue());
            }
        }
        return values;
    }
}
