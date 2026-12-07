# Order Allocation Manager: custportal test data

Seeded 2026-12-06 for test user Courtney Ortega (`005AK000008yTAeYAM`, contact account Oakland Unified School Dist `001AK00000S5TvvYAF`). Existing custportal orders were re-pointed to Oakland rather than copied from Staging.

## Orders by stage

| Stage | Order (BSO) | Request (OAR) | Sites |
|---|---|---|---|
| Open, nothing allocated | PQ 260209-510044 `aFUAK00000003io4AA` | `aFXAK000000IC9B4AW` (new, Open) | none |
| Open, in progress | PQ 240410-351561 `aFUAK00000003ig4AA` | `aFXAK000000IBxu4AG` Open | Lower Campus: In Progress, Premium; Upper Campus: Confirmed, Enhanced Plus |
| Submitted | PQ 250818-464814 `aFUAK00000003kM4AQ` | `aFXAK000000IBza4AG` Submitted | LEARN Hunter Perkins: Submitted |
| Processing | PQ 240807-383273 `aFUAK00000003kK4AQ` | `aFXAK000000IBzY4AW` Sync Completed | LEARN Romano Butler: Sync Completed |

## What changed (original values, to undo)

- **Orders:** all four set to Account = Oakland, Status = In Progress - Year 1, Visible.
  - Before: 260209-510044 was on North Country Su 31 `001AK00000S5TvsYAF`; 240410-351561 was Fully Shipped (already Oakland); 250818-464814 was on Learn Chtr Sch Hunter Perkins `001AK00000S5ZZoYAN`; 240807-383273 was on Learn Chtr Sch Romano Butler `001AK00000S5ZZuYAN`.
- **Requests:** `aFXAK000000IBxu4AG` was Submitted; `aFXAK000000IBzY4AW` was Submitted. `aFXAK000000IC9B4AW` was inserted.
- **Sites:**
  - `aFZAK00000003Z04AI` and `aFZAK00000003Z14AI` (Lower and Upper Campus) were Sync Completed, Lock_Allocation__c true, Confirmed 2024-06-21, no service level. Confirmed_Date__c was cleared on Lower Campus.
  - `aFZAK00000003ah4AA` was Sync Completed. Its Related_Account__c and the Related_Account__c of `aFZAK00000003af4AA` were moved to Oakland.
- **Order lines:** the 83 lines on 240410-351561, 250818-464814 and 240807-383273 had Remaining_Quantity__c = 0 (fully shipped). It was set to Quantity__c so the grid's Remaining > 0 filter shows them.

Ship-to contacts and addresses on the moved sites still belong to their original accounts. The grid adds a site's current contact and address to the choices, so they still show.

## Shipment Status Page data (seeded 2026-12-07)

Copied from Staging opportunity `006PD00000JEdhhYAD` (MI - Flushing CSD - CKLA, PQ 250812-462541) onto the Processing order's opportunity `006AK00000LJhrZYAT` (Quote_Number__c **PQ 261106-585559**, account Learn Chtr Sch Romano Butler). Lookups to the opportunity, account and BSO point at custportal records; products were matched by ISBN (all 57 matched).

| Object | Inserted |
|---|---|
| Fulfillment_Sales_Order__c | 15 |
| Fulfillment_Sales_Order_Item__c | 351 |
| Order_Fulfillment__c | 6 |
| Order_Fulfillment_Items__c | 97 |
| Tracking_Information__c | 97 |

Every inserted Id is in `ssp-seed-created-ids.json` (delete in reverse order to undo). One change after the copy: Order_Fulfillment__c `aA2AK0000004Coz0AE` (ECC- DK) Overall_Shipment_Status__c Delivered → In Transit, so one location has a Shipped (not yet delivered) shipment.

What the page shows: 14 locations, 23 deliveries — items in preparation (estimated 9/24/2026 – 10/9/2026, or date pending), 5 delivered shipments and 1 shipped (ECC- DK), all UPS GROUND.

Link: `/shipment-status?token=<Opportunity.Customer_Portal_Quote_Token__c>`. The token formula changes with the time, but every version decodes to the same quote number; `0426179559435853110605` is one that works. No `Integration_Data_Sync__c` record exists in custportal, so "Data last updated" shows "—".

## Affiliated account (2026-12-07)

- PQ 250818-464814 `aFUAK00000003kM4AQ` moved back to Learn Chtr Sch Hunter Perkins `001AK00000S5ZZoYAN` (it was on Oakland `001AK00000S5TvvYAF`).
- New `Affiliations__c` `aFTAK0000002Nbd4AE`: Courtney's contact `003AK00000OoHt1YAF` → Hunter Perkins, Status Current, Primary false.
- Result: the order shows on Courtney's list through the affiliation. It is Submitted, so it can't exercise the affiliated Submit block; that needs an Open order on an affiliated account.
- Undo: delete the affiliation and set the order's Account_Name__c back to Oakland.

## Locked orders (2026-12-07)

- PQ 240410-351561 `aFUAK00000003ig4AA` (Open, in progress): RMA_Status__c null → **RMA in Progress**. Shows "Return in progress"; grid read-only.
- PQ 241021-401736 `aFUAK00000003ii4AA`: Hide_BSO_From_Customer__c Visible → **Hidden**. Shows "Adjustment in progress".
- Undo: clear RMA_Status__c on the first; set Hide_BSO_From_Customer__c back to Visible on the second.
