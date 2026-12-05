# PDR Deprecation: Jira Story Plan (Draft)

Planning only. Nothing has been written to Jira or built.

**How to respond:** type your notes on the `**Comment:**` line under any item, or on the `**A:**` line under each question. Leave a line blank to accept the item or default as written. Useful shorthand: `OK`, `Cut`, `Defer`, `Merge with <ticket>`, `Rename: ...`.

**Sources:** Business Requirements CSV (column H), Jira initiative BZDI-109, and active flows and data in **Production** (read-only, retrieved 2026-11-25).

---

## 1. Current-state findings

These shape the plan. Correct anything that's wrong.

| # | Finding | Comment |
|---|---|---|
| F1 | **Portal intake** (`PD_Request_New_Customer_Portal_Input`) already saves session details straight to each SA through a subflow, before the customer clicks Submit. It then creates the PDR and the records linking it to SAs and session topics, sets SA Portal Status (`Customer_Status__c`) to "Request Submitted", and sets the onboarding checklist PD stage and reason. | |
| F2 | **Multi-SA "overwrite" (Req 4)** happens at the PDR level: `PD_Request_Set_Earliest_Preferred_Dates` copies the earliest SA dates up to the PDR and sets the Work Order scheduling status. SA-level data is mostly already per-appointment. | |
| F3 | **Incomplete state (Req 8/27)** exists because SAs are saved before Submit. If the customer leaves early, the SAs are updated but there's no PDR. SA Portal Status has no "Draft" value. | |
| F4 | **Help requests** create a PDR of type "Customer Requests Assistance". A record-triggered flow then starts the "PD Request Help Needed" onboarding process and sets the checklist stage. | |
| F5 | **Change requests:** SAs not yet scheduled are edited directly. Scheduled SAs get a "Customer Change Request" PDR (`PD_Request_Modify_Scheduled_SA_and_Create_PD_Request`). Prior values are not captured. | |
| F6 | **Ownership:** `PD_Request_Object_WF_Rule_Replacement` assigns every new PDR to the Professional Development queue. | |
| F7 | **Onboarding checklist dates:** `Onboarding_Checklist_Rollup_of_Onboarding_Actions` fills `PDR_Customer_Submitted_Date__c` and `PDR_Internal_Submitted_Date__c` by querying PDRs. | |
| F8 | **PDR approval flows** (Approval Orchestration, Steps Evaluation, Update Approval Status, etc.) are all **inactive**, so there's nothing to replace. | |
| F9 | **PDR volume, last 12 months:** customer portal types about **2,250** (New Customer Request 1,860, Change Request 252, Assistance 141). Internal types about **12,000** (New Training Request 5,527, PD Strategist 2,559, PD Adjustment types 3,749, Exp. Date Exceptions 177). | |
| F9b | **PDR volume by account tier (`Account.Tier__c`), last 12 months.** Portal types are almost all Tier 3 (3, 3+, 3T): New Customer Request 1,822 of 1,860, Change Request 245 of 252, Assistance 139 of 141. Internal types on Tier 3 accounts total about 2,900: New Training Request 1,753, PD Adjustment types 933, PD Strategist 195, Exp. Date Exceptions 4. Tiers 1 and 2 had about 9,000 internal PDRs and almost no portal PDRs. | |
| F10 | **Reports:** about **370** reports have "PDR" or "PD Request" in the name; **65** were run in the last 90 days. | |
| F11 | **SA field history tracking is at the 20 of 20 field limit**, so Req 5 ("view original values") can't be met by tracking more fields. | |
| F12 | **Fields already on the SA:** `Training_Contact__c` (lookup), `Training_Contact_Information__c` (text), `Training_Location__c` (free text), text shipping fields, `Multi_Trainer_Event__c` and `Multi_Trainer_Event_Lead__c`, Preferred Training Dates 1–3. | |
| F13 | **SA Portal Status values:** Available to Schedule, Request Submitted, Change Request Submitted, Scheduled, Completed, Closed. | |

---

## 2. Scope questions

**Q1. Are internal PDRs in scope?**
The initiative says "T3", but Req 14 ("standardized intake across all tiers and submitters") and Req 15 ("all dependent processes") reach the internal `Create_a_PD_Request` flow, which creates about 5 times the volume of the portal (F9).
**Default:** this project covers the Tier 3 customer portal only. Internal PDR types stay as-is and become a separate later initiative, and Req 14 is reworded to match.
**A:**

**Q2. Should change requests on unscheduled SAs also become Cases?**
Today only changes to scheduled SAs create a PDR (F5).
**Default:** no. Customers keep editing unscheduled SAs directly, and only scheduled-SA changes create a Case.
**A:**

**Q3. Where are "prior vs. requested" values stored (Req 5)?**
SA history tracking is full (F11).
**Default:** snapshot fields on the change-request Case (field name, prior value, requested value), designed in BZSF-2368.
**A:**

**Q4. Should the existing stories be consolidated into fewer epics?**
They are spread across 7 draft epics under BZDI-109.
**Default:** keep the 7 epics and put new stories in the best-fit epic (shown in each table below).
**A:**

---

## 3. Existing Jira: what to do with each ticket

| Ticket | Summary | Proposed action | Comment |
|---|---|---|---|
| BZSF-2434 | Define future-state L3 PD scheduling process | Keep, Phase 0 | |
| BZSF-2368 | L3 - Define SA review status model | Keep, Phase 0; expand to cover Draft and change-request snapshots | |
| BZSF-2363 | Create customer PD scheduling wireframes | Keep, Phase 0 | |
| BZSF-2364 | POC customer PD scheduling options and status experience | Keep, Phase 0 | |
| BZSF-2369 | Configure SA review statuses and data | Keep, Phase 1; expand | |
| BZSF-2367 | Route PD change requests to the PD queue | Keep, Phase 1 | |
| BZSF-2365 | Prevent customers from creating Tier 3 PDRs | Keep, Phase 3 | |
| BZSF-2366 | Replace change-request PDR creation with Case routing | Keep, Phase 3; add prior vs. requested values | |
| BZSF-2370 | Build PD Ops single-point review workspace | Keep, Phase 4 | |
| BZSF-2371 | Route and notify PD Ops of review-ready work | Keep, Phase 4 | |
| BZSF-2079 | Location address verification on PD scheduling page | Keep, Phase 5; expand for Req 22 | |
| BZSF-2080 | Contact lookup on PD scheduling page | Keep, Phase 5 | |
| BZSF-1987 | Spike: Y3 and tutoring users can submit portal changes | Use as input to the Req 25 story | |
| BZSF-2093 | Onboarding checklist PD Ops owner uses the PD queue | Fold into the Phase 2 ownership story | |
| BZSF-1657 | Bug: New Customer Portal Input fails on Opps with no Primary Quote | Likely cancel (flow is being replaced) | |
| BZSF-2574 | Bug: Change Request flow update failure | Likely cancel (flow is being replaced) | |
| BZSF-2063 / 2064 | Tier 3 current-state map and edge-case review | Already canceled; no action | |

---

## 4. Proposed stories, in order

### Phase 0: Decisions

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P0-1 | Future-state L3 process map | all | BZSF-2434 | BZSF-2353 | |
| P0-2 | SA review status model: Draft vs Submitted, how change and help requests appear, change-request snapshot design | 5, 8 | BZSF-2368 | BZSF-2356 | |
| P0-3 | Wireframes and proof of concept | 4, 11, 26, 27 | BZSF-2363 / 2364 | BZSF-2356 | |
| P0-4 | **Spike: PDR dependency inventory.** Reports in use, list views, 2 portal navigation menu items, PD record page, `dlrs_PD_RequestTrigger` rollup trigger, email templates, Looker (CUST-513) | 15, 19 | **New** | BZSF-2353 | |

### Phase 1: Data foundation on the SA and Case

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P1-1 | Add review statuses and fields to the SA: Draft / Submitted / Change Submitted, submitted date, submitted by, internal vs customer | 1, 8, 21 | BZSF-2369 (expand) | BZSF-2356 | |
| P1-2 | PD Case record type with "Scheduling Help" and "Change Request" types, plus snapshot fields for prior and requested values | 5, 6, 7 | **New** | BZSF-2354 | |
| P1-3 | Route PD Cases to the Professional Development queue | 5, 7 | BZSF-2367 | BZSF-2354 | |
| P1-4 | SA report types with Account, AE, Tier, onboarding checklist, and support contacts | 18, 19, 20 | **New** | BZSF-2353 | |

### Phase 2: Move automation off the PDR (before PDR creation is turned off)

| ID | Story | Reqs | Flows affected | Ticket | Comment |
|---|---|---|---|---|---|
| P2-1 | Fill the checklist "submitted date" fields from SA submissions instead of PDRs (and rename the fields) | 17, 28 | `Onboarding_Checklist_Rollup_of_Onboarding_Actions` | **New** | |
| P2-2 | Update checklist PD stage and sub-stage on SA submission; end Tier 3 initial outreach on submission | 17, 28 | `PD_Request_New_Customer_Portal_Input`, `Customer_Onboarding_Create_New_PD_Tier_3_Instance` | **New** | |
| P2-3 | Move the "earliest preferred dates" and Work Order scheduling status logic to an SA trigger | 4, 21 | replaces `PD_Request_Set_Earliest_Preferred_Dates` | **New** | |
| P2-4 | Start the "Help Needed" onboarding process from a help Case instead of a PDR | 6, 7, 17 | replaces `Customer_Onboarding_Create_New_PD_Request_Help_Needed_Instance` | **New** | |
| P2-5 | Default ownership and queue assignment without the PDR (fold in BZSF-2093) | 1, 5, 14 | replaces `PD_Request_Object_WF_Rule_Replacement` | **New** + BZSF-2093 | |

### Phase 3: Portal cutover

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P3-1 | New request: stop creating the PDR and its linking records; set SA status to Submitted | 1, 21 | BZSF-2365 | BZSF-2354 | |
| P3-2 | Complete-all-appointments: submit one SA at a time, with no shared summary dates | 4 | **New** | BZDI-165 | |
| P3-3 | Change request creates a Case with prior and requested values | 5 | BZSF-2366 (expand) | BZSF-2354 | |
| P3-4 | "Get help" creates a PD Case and doesn't require an SA | 6 | **New** | BZSF-2354 | |

### Phase 4: PD Ops and CS working views

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P4-1 | PD Ops single-point review workspace; PD Ops schedule from the fields on the SA without re-entering data | 1, 2, 7, 14, 28 | BZSF-2370 | BZSF-2356 | |
| P4-2 | Routing and notification of review-ready work | 1 | BZSF-2371 | BZSF-2356 | |
| P4-3 | CS/Sales view of SA scheduling status, plus in-system messaging (Chatter on the SA may be enough) | 18, 20 | **New** | BZSF-2356 | |

### Phase 5: Portal guardrails

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P5-1 | Training location as a structured address, defaulting to the account address | 22 | BZSF-2079 (expand) | BZSF-2078 | |
| P5-2 | Contact lookup with multiple contacts | 10 | BZSF-2080 | BZSF-2078 | |
| P5-3 | Field validation and required-field guidance: show customers which fields are required before they submit; attendee caps (30/35); distinct preferred dates | 11, 16 | **New** | BZSF-2078 | |
| P5-4 | Shipping address must be complete and not a PO Box; flag invalid addresses | 23 | **New** | BZSF-2078 | |
| P5-5 | Inline guidance and date rules for AM/PM and half-day bundles (mCLASS intervention bundles excluded) | 26 | **New** | BZSF-2078 | |
| P5-6 | Portal shows only PD eligible for self-scheduling; PD Ops view of eligible items that can't be self-scheduled (builds on BZSF-1987) | 25 | **New** | BZSF-2078 | |

### Phase 6: Drafts and follow-up

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P6-1 | Save and resume with Draft status | 8, 27 | **New** | BZDI-167 | |
| P6-2 | 7-day reminder to customers with incomplete requests | (unnumbered row after Req 8) | **New** | BZSF-2355 | |
| P6-3 | PD Ops "reset request" action | (same row) | **New** | BZSF-2355 | |

### Phase 7: Confirmations

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P7-1 | Confirmation email on submit, and again 7 days before the session (the existing Work Order HTML table flow may be reusable) | 13 | **New** | BZSF-2356 | |

### Phase 8: Retire the PDR for Tier 3

| ID | Story | Reqs | Ticket | Epic | Comment |
|---|---|---|---|---|---|
| P8-1 | Remove PDR portal navigation items and change-request launch points; set PDR portal flows to inactive | 15 | **New** | BZSF-2354 | |
| P8-2 | Migrate in-use reports; decide how historical PDRs are handled | 15, 19 | **New** | BZSF-2353 | |
| P8-3 | Cancel or close BZSF-1657 and BZSF-2574 | n/a | existing | n/a | |

### Deferred (Could Have, marked out of scope in the CSV)

| Req | Topic | Proposed | Comment |
|---|---|---|---|
| 3 | Internal users submitting on a customer's behalf through the portal | Defer | |
| 9 | Check selections against licenses and line items (blocked on quote-to-cash data) | Defer | |
| 12 | Multi-site visibility without PQ codes | Defer | |
| 24 | Automatic multi-trainer event flagging | Defer | |

---

## 5. Gaps in the requirements document

| # | Gap | Comment |
|---|---|---|
| G1 | **Req 26, 4th user story.** The full text in the CSV is: *"As a member of PD Operations, I want each Service Appointment related to a bundle of half-day sessions"*. It has no "to have…" and no "so that…". The AM/PM story above it continues *"…to have the appropriate information for its half of the session, so that I can avoid manual corrections during the scheduling process."* Should this one end the same way? | |
| G2 | **Reminder row:** the row after Req 8 has no requirement number. | |
| G3 | ~~Req 2 and Req 16 overlap.~~ **Resolved:** they have different audiences. Req 2 is for PD Ops: schedule from the fields on the SA without re-entering data. Req 16 is for customers: know which information is required before submitting. Story mappings updated. | Resolved |
| G4 | **Req 14 vs. the Tier 3 scope.** Req 14 asks for one intake queue and one workflow "across all tiers and submitters". The project only removes the Tier 3 portal PDR. PDR volume by tier, last 12 months (F9b): portal PDRs are about 98% Tier 3 (2,206 of 2,253), but Tier 3 accounts also had about **2,900 internal PDRs**, more than their portal PDRs. Tiers 1 and 2 had about **9,000** PDRs, all internal. If only portal PDRs go away, PD Ops gets a new SA-and-Case workflow for Tier 3 portal requests and keeps the PD Request queue for everything else, including internal requests on Tier 3 accounts. That is the split process Req 14 says to avoid. Options: (a) reword Req 14 to "all Tier 3 customer portal submissions" and accept two paths for now; (b) also move internal Tier 3 requests (`Create_a_PD_Request`) off the PDR, which makes the project much bigger; (c) keep Req 14 as the long-term goal and track it in a follow-on initiative. | |

---

## 6. Anything else

**Comment:**
