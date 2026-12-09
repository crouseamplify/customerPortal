# Affiliation-based record access for the portal LWCs

Date: 2026-12-09
Status: Draft, pending approval

## Intent

The portal LWCs are moving from the Experience Cloud site to an external site, embedded with Lightning Out. On the external site a user can belong to several organizations and picks one to work in. Every component should show and change only records for the account on that organization's Affiliations__c record.

Users are known through SSO (already configured), so every request runs as the person's own Salesforce user. The external site's organizations line up one-to-one with Affiliations__c (a POC for that is in progress this week).

## Goals

- One rule for every account-scoped component: the selected account, and only that account.
- Apex confirms the running user's contact has a `Current` affiliation to the selected account before reading or writing anything. The browser says which org is wanted; Apex decides whether it's allowed.
- One shared place in Apex that applies that rule.

## Non-goals

- Using RAPS to filter records. RAPS decides which sections a user can use; it gates access to a component's Apex (see RAPS check) but doesn't change which records are shown.
- Exposing the components to Lightning Out (targets, app/bundle setup). Separate work.
- Shipment Status page and Order Status components. They are scoped by quote token / PQ number, not by user, and stay as they are.
- Changing Salesforce sharing rules or portal object permissions.

## Anti-goals

- A user seeing records for any account other than the one selected, including their other affiliated accounts or child accounts.
- Trusting an account Id from the browser without the Apex affiliation check.

## Current state

All three account-scoped components query in system mode, without sharing, and filter by account in Apex. Each builds its account list differently:

| Component | Today's scope | Where |
|---|---|---|
| Order Allocation Manager | Contact account + up to 5 levels of child accounts + all `Current` affiliations | `OrderAllocationDataService.getScopeAccountIds`, `getHierarchyAccountIds`, `getAffiliatedAccountIds` |
| PD Scheduling | Accounts from the user-details subflow | `PdSchedulingDataService.getScopeAccountIds` |
| Shipping Addresses | Contact account, OR addresses the user owns | `ShippingAddressDataService.scopeAccountIds`, `getAddressesInScope` |

`PortalTestUser` lets an internal user in a sandbox view a test portal user's data through the `testUserId` component property. That stays.

## Approaches considered

**A. Host passes the selected account into each component; Apex checks it on every call (chosen).** The external site sets an `accountId` property on each component. Each Apex entry point takes it and calls one shared check. No stored state; two tabs on different orgs work; easy to test.

**B. Store the selection server-side** (User field or Platform Cache), written by the site when the user picks an org. Keeps the Id out of the browser, but adds a write integration and conflicts across tabs. Not needed because the Apex check already prevents any gain from tampering.

**Ruled out: Salesforce sharing with user-mode queries.** Affiliation-based sharing would open every affiliated account, not just the selected one, so Apex would still have to filter, and it needs portal object permissions widened, which we can't do.

**Ruled out: a signed token from the site.** It would only add something if the site restricted orgs beyond what Affiliations__c says. The user confirmed the site's orgs align with affiliations.

## Design

### Where the org comes from

The host page reads the selected org (from a URL parameter or its own org-switcher state; the external site team's choice) and sets it as the `accountId` property on the embedded component. Components do not read the URL themselves. A parameter is fine to carry it because changing it can only reach accounts the user is already affiliated with.

### Shared check: `PortalAccessService` (new)

`without sharing` because portal users can't read Affiliations__c directly; system-mode queries, like the existing data services.

- `getScopedAccountId(Id requestedAccountId, Id userId)` returns `requestedAccountId` when there is an Affiliations__c with `Contact__c` = the user's contact, `Account__c` = `requestedAccountId`, `Status__c = 'Current'`. Primary and non-primary both count. Otherwise it throws a `PortalAccessException` ("You don't have access to this organization").
- Fails closed: blank `accountId`, a user with no contact, or no matching affiliation all throw.
- `userId` comes from `PortalTestUser.resolve(testUserId)`, so sandbox testing keeps working.
- Caches the result for the transaction.
- A `@TestVisible` override, like the existing data services, so tests can skip creating affiliations where they aren't the point.

**RAPS check (decided).** The site hides tabs by RAPS, but Apex is reachable directly with the user's Salesforce session, and Apex class access is per user, not per org. So the check also takes a section, and the same affiliation must have that section's RAPS field = `Assigned`:

| Section | RAPS field on Affiliations__c |
|---|---|
| Order Allocation | `Materials_Access_Keycloak_RAPS__c` |
| Shipping Addresses | `Materials_Access_Keycloak_RAPS__c` (to confirm) |
| PD Scheduling | `PD_Scheduling_Access_Keycloak_RAPS__c` |

Sections are an enum (e.g. `PortalSection.ORDER_ALLOCATION`) mapped to the field in `PortalAccessService`; each controller passes its own. The fields exist only in Dev1 today (not custportal) and aren't populated, so this part ships once they're deployed and populated by the RAPS sync API.

### Per component

**Order Allocation Manager** (`OrderAllocationController`, `OrderAllocationSaveService`, `OrderAllocationDataService`)
- Every `@AuraEnabled` method takes `accountId`. `getOrders`, `getOrderDetail`, `saveSite`, `saveDraft`, and `submitOrder` scope to `Set<Id>{ getScopedAccountId(...) }`.
- Remove `getHierarchyAccountIds`, `getAffiliatedAccountIds`, `getScopeAccountIds`, and `getAccountId` scoping, plus their overrides and the `hierarchyAccountIds` save context.
- The shipping address list for an order (`getShippingAddresses`) uses the selected account only, and also drops its `OR OwnerId = :userId` clause so it matches the Shipping Addresses component.
- Ship-to contacts (`getShipToContacts`) are unchanged: already keyed to the order's account.
- Submit: tab access on the external site means the user can perform the action. Remove the Materials Contact check (`Contact.Contact_Type__c`) and the affiliated-account submit block (`AFFILIATED_SUBMIT_MESSAGE`, `OrderAllocationSaveService.submitProblems`). Anyone who passes the affiliation check can save and submit.

**PD Scheduling** (`PdSchedulingController`, `PdSchedulingDataService`)
- `getDashboard(accountId)`. Replace the user-details subflow call with the scoped account. The subflow itself stays for any Experience Cloud pages still using it.
- Training contacts and shipping address options use the one account.

**Shipping Addresses** (`ShippingAddressController`, `ShippingAddressDataService`)
- Every `@AuraEnabled` method except `getFormOptions` and `startTracking` takes `accountId`.
- Scope is `Account_Name__c = selected account`. **Drop the `OR OwnerId = :userId` clause** (see Calls made).
- New addresses get `Account_Name__c` = the selected account instead of the contact's account.
- `getContactAccountId` goes away.

### LWCs

- Add `@api accountId` to `orderAllocationManager`, `shippingAddressManager`, and `pdSchedulingSessions`; pass it to child components that call Apex (`shippingAddressAdd`, `shippingAddressEdit`).
- If the host changes `accountId` while the component is open, it reloads its data and closes any open detail/edit view.
- Blank `accountId`: show an empty state ("Select an organization") and make no Apex calls.
- Access error from Apex: show the message in the existing error area.
- For sandbox testing in Experience Builder, `accountId` is also a builder property, like `testUserId`.

### Tests

- `PortalAccessServiceTest`: current affiliation passes; non-current status, another contact's affiliation, blank Id, and a user with no contact all throw.
- Update each controller test: records on a second affiliated account and on a child account are **not** returned; an account the user isn't affiliated with throws.
- Coverage at least 80% per class.

## Calls made (open to correction)

1. **Drop "addresses the user owns" from Shipping Addresses.** With per-org scoping, an address the user created under org A would otherwise appear under org B. New addresses are stamped with the selected account, so nothing the user creates is lost.
2. **Fail with an error rather than return empty** when the affiliation check fails, so a misconfigured host page is obvious instead of looking like "no data".
3. **Primary and non-primary affiliations both qualify.** Only `Status__c = 'Current'` is required.
4. **Leave the user-details subflow in place** and stop calling it from PD Scheduling.
5. **No Experience Cloud transition path.** These components are still sandbox-only (custportal), so this ships with the Lightning Out cutover and doesn't need a fallback to the contact's account for Experience Cloud pages.

## Left to the builder

- Exception class name/shape and how each controller maps it to `AuraHandledException`.
- Exact empty-state copy and where it sits in each component.
- Order of the work (suggested: shared service, then Shipping Addresses, PD Scheduling, Order Allocation).

## Open questions

1. **Home-account affiliations.** Will every user have a `Current` Affiliations__c for their own account (`Contact.AccountId`)? Today all three components allow the contact's account without one. If not guaranteed, either backfill, or have `PortalAccessService` also accept `Contact.AccountId`. Likely answered by the external-site org POC.
2. **Owned-only shipping addresses.** Are there addresses users see today only because they own them (blank or different `Account_Name__c`)? If so, they disappear when the `OwnerId` clause is dropped and need a one-time data fix stamping the right account.
3. **Section-to-RAPS mapping.** Confirm Shipping Addresses falls under `Materials_Access_Keycloak_RAPS__c` alongside Order Allocation.

## Related, not part of this work

- `OrderStatusController` builds dynamic SOQL by concatenating `filters.PQ` and `filters.searchKey` without escaping (SOQL injection risk), in a `without sharing` class. Worth a separate fix before it is exposed on the external site.
