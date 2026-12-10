# Order Allocation Manager: Dev1 test data

Seeded 2026-12-10 in Dev1 (`AmplifyDev1`) for test portal user `crouse+p1715@amplify.customer` (`005Ei00000u0fB4IAI`, contact Portal Tester `003Ei00002M3ng1IAB`, a Materials Contact). Everything is on the user's contact account, New Portal Account Test `001Ei00002TsewPIAR`, with no child or affiliated accounts. Nothing existing was changed except the side effect noted at the end. Unlike custportal, every record is new. Order lines, site quantities and shipment data were copied from the custportal seed (see `custportal-test-data.md`), with products matched by ISBN.

Every inserted Id is in `dev1-seed-created-ids.json` (929 records), in insert order. Delete in reverse order to undo.

## Orders by stage

Each order has its own new Opportunity, and its PQ is that opportunity's auto-numbered `Quote_Number__c`. The list shows the statuses below; they were checked by calling `OrderAllocationController.getOrders` / `getOrderDetail` and `ShipmentStatusController.getShipmentStatus` as anonymous Apex with the Test User ID.

| Stage (list shows) | Order (BSO) | Opportunity | Request (OAR) | Sites | Lines (copied from custportal) |
|---|---|---|---|---|---|
| Not started | PQ 261210-518579 `aFUEi00000053OfOAI` | `006Ei00000r79mSIAQ` Closed Won | none | none | 16 Science (from 241021-401736) |
| Open, nothing allocated | PQ 261210-518581 `aFUEi00000053OgOAI` | `006Ei00000r7ER8IAM` Free Pilot Closed Won | `aFXEi000001HJnFOAW` Open | none | 12 Science (from 260209-510044) |
| Open, in progress | PQ 261210-518582 `aFUEi00000053OhOAI` | `006Ei00000r7ER9IAM` Closed Won | `aFXEi000001HJnGOAW` Open | Lower Campus `aFZEi0000006w4XOAQ`: In Progress, Premium (Lincoln Elementary). Upper Campus `aFZEi0000006w4YOAQ`: Confirmed, Enhanced Plus (Roosevelt Middle, ship-to "second new account") | 42 ELA/CKLA (from 240410-351561), custportal quantities |
| Submitted | PQ 261210-518583 `aFUEi00000053OiOAI` | `006Ei00000r7ERAIA2` **Committed** | `aFXEi000001HJnHOAW` Submitted | District Central Office `aFZEi0000006w4ZOAQ`: Submitted, locked | 21 Science refill kits (from 250818-464814) |
| Processing | PQ 261210-518584 `aFUEi00000053OjOAI` | `006Ei00000r7ERBIA2` **Committed** (Renewal) | `aFXEi000001HJnIOAW` Sync Completed | District Warehouse `aFZEi0000006w4aOAA`: Sync Completed, locked | 20 CKLA (from 240807-383273) |
| Shipped (Track Shipment) | PQ 261210-518585 `aFUEi00000053OkOAI` | `006Ei00000r7ERCIA2` Renewal Closed Won | `aFXEi000001HJnJOAW` Sync Completed | Fremont High School `aFZEi0000006w4bOAA`: Sync Completed, locked | 20 CKLA; BSO Status Fully Shipped |
| Locked: Return in progress | PQ 261210-518586 `aFUEi00000053OlOAI` | `006Ei00000r7ERDIA2` Closed Won | `aFXEi000001HJnKOAW` Open | Lincoln Elementary School `aFZEi0000006w4cOAA`: In Progress | 12 Science; `RMA_Status__c` = RMA in Progress |
| Locked: Adjustment in progress (shows Shipped) | PQ 261210-518587 `aFUEi00000053OmOAI` | `006Ei00000r7EREIA2` Closed Won | `aFXEi000001HJnLOAW` Submitted | Roosevelt Middle School `aFZEi0000006w4dOAA`: Sync Completed, locked | 16 Science; Status Fully Shipped, `Hide_BSO_From_Customer__c` = Hidden |

Notes:

- **Differences from custportal:**
  - The Submitted and Processing orders' opportunities are **Committed**, not Closed Won. A submitted order on a Closed Won opportunity shows **Shipped**, so in custportal those two orders show Shipped. To match custportal, set those opportunities' StageName to Closed Won.
  - The return lock is on its own order, so the in-progress order stays editable. In custportal the lock is on the in-progress order.
  - There is also a "Not started" order with no request.
- **Dates:** the editable orders run 2026-07-01 to 2027-06-30 (Current Year 1), and their site delivery dates are in January 2027. The Processing and Shipped orders run 2025-07-01 to 2026-06-30. The adjustment-lock order runs 2024-07-01 to 2025-06-30.
- **Order lines:** `Remaining_Quantity__c` = `Quantity__c` on every line, so the grid shows them all, as in custportal. `Ordered_Quantity__c` was left blank on purpose. When it's set, `CALM_Portal_Create_Prior_Year_Order_Allocation_Product_Placeholder` creates "Processed" placeholder site quantities, and those would lower Available.
- **Grades:** 144 of 159 lines have a product with `Grade_Level__c`, so Sort by Grade has data. The ungraded lines are mostly ELA writing journals and student editions.
- **Requests:** `Total_Order_Allocations__c` / `Created_Order_Allocation__c` are set to the site count. Every request has `Submit_your_alloc_reminder_Email_Sent__c` and `Prevent_Auto_Alloc_Reminder__c` true and `Send_Email_Notifications__c` = No, so no reminder emails go out.
- **Sites:** each site has one quantity row per order line, with the custportal site's quantities matched by ISBN. The return-lock site gets each line's full quantity. Days and hours are copied from the address. Garfield Elementary (new site) `aFYEi0000004dioOAA` has no days or hours and isn't used on any site, so picking it in Site Details shows the missing-delivery-details block.
- **Opportunity names:** Dev1 automation renamed most of the new opportunities to "2026 New - New Portal Account Test" and similar. Use the PO (`PT-1001` … `PT-1008`) or the quote number to tell them apart.

## Shipment Status Page data

The custportal SSP seed (`ssp-seed-created-ids.json`) was copied onto the Shipped order's opportunity `006Ei00000r7ERCIA2` (**PQ 261210-518585**). Account and BSO lookups point at the Dev1 account and the Shipped BSO. Products were matched by ISBN, and all matched.

| Object | Inserted |
|---|---|
| Fulfillment_Sales_Order__c | 15 |
| Fulfillment_Sales_Order_Item__c | 351 |
| Order_Fulfillment__c | 6 |
| Order_Fulfillment_Items__c | 97 |
| Tracking_Information__c | 97 |
| Integration_Data_Sync__c | 1 (`aCpEi00000049MTKAY`: Name "Order and Fulfillment Data", Source "Netsuite", last synced 2026-12-10 12:00 UTC) |

- **Email fields:** on the copied sales orders, `SSP_Email_Updates__c` is DO NOT EMAIL and `Ship_to_Contact_Email__c` is `portal.tester@example.invalid`, so no shipment emails go to the real school contacts.
- **What the page shows (verified):** 14 locations and 23 deliveries: 17 in preparation, 5 delivered and 1 shipped (ECC- DK, In Transit). The "Data last updated" line has a value.
- **Link:** `/shipment-status?token=<Opportunity.Customer_Portal_Quote_Token__c>`. The token formula changes with the time, but every version decodes to the same quote. `9926103585915189421007` is one that works (it decodes to PQ 261210-518585). Use it as the page's **Test token** in Builder.
- The adjustment-lock order (PQ 261210-518587) also shows Shipped with a token (`9926103587985185121043`), but it has no fulfillment data, so its Shipment Status Page is empty.

## Automation side effects

- **Contact changed:** `CALM_Portal_Invite_Contact_to_Portal_Using_BSO_Status` (BSO Status = In Progress - Year 1) changed Portal Tester's `Customer_Portal_Invite_Source__c` from "Internal Invitation" to "BSO". This was not reverted. Set it back by hand if it matters.
- **Order fields:** the BSO email flow wrote "BSO already staged the initial email for this contact." to `Automation_Audit__c` on the open orders.
- **What was set to keep automation quiet:** on the orders, `BSO_Initial_Email_Sent__c` and `MSCaseCreated__c` are true and `BSO_Emails__c` is DO NOT EMAIL. Sites have `Submission_reminder_sent__c` true.
- **Nothing else was created:** no Cases, Tasks or EmailMessages, and no extra site quantity rows. No automation was turned off.
