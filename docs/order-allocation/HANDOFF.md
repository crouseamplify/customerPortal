# Handoff: Order Allocation Manager and Shipment Status Page (as of 2026-12-07)

Where the Order Allocation Manager (`orderAllocationManager` LWC) stands, so the next session can pick it up. Ground rules (org, deploys, git, design ownership) are the same as in `docs/pd-scheduling/HANDOFF.md`. Test data is in `custportal-test-data.md` in this folder.

## Status

- Read-only real data in custportal (commit `d4af7be`). Nothing saves: Site Details Save, quantity edits, Add site, Save draft and Submit order change the page only.
- Built one part at a time, table view only (no Card/Kanban view for now).
- Most complete design reference: GitHub `crouseamplify/order-allocation-demo` (`orders.html`, `manager.html`, `shipment-status.html`). The design team will suggest further layout changes.

## Data model

Order = `Blanket_Sales_Orders__c` (BSO) → request = `Order_Allocation_Request__c` (OAR) → site = `Order_Allocation__c` → quantity = `Order_Allocation_Product__c` (one per BSO line per site). Order lines = `Blanket_Sales_Order_Product__c`.

## Apex

| Piece | What it does |
|---|---|
| `OrderAllocationController` (with sharing) | `getOrders(testUserId)` for the list; `getOrderDetail(orderId, testUserId)` for one order's grid. User-friendly errors via `AuraHandledException`. |
| `OrderAllocationDataService` (without sharing, system mode) | Queries, all limited to the user's contact account. |
| `OrderAllocationControllerTest` | 16 tests, passing. Coverage: controller 96%, data service 100%. |
| `OrderAlloc_Manager_Execute` | Permission set for the controller. Assigned to Courtney only. |

### Rules (decided with the user)

- **Order list:** the `CALM_Portal_Blanket_Sales_Order_Show_BSO_Details` flow's rules on the user's contact account, **without** the Primary Contact match (Primary Contact is being dropped in January 2027). Hides Depo, Sample Order Form, Closed, Cancelled, Hidden, RMA in Progress and sync-error orders. Fully Shipped orders **are** listed (2026-12-07), so shipped orders stay reachable.
- **Shipped:** as in the demo, an order whose latest request isn't Open or Cancelled and whose BSO has `Shipment_Status__c` (Closed Won, non-Depo) shows **Shipped**, and its action is **Track Shipment** → `{site}/shipment-status?token=<Opportunity.Customer_Portal_Quote_Token__c>` instead of Manage order.
- **Request:** the latest one that isn't Cancelled. The grid is editable only while it's Open (`canEdit`); otherwise Add site, Save draft and Submit are hidden.
- **Statuses:** raw processing and sync statuses (Received, Processed, Sync …) show as "Processing". An order with no request shows "Not started".
- **Products:** lines with `Remaining_Quantity__c` > 0 or blank (as in the edit flow).
- **Columns** (from the original `allocationsTable_v2`): Available = `Available_Quantity_Calculated__c` + this request's saved quantities; Distributed = sum across sites; Remaining = Available − Distributed.
- **Ship-to contacts:** contacts with an email, on the account or with a current non-primary affiliation to it. Picking one fills the phone from `Contact.Phone`.
- **Addresses:** active, not-superseded `Shipping_Address__c` on the account or owned by the user. A site's current contact or address is added to the choices if it's outside the lists.

## LWC behavior

- **First site:** an Open request always shows at least one site ("Site 1" if it has none). When it has at most one site and no saved quantities, that site starts with this year's share of every product: 100% for single-year orders; available ÷ years left (rounded up) for multi-year orders. Years left come from the BSO's `Total_Number_of_Years__c` and `Current_Year__c` formulas (past end date = 1). No split once a second site exists or quantities are saved.
- **Layout:** the product column takes spare width (min 260px); site columns are 180px. JS measures the product column into `--freeze-product` so the frozen number columns stay aligned while sites scroll.
- **Over-allocation:** the row is tinted and a centered banner sits under it. Over-allocation is allowed (not blocked).
- **Site Details panel:** opens over the table card (not the page), no animation, card shaded behind it, 600px wide. Its contents stick below the portal's pinned header (`--oam-sheet-top: 112px`) so the footer stays on screen. Footer matches the popups: Cancel (plain) left, Save (oval berry) right, on a gray band. Esc, X, Cancel or a click on the shade close it.
- **Site Details validation:** name ≤ 70 characters, room ≤ 50, floor 1–9999, required name/address/contact/phone, US phone check (shared with PD Scheduling), delivery dates after today, blackout end ≤ start + 7 days, Do Not Deliver Before before the blackout. Room of Choice shows for Enhanced Plus and Premium; Delivery Floor for Premium only.

## Shipment Status Page (`shipmentStatusPage` LWC)

The demo's "New · first pass" design on real data. Built to replace the `Community_Material_Status_v2` flow on the `/shipment-status` route; the link (order emails, order flows, Track Shipment) doesn't change.

| Piece | What it does |
|---|---|
| `ShipmentStatusController` (with sharing) | `getShipmentStatus(token)`: decodes the token to the quote number exactly as the flow does, then returns the header (quote, opportunity account, PO__c, last NetSuite sync) and locations with deliveries. `found = false` for a bad or unknown token. |
| `ShipmentStatusDataService` (without sharing, system mode) | Queries limited to one quote number, with `OrderStatusController`'s filters (created since 2023-01-01, Portal_Status__c ≠ UNKNOWN, product or parent ISBN set). |
| `ShipmentStatusControllerTest` | 10 tests, passing. Coverage: controller 94%, data service 100%. |
| `ShipStatus_Page_Execute` | Permission set for the controller. Assigned to the Amplify Customer Portal guest user and Courtney. |

- **Deliveries:** items not fully shipped are grouped per location by delivery message ("In preparation"; quantity = ordered − fulfilled). Tracking lines are grouped per location by tracking number ("Shipment"; Delivered when the fulfillment's Overall_Shipment_Status__c is Delivered, otherwise Shipped).
- **Layout:** header sums, two collapsed notes (60-day check; order updates, text from the flow), status tiles (click to filter), units bar, search (product, ISBN, tracking number), status chips, location list (find box above 8 locations) with All-locations overview or one location's cards; location dropdown below 900px (container width). Cards: progress steps, copy tracking number, Track shipment (carrier link, new tab), 4 lines then "Show all".
- **Colors:** status colors are the demo's (Preparing orange, Shipped purple, Delivered green); everything else uses the portal tokens (berry oval button, portal greys, focus ring). The demo's navy selected chip became portal dark grey. Design to confirm.
- **Not placed yet:** the component isn't on the site. To try it: in Builder, put it on the `/shipment-status` page (in place of the flow, or on a copy of the page first) and publish. It reads `?token=`; the **Test token (testing only)** property is used when the URL has none (Builder).

## Testing aid (remove before leaving the dev sandbox)

`orderAllocationManager` and `shippingAddressManager` have a **Test User ID (testing only)** property, defaulting to Courtney (`005AK000008yTAeYAM`). `PortalTestUser.resolve` honors it only in a sandbox and only for internal users; portal users always get their own data. Remove the property, the `testUserId` Apex parameters (both controllers, the shipping address add/edit components) and `PortalTestUser` together. Each is marked "TESTING ONLY". `shipmentStatusPage` has a **Test token (testing only)** property (default `0426179559435853110605`, the seeded quote); remove it too.

## Open questions / next steps

1. **Saving:** quantities, Site Details, new sites, Save draft and Submit. Must also enforce the read-only rules in Apex.
2. **Multi-year split:** confirm rounding up with the business, and whether the order lines' `Year_1_Quantity__c` … `Year_12_Quantity__c` should drive the split. No test order is multi-year yet.
3. **Pending design/business decisions:** possibly drop Save/Cancel and save each field as it changes; how the panel should behave under Lightning Out (iframe on another site, where the sticky approach likely won't work; fallback is a fixed-height card).
4. **Program grouping:** the list groups by the combined program text ("Amplify ELA, CKLA" is its own group). Unresolved.
5. **Customer quote:** blank on all custportal test orders, so the quote line is hidden.
6. **Shipment Status Page:** place it on `/shipment-status` and publish; confirm status colors with design; decide whether a logged-in user needs a "← All orders" link (the demo has one; left out because guests open the page from email). The header Account is the opportunity's account, which can differ from the BSO's (it does on the seeded order).
