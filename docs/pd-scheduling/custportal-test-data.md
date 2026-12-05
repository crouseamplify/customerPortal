# PD Scheduling test data in custportal

Test data for building the PD Scheduling LWCs in the custportal sandbox (`AmplifyCustPortal`), created 2026-12-05. It copies a real Tier 3T account in Staging: Creighton Pub School Dist 13 (`0013400001XZ3V7AAL`), Work Order WO-032134.

## How PD sessions are modeled

```
Account (Tier__c)
 └─ WorkOrder        Service_Type__c = 'PD', Opportunity__c, Pricebook2Id
     └─ WorkOrderLineItem   one per purchased PD product (PricebookEntryId → Product2)
         └─ ServiceAppointment   one portal "session" card (ParentRecordId = WOLI)
```

| Card element | Source |
|---|---|
| Title | `Training_Product_Delivered_Name__c` (formula: `Training_Product_Delivered__r.Name`, a Product2) |
| Status | `Customer_Status__c` ("SA Portal Status") |
| PO / PQ Number | `PO_Number__c` / `PQ_Number__c` (formulas: `Opportunity__r.PO__c` / `Opportunity__r.Quote_Number__c`) |
| Session Category (Launch, Strengthen, Coach, Advance…) | `Professional_Services_Session_Category__c` (formula from the Product2 field of the same name). The SA also has its own picklist copy, `PS_Session_Category__c`. |
| Product Family | `Product_Family__c` (text on the SA). Product2 has `Family`. |
| Length | Product2 `Professional_Services_Session_Duration__c` ("60 mins", "1/2 day", "1 day"); SA `Duration` + `DurationType` hold hours. |
| Session date | `Date_to_Schedule__c`, `SchedStartTime` / `SchedEndTime` |
| Topic | `Session_Topic__c` (text). Chosen from `PD_Session_Topic__c` records matched on the product's Family, Duration and Category (see `SessionTopicControllerLWR` in Staging). |

Portal reads in Staging: `PD_Request_New_Customer_Portal_Input` (available sessions), `PD_Request_Customer_Portal_Change_Request`, `PD_Requests_Show_Completed_Service_Appointments`, and the `customerSessionTopicSelectorLWR` LWC.

## Changes made in custportal

**Metadata (in this repo):**
- `ServiceAppointment.Customer_Status__c`: new value **Draft** (customer started scheduling but hasn't submitted).
- `ServiceAppointment.Draft_Step__c`: Number(1,0). The last scheduling step completed while in Draft (shown as "Incomplete (n/3)").
- Permission set `PDSched_DraftStep_Write`: read/edit on `Draft_Step__c`, assigned to the admin user. Portal users don't need it; the PD Apex reads in system mode.

**Metadata (copied from Staging, not in this repo):** the 9 picklist fields on `PD_Session_Topic__c` (Category, Customer Facing Product Family, Customer Facing Topic, Duration, Family, Grade Band, Product to Schedule, Product Edition, Session Topic to Schedule) were deployed from Staging so the topic values match.

**Data:**
| What | Id / detail |
|---|---|
| Account Oakland Unified School Dist `001AK00000S5TvvYAF` | `Tier__c` changed **2+ → 3T** (test user Courtney Ortega, `005AK000008yTAeYAM`) |
| OperatingHours "New York Operating Hours" | `0OHAK000003bPTx4AM` |
| ServiceTerritory "Inside/Small Accounts" | `0HhAK0000001j7x0AA`. custportal had no territories, which made every SA insert fail in `FSL_SA_Set_Territory_on_Create` (Tier 3 accounts map to this territory by name). |
| WorkOrder (PD, In Progress, Opportunity `006AK00000LJeXDYA1`) | `0WOAK000006NNBn4AO` |
| 10 WorkOrderLineItems + 10 ServiceAppointments | below |
| PD_Session_Topic__c | 340 active customer-facing topics from Staging. The other 271 customer-facing topics in Staging are inactive and use inactive picklist values, so they were not loaded. |

| Key | SA | Product | Portal status | Date |
|---|---|---|---|---|
| A1 | `08pAK000000BLdpYAG` | ELA 2nd Ed Strengthen: Focus Training (1 Hour Remote) | Available to Schedule | |
| A2 | `08pAK000000BLdqYAG` | ELA 2nd Ed Coaching Session (1/2 Day Remote) | Available to Schedule | |
| A3 | `08pAK000000BLdrYAG` | CKLA 3rd Ed Coaching Session (1 Day Onsite) | Available to Schedule | |
| A4 | `08pAK000000BLdsYAG` | CKLA 3rd Ed Coaching Session (1 Day Onsite) | **Draft**, step 2 | |
| R1 | `08pAK000000BLdtYAG` | CKLA 3rd Ed K-2 OR 3-5 Initial Training (Two 1/2 Days Remote) | Request Submitted | 2027-01-20 |
| R2 | `08pAK000000BLduYAG` | same | Request Submitted | 2027-01-21 |
| S1 | `08pAK000000BLdvYAG` | CKLA 3rd Ed K-2 OR 3-5 Strengthen Training (1/2 Day Remote) | Scheduled | 2027-02-02 |
| S2 | `08pAK000000BLdwYAG` | same | Scheduled | 2027-02-02 |
| C1 | `08pAK000000BLdxYAG` | CKLA 3rd Ed K-2 OR 3-5 Initial Training (Two 1/2 Days Remote) | Completed | 2026-07-14 |
| C2 | `08pAK000000BLdyYAG` | same | Completed | 2026-07-15 |

Dates were shifted from Staging so Scheduled and Request Submitted sessions are in the future relative to December 2026.

## Removing it
Delete the SAs, then the WOLIs, then the Work Order (by the Ids above); set Oakland's `Tier__c` back to `2+`. The territory, operating hours and topics can stay.
