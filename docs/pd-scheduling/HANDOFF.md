# Handoff: PD Scheduling LWCs (as of 2026-12-05)

Where the PD Scheduling portal work stands, so the next session can pick it up. Read `docs/lwc-design-code-standards.md` and `docs/pd-scheduling/custportal-test-data.md` first.

## Ground rules (carry these over)

- **Org:** custportal sandbox, alias `AmplifyCustPortal`, site "Amplify Customer Portal" (LWR). Deploy with
  `sf project deploy start -o AmplifyCustPortal --ignore-conflicts -d <path> [-d <path>…] --wait 10`.
  Never mix `-m` with `-d`: the deploy silently does nothing. Check the result (`sf project deploy report --use-most-recent`) before reporting success.
- **LWR:** after a component deploy, the site must be **republished** and hard refreshed to show changes.
- **Git:** work account, remote `git@github-amplify:crouseamplify/customerPortal.git`. All portal LWC work goes on branch **`customer-portal-admin`** (never `main`, which is a GitHub Pages site). SSO work is on `sso-keycloak-customer-portal`. Commit and push only when asked.
- **Design:** product design owns the colors. Don't change them, even for contrast; report it instead.
- Change only what was asked. Anything not checked in the browser gets reported as unverified.

## What's built and committed (commit `1989d8c`, pushed)

| Piece | What it does |
|---|---|
| `pdSchedulingSessions` | The page: tabs (To Schedule / Scheduled / Completed), card grid, loading and error states. Loads data from `PdSchedulingController.getDashboard()`. Opens both popups. |
| `pdSessionCard` | One session card. Status chip and action per status. Description clamped to 3 lines with Show more / Show less. |
| `pdScheduleModal` | 3-step scheduling popup (Session details, Contact and materials, Review). Our own close X, sticky step tracker, preferred dates (no duplicates, no past dates), Start/End time picker, address pickers with an "add a new address" sub-screen (breadcrumb + slide). |
| `pdChangeRequestModal` | "Request a change" popup on Scheduled and Request submitted cards. Session + current date in a grey box, reason chips, dates and time when "Date or time" is picked, details, contact (First/Last, Email, Phone rows). **Front end only**: on submit the card turns to "Change requested" in memory; nothing is saved. |
| `pdSchedulingUtils` | Shared constants and helpers: statuses, tabs, change reasons, date fields and duplicate check, `reportFieldsValidity`, phone pattern and `cleanPhoneInput`. |
| `portalModalStyles` | Shared popup CSS (frame hooks, headings, grids, oval buttons, footer). |
| `portalAddressForm` | Add-address form used by the schedule popup's sub-screen. |
| `PdSchedulingController` (with sharing) / `PdSchedulingDataService` (without sharing, system mode) | Read-only data: sessions for the user's accounts (scope from the `CALM_Portal_Get_User_Details` flow), matching topics, addresses, user contact. Hides To Schedule / Draft items whose line item or work order is Expired or Closed. |
| `PdSchedulingControllerTest` | 14 tests, all passing. Coverage: controller 96%, data service 100%. |
| `PDSched_Dashboard_Execute` | Permission set for the controller. Assigned to test user Courtney (`005AK000008yTAeYAM`) only. |

### Popup conventions

- Our own close X: the modal sets `data-portal-modal` on itself in `connectedCallback`, and the site head markup hides the built-in X with `.slds-modal:has([data-portal-modal]) .slds-modal__close { display: none; }`. Other modals keep the normal X.
- Frame colors come from hooks on the modal `:host` (in `portalModalStyles`): `--slds-c-modal-content-color-background`, `--slds-c-modal-footer-color-background`, `--slds-c-modal-sizing-border`.
- `lightning-input` / `lightning-combobox` change events leak out of custom components; inner handlers call `event.stopPropagation()`.

### Phone validation (both popups)

Letters and symbols other than digits, space, `( ) - . +` are stripped as typed. On blur/submit the value must be a US number: optional +1, area code with or without parentheses, separators space / - / . (area code and exchange can't start with 0 or 1). Extensions and international numbers are rejected. Rule lives in `PHONE_PATTERN` in `pdSchedulingUtils`.

## Not yet verified in the browser

The user hadn't confirmed these after the last deploys:
- Change request popup layout (session name in the grey box, contact rows).
- Phone stripping and the US format check in both popups.

## Known gaps / next steps

1. **Saving.** Nothing is persisted yet: not drafts, not scheduling requests, not change requests. The PDR record is being retired; change requests will become **Cases** (see `PDR-DEPRECATION-STORY-PLAN.md`). Drafts currently reopen with empty answers.
2. **Session topics:** the controller returns `PD_Session_Topic__c` options and `pdSchedulingSessions` passes the matching ones (by `topicKey`) into the schedule popup. The user hasn't yet confirmed the topic fields behave right with real data.
3. **Awaiting Customer Response** status isn't shown anywhere yet.
4. **Orphan in the org:** the `pdSchedulingMockData` bundle was deleted from the repo but still exists in custportal. Offered to remove it; not done.
5. Assign `PDSched_Dashboard_Execute` to other test users if needed.
6. **Stashed idea:** showing available FSL slots for scheduling (in project memory, not now).

## Test data gotchas (custportal)

Full details in `custportal-test-data.md`. In Apex tests:
- Service Appointment parent must be a WOLI, with `Work_Order__c` set.
- WOLI product needs `Product_Category__c = 'Professional Services'`; a trigger creates the PricebookEntry, so query it instead of inserting.
- The territory flow needs a Tier 3T account and a ServiceTerritory named "Inside/Small Accounts".
- Insert an expired WOLI already expired (`Expiration__c = true`); updating one to Expired fires automation that fails.
- Long test runs: run async and poll the test run id.
