# Handoff: converting the HTML mockups to LWCs

Purpose: a new session will convert the static HTML mockups into Lightning Web Components, to find where the design runs into platform limits. This doc says where each mockup lives, what it contains, and what was decided. It does not say what the LWC work should be; get that from the user.

## Ground rules from the user (carry these over)

- Don't assume; ask when unclear. Keep changes minimal and in scope.
- Deploy to the **default org** only. Order Allocation work was queried against `-o AmplifyStaging`; the default org is AmplifyDev1. Confirm the org before any deploy.
- LWC work: the user's global rules require calling the LWC/Aura MCP guidance tools before implementing. Experience Builder property editors and Flow editors have their own rules (`lightning__PropertyEditor` vs `configurationEditor`).
- GitHub: work account only (`git@github-amplify:crouseamplify/<repo>.git`). Never put a token in a remote URL. Ask before pushing anything.
- Mockups are for getting stakeholders talking. The user repeatedly said not to over-build interactions or data fidelity.

## Where the mockups are

### In the `customerPortal` repo, `mockups/`

| File | What it is | Git state |
|---|---|---|
| `mockups/orderAllocationManager-allocation-table.html` | Order Allocation Manager, table mode | tracked |
| `mockups/orderAllocationManager-card-mode.html` | Order Allocation Manager, Card (Kanban) mode. Approved 2026-10-05, **not implemented in the LWC** | tracked |
| `mockups/orderAllocationManager-mobile.html` | Order Allocation Manager, mobile | tracked |
| `mockups/shipmentStatus-existing.html` | Capture of the existing Shipment Status page | tracked |
| `mockups/pdScheduling-dashboard.html` | **Professional Development Scheduling**: dashboard plus 3-step scheduling modal | **untracked** (not committed in this repo) |
| `mockups/assets/site-styles/` | Stylesheets from the Staging LWR site (SLDS, `dxp-*` styling hooks, `site-theme.css` with branding variables). Every mockup links these. | tracked |

Existing LWCs for the Order Allocation work are in `force-app/main/default/lwc/`: `orderAllocationManager`, `allocationsTable_v2`, `configureModal`, `createOAModal`, and `orderStatus*`. Card-mode decisions (data model, columns, read-only lock, open items) are saved in the project memory file `project_oam_card_mode.md`; read it before touching Card mode.

### Hosted demos (GitHub Pages, public repos under `crouseamplify`)

- **PD Scheduling:** https://crouseamplify.github.io/pd-scheduling-demo/ (repo `crouseamplify/pd-scheduling-demo`). `index.html` is an identical copy of `mockups/pdScheduling-dashboard.html` as of 2026-10-21. Local clone: `Code Projects/pd-scheduling-demo` (sibling of `customerPortal`).
- **Order Allocation:** https://crouseamplify.github.io/order-allocation-demo/ (repo `crouseamplify/order-allocation-demo`). It wraps the pages in a device-frame shell with screen-size controls. It is not cloned locally; clone it if you need its source.

If a mockup changes, the hosted copy is updated by copying the file over `index.html` in the demo repo and pushing.

### Planning doc

`docs/pd-scheduling/PLANNING.md` holds the PD Scheduling questions and the user's in-line answers. Most answers say "doesn't matter for the mockup". It is partly out of date; the built mockup is the source of truth. Answers that do carry real information are listed below.

## PD Scheduling mockup: what it contains

Single file: static markup, CSS, then one `<script>` with mock data at the top. In-memory only; nothing persists. "Today" is fixed at 2026-08-03 so the demo is stable. The design frame's gray side-nav is intentionally not built.

**Dashboard**
- Header bar, title row with a top-right **Schedule** button, tabs: All / To Schedule / Scheduled / Completed (the last three have count badges).
- **Your Sessions** cards (Launch, Strengthen, Advance, Coach): "N / total sessions scheduled". They act as multi-select filters across every tab.
- **To Schedule:** draft cards ("Scheduling incomplete", step bar, **Resume**) first, then program cards ("N / total available", "N in progress", **Schedule**).
- **Scheduled:** Upcoming / Today toggle, week strip with dots per session, week arrows, day selection to filter, session cards with subject and grades.
- **Completed:** past sessions, no edit pencil.
- Tabs: All = two columns; the other tabs show a single full-width pane.

**Scheduling modal (3 steps)**
1. Date and program: program select, native date input (min = today), start and end time selects (7:00am–6:00pm, 30-minute steps, end after start), subject select. Subject was my addition because the step 2 and 3 screenshots show a subject chip.
2. Session details: multi-select attendee types, number of attendees, grade chips (Pre K/TK, K, 1–8, 9+, colored badge when selected), training location radios, inline "Add new address".
3. Contact and materials: first/last name, email, phone, role, ship-to radios (event location default), inline "Add new address".
- Left rail: program summary, "Learning specialist available" banner, date, time, subject (plus participants, attendees, grades, location on step 3), "Discard changes".
- **Resume** opens a draft at its saved step with earlier answers filled in. **Complete scheduling** adds a scheduled session, replaces the resumed draft and updates all counts. Closing with X does not save a draft.
- Step 1 has no design mockup; the user supplied none. It was designed from a description (date and time picker plus session details).

**Mock data shape** (top of the script): `FAMILIES`, `PROGRAMS` (`id`, `family`, `title`, `length`, `time`, `total` seats), `SESSIONS` (`program`, `status`: draft | scheduled | completed, `date`, `subject`, `grades`; drafts add `step` and `saved` answers). Available seats = total − all sessions for the program. Summary card count = scheduled + completed (drafts excluded). To Schedule badge = total − scheduled − completed, across programs.

## Facts the user gave about the real data (PD Scheduling)

- Types of attendees: multi-select picklist (values include Coaches, Principals, Teaching Aides, Teachers, Interventionists).
- Number of attendees: integer.
- Grade level: multi-select picklist at the data level, shown as pills.
- Training location: addresses entered by the customer. The user said the address UI is mock-only and "won't be made functional".
- Summary card counts will be driven by backend data.
- Not yet identified: the Salesforce objects/fields behind PD sessions, entitlements, drafts, specialist availability or program catalog. Ask the user before inventing any.

## Things likely to cause friction in the LWC conversion

These are things to watch for, not confirmed problems.

- **Styling:** the mockups use the downloaded site stylesheets and `--dxp-*` hooks, so they look right outside Salesforce. Inside an LWR site, component CSS is subject to site CSS overrides and Builder canvas behavior. See the `building-lwr-experience-components` skill.
- **Native controls vs base components:** the mockup uses native `<input type="date">`, plain `<select>` and a custom multi-select dropdown. Base components (`lightning-input`, `lightning-combobox`, `lightning-dual-listbox`, `lightning-modal`) may not allow the same look or the 30-minute select pattern. This is a likely place to see design drift.
- **Modal:** custom overlay in the mockup. Check what `lightning-modal` allows in LWR for a 3-step modal with a left rail.
- **Hand-built pieces with no base component:** week-strip calendar, grade pills, step progress bar, summary filter cards.
- **Derived numbers:** all counts come from client-side arithmetic over mock data. Real versions need server data and a decision on where entitlement and availability are computed.
- **Drafts:** Resume depends on saved partial answers. There is no storage design yet.
- **Dates and time zones:** mock uses a fixed "today" and "(EST)" labels.
- **Order Allocation Card mode:** nothing implemented; open items (read-only lock field, "Show all", Shipment_Status__c field-level security, table re-layout) are in the memory file.

## Suggested first steps for the new session

1. Ask the user which mockup to convert first and what "hitting issues with design" means for them (visual fidelity, behavior, data, or all three).
2. Read the chosen mockup file top to bottom; it is self-contained.
3. Call the LWC MCP guidance tools, then build one component at a time, comparing it side by side with the hosted demo.
4. Record each place the LWC could not match the mockup; that list is the deliverable.
