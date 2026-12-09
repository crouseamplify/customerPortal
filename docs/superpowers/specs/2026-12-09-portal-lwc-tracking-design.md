# Portal analytics for the portal LWCs

Date: 2026-12-09
Status: Approved (Shipping addresses first)

## Intent

The portal LWCs replace screen flows and will run on the external site through Lightning Out. They keep recording `Portal_Analytics__c` events, but without flow terminology, and with a session Id that survives Lightning Out. Shipping addresses is first; PD Scheduling and Order management follow the same pattern.

## What changed from the flows

| Topic | Flows | LWCs |
|---|---|---|
| Section | `Flow_Name__c` (e.g. `CALM Portal \| Edit Shipping Addresses`) | `Page_Name__c` = section name: `Shipping addresses`, `PD Scheduling`, `Order management`. Flow Name, Interview Id and Cycle Id stay blank |
| Linking start to finish | Flow Cycle Id | The start call returns the record Id; the finish updates that record |
| Session Id | Read from the site-wide `portalTracker`; under Lightning Out a new random Id per event | Shared module `c/portalTracking` reads `portal_session_id` from sessionStorage, or creates and saves it. One session per browser tab across all sections (the external site is one domain, sections are separate pages). A new Id when the signed-in user changes |
| Timing | Start and end stamped on every record | Only measures how long a **saved** add or edit takes: Started records get the start time; saved records get end time and duration |
| Completed | Flow reached its end | **Saved** (true only on Created, Edited, Deactivated) |
| Page URL | Full URL; failed when over 255 characters, so it was disabled | Last 255 characters. Under Lightning Out this is the component's frame address, not the external page |
| Referrer URL | Last portal page, from `portalTracker` | Blank (see Open items) |
| Environment | Site name, or `Amplify Salesforce` | Site name on an Experience Cloud site; `Admin Portal` everywhere else (Lightning Out) |
| Device, browser, OS, screen, language, time zone | `flowPortalTracker` via `c/portalTrackerUtils` | Same parsers (`c/portalTrackerUtils`), so values match the page tracker's |
| Viewport | Browser window size | Not recorded: under Lightning Out the component runs in a frame, so it would be the frame's size |
| Logged In As User Session | From `portalTracker` | Not set: "Login As" is a Salesforce feature and the flag is deprecated |

Tracking never blocks the user: failures are swallowed.

## Shipping addresses events

| Moment | Record | Event Type | Start | End, duration | Completed | Shipping Address |
|---|---|---|---|---|---|---|
| List shows (first load and every return) | new | Shipping Address Viewed | – | – | false | – |
| New opens | new | New Shipping Address Started | ✓ | – | false | – |
| New saved | updates New Started | Shipping Address Created | ✓ | ✓ | true | new address |
| Edit opens | new | Edit Shipping Address Started | ✓ | – | false | ✓ |
| Edit saved | updates Edit Started | Shipping Address Edited, or Shipping Address Edited - Open Order Allocations Updated when the address was copied | ✓ | ✓ | true | ✓ (original) |
| Deactivated | updates Edit Started | Shipping Address Deactivated | ✓ | ✓ | true | ✓ |
| Cancel, back link, breadcrumb, closing the tab, Edit's "add a new address" link | no update | Started record stays as is | ✓ | – | false | as above |

Cancelling and leaving are the same thing (nothing was committed). Edit's "add a new address" link counts as leaving Edit, then New Started.

`Event_Type__c` is an unrestricted picklist, so the new values save without a field change.

Related behaviour change: in Edit, Save stays disabled until something changes.

## Before deploying past Dev1

- Relabel or replace `Flow_Start_Time__c`, `Flow_End_Time__c`, the duration fields and `Flow_Completed__c` (their meaning changed above).
- Review the referrer (below).

## Open items

- **Referrer.** It meant "how someone landed on the current page", which the page-level tracker supplied. Nothing supplies it under Lightning Out. Review later; options include the external site passing it in, or the LWCs saving the last section to sessionStorage.
- **Flows under Lightning Out (`loFlowHost`).** `flowPortalTracker` reads the same `portal_session_id` key, so flows in the same tab may pick up the LWCs' session Id. Untested.
- **Fault paths.** Reviewed separately.
