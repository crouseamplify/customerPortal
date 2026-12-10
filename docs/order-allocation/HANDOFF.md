# Handoff: Order Allocation Manager and Shipment Status Page (as of 2026-12-07)

Where the Order Allocation Manager (`orderAllocationManager` LWC) stands, so the next session can pick it up. Ground rules (org, deploys, git, design ownership) are the same as in `docs/pd-scheduling/HANDOFF.md`. Test data is in `custportal-test-data.md` in this folder.

## Status

- Real data in custportal, **with saving** (2026-12-07): Site Details Save, Save draft and Submit order write to the org (rules below). Not yet checked in the browser.
- Built one part at a time, table view only (no Card/Kanban view for now).
- Most complete design reference: GitHub `crouseamplify/order-allocation-demo` (`orders.html`, `manager.html`, `shipment-status.html`). The design team will suggest further layout changes.

## Data model

Order = `Blanket_Sales_Orders__c` (BSO) → request = `Order_Allocation_Request__c` (OAR) → site = `Order_Allocation__c` → quantity = `Order_Allocation_Product__c` (one per BSO line per site). Order lines = `Blanket_Sales_Order_Product__c`.

## Apex

| Piece | What it does |
|---|---|
| `OrderAllocationController` (with sharing) | `getOrders(testUserId)` for the list; `getOrderDetail(orderId, testUserId)` for one order's grid. User-friendly errors via `AuraHandledException`. |
| `OrderAllocationDataService` (without sharing, system mode) | Queries, all limited to the user's contact account. |
| `OrderAllocationSaveService` (without sharing, system mode) | Site Details save, Save draft and Submit order. Every write is limited to one order on the user's account whose latest request is Open (or has none yet). |
| `OrderAllocationControllerTest`, `OrderAllocationSaveServiceTest` | 38 tests, passing. Coverage: controller 92%, data service 100%, save service 98%. |
| CALM - Customer Community Plus Login profile | Grants OrderAllocationController and ShipmentStatusController (no permission set; the old OrderAlloc_Manager_Execute was removed). |

### Rules (decided with the user)

- **Order list:** the `CALM_Portal_Blanket_Sales_Order_Show_BSO_Details` flow's rules on the user's contact account **and every account below it** (Account.ParentId, up to 5 levels), **plus accounts their contact has a current `Affiliations__c` to** (only that account, not its children) (2026-12-07), **without** the Primary Contact match (Primary Contact is being dropped in January 2027). Records are read in system mode (no sharing model yet), scoped in Apex. Hides Depo, Sample Order Form, Closed, Cancelled and sync-error orders. **Locked orders** (2026-12-07): `RMA_Status__c` = RMA in Progress ("Return in progress") or `Hide_BSO_From_Customer__c` = Hidden ("Adjustment in progress") are listed instead of hidden, on any status, with a lock notice under the row and "View order", a banner on the order page, and a view-only grid: every site is read-only when the order can't be edited (no quantity inputs, Clear or Remove; Add site, Save draft and Submit hidden), and Site Details opens with its fields disabled and only a Close button. Saves are refused in Apex too. Fully Shipped orders **are** listed (2026-12-07), so shipped orders stay reachable.
- **Shipped:** as in the demo, an order whose latest request isn't Open or Cancelled and whose BSO has `Shipment_Status__c` (Closed Won, non-Depo) shows **Shipped**, and its action is **Track Shipment** → `{site}/shipment-status?token=<Opportunity.Customer_Portal_Quote_Token__c>` instead of Manage order.
- **Request:** the latest one that isn't Cancelled. The grid is editable only while it's Open (`canEdit`); otherwise Add site, Save draft and Submit are hidden.
- **Statuses:** raw processing and sync statuses (Received, Processed, Sync …) show as "Processing". An order with no request shows "Not started".
- **Products:** lines with `Remaining_Quantity__c` > 0 or blank (as in the edit flow).
- **Columns** (from the original `allocationsTable_v2`): Available = `Available_Quantity_Calculated__c` + this request's saved quantities; Distributed = sum across sites; Remaining = Available − Distributed.
- **List columns** (2026-12-07; fixed in code, CMDT config was considered and dropped): Order, Account (`Account_Name_Text__c`), PO (+ quote), Sites (latest request's `Total_Order_Allocations__c`), End date, Last updated (`Latest_Portal_Update_Timestamp__c`, user's time zone), Allocation status. Dates hide under 900px; Account and Sites hide under 560px. Every column header sorts (click again to reverse); orders sort within each program group and the groups follow their top order, blanks always last, and the default is the server order (latest end date first).
- **Who can submit:** a **Materials Contact** (Contact.Contact_Type__c) can submit any order on their contact account or any account below it (so someone on the ultimate parent can submit across the whole hierarchy). Orders on affiliated accounts outside that hierarchy can be opened, edited and saved, but **not submitted** by a portal user. Internal on-behalf users can submit. When blocked, Submit lists why and the draft stays saved.
- **List toolbar** (layout borrowed from the Digital program access screen, 2026-12-07): a rule under the page header; "Search and filter by:" over one row with search first, then Program, Account and Status dropdowns; "Group orders by Program | Account" on the right (Account filter and grouping show only when orders span more than one account). Under it, "7 orders" ("3 of 7 orders" when filtered) and Expand all / Collapse all. Column headers are uppercase. Program options are each program on the orders (Program__c is comma-separated; an order matches any of its programs); Status lists the statuses present, in workflow order. Search matches PQ, customer quote, PO or account name. When nothing matches, the table is replaced by "No orders match your search or filters."
- **List styling** (2026-12-07): page title, toolbar, search box, group rows and table use values measured from the Digital program access page (no card around the table). Open for product design: the search box focus state (the reference had none to measure; it uses the portal focus ring), the Group-by active pill (reported transparent; white used), and the search icon (Amplify icon font in the reference; SLDS utility:search here).
- **Ship-to contacts:** contacts with an email, on the order's account or with a current non-primary affiliation to it. Picking one fills the phone from `Contact.Phone`.
- **Addresses:** active, not-superseded `Shipping_Address__c` on the user's account, the order's account, or owned by the user. A site's current contact or address is added to the choices if it's outside the lists.

### Saving (decided with the user 2026-12-07; matches the flows it replaces)

| Action | What it writes | Flow it replaces |
|---|---|---|
| **Site Details → Save** | Site name, address, contact, dates, room, floor; days/hours copied from the address; status **Confirmed**, Confirmed_By/Date; the ship-to Contact's **Phone**. A new site is created first (status New, numbered `<request>-n`, Materials Contact from the opportunity) with a quantity line per available order line, using the grid's numbers. **Blocked** (nothing saved) when the address lacks delivery details; the panel lists them and links to Shipping Addresses. | CALM_Portal_Order_Allocation_Modal, CALM_Create_New_Order_Allocation |
| **Save draft** | Every quantity (cleared cells → 0), new sites, removed saved sites → Cancelled; order Allocation_Status **Saved** + Latest_Portal_Update_Timestamp. Creates an Open request if the order has none ("Not started" orders are now editable). **Refused** if someone else saved after the page loaded. Over-allocation is allowed. | CALM_Edit_Order_Allocations, CALM_Create_Order_Allocation |
| **Submit order** | Saves the draft first, then submits unless: no sites, any site not confirmed, any product over-allocated, or the user isn't a **Materials Contact** (Contact_Type__c). Internal users (Test User ID) submit on the customer's behalf. On submit: request **Submitted** (+ submitter, date, email Queued, on-behalf user); sites **Submitted** + locked (+ same fields); order Allocation_Status **Submitted**. When blocked, the modal lists why; the draft stays saved. | CALM_Portal_Submit_an_Allocation_Request |

- Not carried over (yet): PortalTrackingFlowEnd analytics events (follow-up); the flow's "you removed every site, cancel the whole request?" prompt.
- Feedback shows as a banner above the grid/list (not toasts). The grid isn't pre-filled again once a draft has been saved (Allocation_Status set).
- Test data notes: Courtney is not a Materials Contact, so Submit is blocked when she's logged in herself (works from Builder with the Test User ID). "Charleston Elementary School" is missing days/hours, so it shows the address block.

## LWC behavior

- **First site:** an Open request always shows at least one site ("Site 1" if it has none). When it has at most one site and no saved quantities, that site starts with this year's share of every product: 100% for single-year orders; available ÷ years left (rounded up) for multi-year orders. Years left come from the BSO's `Total_Number_of_Years__c` and `Current_Year__c` formulas (past end date = 1). No split once a second site exists or quantities are saved.
- **Layout:** the product column takes spare width (min 260px); site columns are 180px. JS measures the product column into `--freeze-product` so the frozen number columns stay aligned while sites scroll.
- **Order header:** the PQ is the page title, with program chips under it, then the same fields as the Manage orders table in its column order: Account, PO (quote underneath), Sites (saved count), End date, Last updated, Allocation status.
- **Sort products by Product | Grade:** Product is A–Z by name (server order). Grade uses Product2 `Grade_Level__c` (multi-select) through `Product_ID__r`; a product sorts by its lowest grade (PreK/Pre K, K, 1–12), ties by name. Products with no grade go last by name; nothing is inferred from the product name. The choice is kept when switching orders.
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

1. **Saving:** built 2026-12-07 (see Saving). Check it in the browser; decide on tracking events and the cancel-the-request prompt.
2. **Multi-year split:** confirm rounding up with the business, and whether the order lines' `Year_1_Quantity__c` … `Year_12_Quantity__c` should drive the split. No test order is multi-year yet.
3. **Pending design/business decisions:** possibly drop Save/Cancel and save each field as it changes; how the panel should behave under Lightning Out (iframe on another site, where the sticky approach likely won't work; fallback is a fixed-height card).
4. **Program grouping:** the list groups by the combined program text ("Amplify ELA, CKLA" is its own group). Unresolved.
5. **Customer quote:** blank on all custportal test orders, so the quote line is hidden.
6. **Shipment Status Page:** place it on `/shipment-status` and publish; confirm status colors with design; decide whether a logged-in user needs a "← All orders" link (the demo has one; left out because guests open the page from email). The header Account is the opportunity's account, which can differ from the BSO's (it does on the seeded order).
