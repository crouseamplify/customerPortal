# Shipping addresses: flows → LWC map

Plan for replacing the three CALM Portal shipping-address flows with LWCs on the **Amplify Customer Portal** LWR site in the **custportal** sandbox (alias `AmplifyCustPortal`). Design source: [mockups/shipping-addresses.html](../mockups/shipping-addresses.html), plus [mockups/hours-picker-options.html](../mockups/hours-picker-options.html) for delivery hours. Fonts and colors come from `--dxp` hooks; see [mockups/assets/style-reference/README.md](../mockups/assets/style-reference/README.md).

The flows were read from custportal on 2026-12-04:

| Flow | Active version |
|---|---|
| `CALM_Portal_View_Shipping_Addresses` | v9 |
| `CALM_Portal_Add_New_Shipping_Addresses` | v12 |
| `CALM_Portal_Edit_Shipping_Addresses` | v11 |

Status: **built and deployed to custportal on 2026-12-04, not yet placed on a site page or tested in the browser.** The user will add `shippingAddressManager` (label "Shipping Addresses") to the Amplify Customer Portal site.

## What the flows do today

### View
1. Runs `CALM_Portal_Get_User_Details`.
2. Gets `Shipping_Address__c` records where `(Account_Name__c = contact's account OR OwnerId = running user) AND Updated_Shipping_Address__c = null AND Inactive_Shipping_Addresse__c = false`.
3. If there are none, it jumps straight to the Add flow.
4. Otherwise it shows a `c:datatable` with single-row select, search and pagination, and a button bar with "Add" or "Edit shipping address details". Edit requires a selected row.
5. It calls Add or Edit as a subflow.

### Add
1. Gets the address through `c:genericAddrexx`, an LWC that iframes the `GenericAddressValidation` Visualforce page and receives the validated values by `postMessage`.
2. Collects the site details:
   - Building Name (required, max 30)
   - Delivery location type (picklist)
   - Pallets at ground level (Y/N)
   - Loading dock (Y/N)
   - Forklift/pallet jack (Y/N; shown only when there's a dock)
   - Flights of stairs (max 10)
   - Elevator (Y/N)
   - VAT ID (max 25; shown only when the country isn't the US)
   - Delivery days (Mon–Fri multi-select)
   - Hours (free text, max 45)
3. Creates the record and calls the Apex action `PortalTrackingFlowEnd`.
4. Shows a "Thank you" summary screen.

It also has an internal-user path: started from a BSO (`in_Internal_Trigger`), it takes the account from the BSO and sets `Created_on_Behalf_of_Customer__c`.

### Edit
1. Loads the address and **all** Order Allocations that use it.
2. Shows the same site-detail questions (not the street address), plus a "Deactivate" checkbox.
3. On save, one of two things happens:
   - **The address is on any Order Allocation and isn't being deactivated:** the flow creates a clone with the new details and sets the old record's `Updated_Shipping_Address__c` to the clone. Then, for **open** allocations only (Status New, In Progress, Confirmed or blank), it points them at the clone, sets Status = In Progress, clears `Confirmed_By__c`/`Confirmed_Date__c`, sets `Lock_Allocation__c = false`, and copies the days and hours across. Afterwards it shows the "Shipping address in use" screen.
   - **Otherwise:** it updates the record in place.
4. Calls `PortalTrackingFlowEnd`.

`var_Order_Allocation_Modal_Flag = true` switches the heading to "Missing required fields".

### Rules the LWC must keep
- `Lift_Gate_Required__c` = `No` if there's a loading dock, otherwise `Yes`.
- `Pallet_Jack__c` = `No` if there's no loading dock.
- VAT ID is asked only for addresses outside the US. Add checks the validated country; Edit checks `Shipping_Country__c` against US/USA/United States.
- **The verification fields are stored swapped, consistently.** `AddressStatusShipping__c` holds the verified *date* and `LastVerifiedShipping__c` holds the *status* ("Verified"). Records in custportal follow this, so the LWC must write them the same way.

## Proposed components

| Piece | Built with | Replaces |
|---|---|---|
| `shippingAddressManager`: page component (target `lightningCommunity__Page`) | Container LWC on one site page. It opens on the **list** or the **empty** view depending on whether the user has any addresses. **Add**, **Edit** and **Finish details** open when the user clicks a button on the list (Finish details replaces Edit on rows with missing details). **Saved** is the list after a successful save, with a confirmation message and the row highlighted. Nothing here is a mode an author or user selects; the mockup's screen switcher is only for the demo | View flow |
| Address table | **Custom SLDS table (blueprint), not `lightning-datatable`.** The mockup groups several values into one cell (address + verification, receiving summary, day pills + hours) and gives each row an Edit button. `lightning-datatable` would need several custom cell types to do this. Sort, filter by location type, search and paging are done in JS | `c:datatable` + button bar |
| Empty state | Markup in the manager | Auto-jump to the Add flow |
| `shippingAddressDetailsForm`: site details shared by add, edit and complete modes | `lightning-input` (building name, stairs, VAT), `lightning-combobox` (location type), `lightning-radio-group type="button"` (Y/N questions), `lightning-checkbox-group` or day pills (days), and the hours picker (From/To `lightning-combobox`, 30-minute steps) | Screen fields in Add and Edit |
| Address entry | **Reuse `c:genericAddrexx` as-is** (VF iframe + `postMessage`). The verification panel next to it is rendered by our LWC | Same |
| Deactivate | Separate action with a confirm dialog (`LightningModal` subclass) | Checkbox on the Edit screen |
| "On open orders" warning | Shown **before** save, using the open-allocation count | "Shipping address in use" screen after save |
| Saved confirmation | Toast or inline alert on the list, with the new or edited row highlighted | Thank-you screen |
| `ShippingAddressController` (Apex) | `with sharing`, user mode. `getAddresses()` returns the rows plus each row's open-allocation count. `createAddress()`, `saveDetails()` (the clone-and-repoint logic above, in one transaction) and `deactivate()`. Portal tracking either calls `PortalTrackingFlowEnd` or is dropped (decision needed) | Record elements, transforms, subflows |

## Where the design is likely to hit platform limits

1. **The address verification iframe in LWR. Resolved: it already works on the LWR site today.** `GenericAddressValidationController` gives site users the site-relative path from `CALM_Automation_Defaults__mdt.Automation_Default` (`Generic_Addrexx_VF_Path__c` = `/customerportallwrvforcesite/apex/GenericAddressValidation`). The component, controller and VF page are identical in Dev1, custportal and Production, and are now retrieved into this project. On 2026-12-04, custportal's `BaseDomainUrl__c` was corrected from the production URL to `https://amplify--custportal.sandbox.my.site.com/customerportallwr`. Remaining issue: the fixed 450px iframe height can clip the suggestion menu.
2. **The table.** `lightning-datatable` can't produce the mockup's grouped cells without custom types, so the table will be custom. The styling then belongs to us, not the base component.
3. **Hours of operation.** The field is free text (`Hours_of_Operation__c`, 45 chars). A From/To picker has to parse existing values, and old free-text values may not parse.
4. **The Edit flow can't be retired yet.** `CALM_Portal_Order_Allocation_Modal` calls it as a subflow, with the missing-fields flag, from the Order Allocation configure modal. Until that flow changes, either keep the Edit flow for that path, or also expose `shippingAddressDetailsForm` as a `lightning__FlowScreen` component.
5. **Segmented Y/N buttons.** `lightning-radio-group type="button"` takes its colors from SLDS and site hooks. Matching the mockup exactly may take custom CSS.

## Decisions (2026-12-04)

1. **Internal-user mode:** stays in the Add flow. The LWC is for portal customers only.
2. **Portal tracking:** keep it. Apex calls `PortalTrackingFlowEnd` on save, as the flows do.
3. **Order Allocation Modal path:** build **separate components** that can each be placed or opened where they're needed. The portal page puts them together. The Order Allocation configure modal (today it runs `CALM_Portal_Order_Allocation_Modal`, which calls the Edit flow) can later open the edit component directly in `complete` mode, or a flow-screen target can be added. Until that switch, the Edit flow stays active for that path.
4. **Hours picker:** option **B**. Two `lightning-combobox` fields (From/To) in 30-minute steps, 6:00 AM–6:00 PM, with To after From. It saves text such as `7:30 AM – 3:00 PM` into `Hours_of_Operation__c`. When editing, it parses existing free-text values. If a value can't be parsed, the original text is shown and the user has to pick new times.
5. **Clone rule:** keep as-is, as a straight port.

## Component structure

Each piece works on its own: it takes `@api` inputs and reports back through events, so it can be used outside the page.

| Component | Role | Inputs → events |
|---|---|---|
| `shippingAddressManager` | Page component for the LWR site. Puts the others together and switches between list/empty, add, edit and saved | none (uses the running user) |
| `shippingAddressList` | Table: search, filter by type, sort, paging, Edit / Finish details on each row | `addresses` → `add`, `edit(id)` |
| `shippingAddressAdd` | Address entry (`c-generic-addrexx`) + `shippingAddressDetailsForm`; creates the record | none → `saved(id)`, `cancel` |
| `shippingAddressEdit` | Loads one address, shows the open-order warning, the details form and Deactivate; saves | `recordId`, `mode` (`edit`/`complete`) → `saved(id)`, `cancel`. This is the piece the Order Allocation modal would open |
| `shippingAddressDetailsForm` | The site-detail questions only, with validation and the dock/lift-gate/pallet-jack rules | `value`, `showVat` → `change`; `@api validate()` |
| `shippingAddressHoursPicker` | Option B From/To dropdowns; parses and formats the hours text | `value` → `change` |
| `ShippingAddressController` (Apex) | `getAddresses`, `getAddress`, `createAddress`, `saveDetails`, `deactivate` | |

## Build order

1. ✅ Apex: `ShippingAddressController` (`with sharing`, `@AuraEnabled`), `ShippingAddressDataService` (`without sharing`, system mode, scoped to the user's contact account or owned records, like the flows), `ShippingAddressControllerTest` (15 tests, 91% / 95% coverage). Portal tracking was redone on 2026-12-09 (shared `PortalTrackingService` and `c/portalTracking`); see `docs/superpowers/specs/2026-12-09-portal-lwc-tracking-design.md`.
2. ✅ `shippingAddressList` + `shippingAddressManager`.
3. ✅ `shippingAddressHoursPicker` + `shippingAddressDetailsForm`. The hours parser reads 28 of the 29 hours values in custportal.
4. ✅ `shippingAddressEdit` (edit + complete modes) + `shippingAddressDeactivateModal`.
5. ✅ `shippingAddressAdd`.
6. ✅ Saved banner, empty state, and container-query layouts for tablet and phone. **Still to check in the browser** once the page exists.

Supporting modules: `shippingAddressUtils` (icons, tracking context, trusted-message check) and `shippingAddressStyles` (shared CSS).

## Small issues found in the flows

These are informational and not part of this work:
- The Add flow formula `f_validation_link` hard-codes a `sandboxpc` URL. It appears unused.
- `genericAddrexx` doesn't check the origin of incoming messages and posts with target `'*'`.

## Organization picker (interim, 2026-12-09)

Until the external site passes the account in (see `docs/superpowers/specs/2026-12-09-affiliation-record-access-design.md`), `shippingAddressManager` shows an **Organization** picklist:

- Choices: the user's contact account (always first, always the default) plus the account on **every** `Affiliations__c` record for the contact, any status (status data is inconsistent and will be cleaned up later). Each account appears once. One account shows as plain text; none shows "No organizations available".
- The list shows only the selected account's addresses. The old "addresses I own" rule is gone. New addresses are saved under the selected account.
- Every Apex call takes `accountId`, and `ShippingAddressDataService.useAccount` checks it against the user's choices before reading or writing.
- PD Scheduling uses `useDefaultAccount()` (the contact's own account only). Order Allocation's own shipping address query is unchanged.
