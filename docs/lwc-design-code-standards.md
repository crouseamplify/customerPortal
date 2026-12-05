# LWC design and code standards: customer portal

Standards settled while building the shipping address LWCs (December 2026). Use them for every new portal LWC so the output stays consistent. The shipping components are the working reference: when this doc and the code disagree, the code in the `customer-portal-admin` branch is what the user approved.

**Read first in a new session**
1. This doc.
2. [docs/shipping-addresses-lwc-map.md](shipping-addresses-lwc-map.md): the shipping plan, flow behavior, and decisions.
3. [mockups/assets/style-reference/README.md](../mockups/assets/style-reference/README.md): the screenshots and the `--dxp` hook map.
4. [docs/lwc-conversion-handoff.md](lwc-conversion-handoff.md): the mockup inventory and PD Scheduling notes.

---

## 1. Working agreements

| Topic | Rule |
|---|---|
| Org | Build and deploy in the **custportal** sandbox, alias `AmplifyCustPortal`. The project's default org is Dev1, so always pass `-o AmplifyCustPortal`. |
| Deploy | `sf project deploy start -o AmplifyCustPortal --ignore-conflicts -d <paths> --wait 10`, then confirm with `sf project deploy report --use-most-recent`. Redeploy components that `@import` a changed shared CSS module. |
| Site | The "Amplify Customer Portal" LWR site (`/customerportallwr`). The user places components on pages; don't do page placement unless asked. |
| Testing | Test on the **published** site as a portal user. Builder preview can't load Visualforce iframes (the preview domain serves only the LWR site, so the frame shows the LWR 404). |
| Iterating | The user reviews in the browser and sends screenshots. Make the change, deploy, and report what changed and what to check. Report anything not verified in the browser as unverified. |
| Visual options | When there's a choice to make, build a standalone HTML mockup in `mockups/` with the options side by side and open it in the browser. When the user supplies a live example, get exact values with a console snippet (computed styles plus matching CSS rules). |
| Git | Work GitHub account, remote `git@github-amplify:crouseamplify/customerPortal.git`. All portal LWC work goes on the one branch `customer-portal-admin`, never `main`. Commit and push only when asked. Never commit `customMetadata/CALM_Automation_Defaults.Automation_Default.md-meta.xml`, which holds Dev1 values. |
| Scope | Change only what was asked. If you notice other problems, list them and let the user decide. |

## 2. Design standards

### Source of truth
- **Product design owns colors.** Use the values given; never change them, even to fix a WCAG contrast finding. Report contrast issues with measured ratios instead (see §4).
- The style-reference screenshots set fonts and colors in general. Screenshots 04–09 are the direct layout reference for PD Scheduling.
- Use standard SLDS and Lightning base components first; build custom UI only when the design needs it.

### Color and brand
- Fonts and colors come from LWR `--dxp` hooks (site Theme panel). Never hard-code font families.
- **Brand override (user-approved exception):** berry `#9c0d63`, hover/focus `#5e083b`, set once in the shared styles `:host` until the Theme panel carries the brand. The site defines its button and link hooks from the blue brand at the page root, so the override has to set them too:
  - `--dxp-g-brand`, `--dxp-g-brand-1`
  - `--dxp-s-button-color`, `-border-color`, `-color-hover`, `-border-color-hover`, `-color-focus`, `-border-color-focus`
  - `--dxp-s-link-text-color`, `-hover`
  - `--slds-c-button-brand-color-background`, `-border`, `-background-hover`, `-border-hover`
- **Turn off the SLDS 2 hover glow and click ripple.** The glow is tinted with the site blue: `--slds-kx-button-gradient-size: 0px; --slds-kx-button-ripple-size: 0px;`.
- Components use local tokens that point at hooks with fallbacks, as in `shippingAddressStyles`:
  - `--sa-brand`, `--sa-text`, `--sa-muted`, `--sa-border`, `--sa-surface-alt`
  - `--sa-success`, `--sa-destructive`, `--sa-warn`
  - `--sa-radius: 6px`
- Brand tints use `color-mix(in srgb, var(--sa-brand) N%, var(--dxp-g-root, #fff))`.

### Typography
- Page title: `.page-title`, mapped to the Heading 1 hooks (`--dxp-s-text-heading-extra-large-*`).
- Section title: `.section-title`, mapped to the Heading 4 hooks (`--dxp-s-text-heading-small-*`).
- **Field and question labels are regular weight, not bold.** They use `--dxp-s-form-element-label-font-size` and `-color`.
- Table column headers are black (`color: inherit`), including the sortable ones and their sort arrow (`currentColor`).

### Buttons
- Primary: brand variant (berry). Secondary: neutral.
- **A button with an icon** (e.g. "+ Add shipping address"): use a plain `<button class="slds-button slds-button_brand">` with a `lightning-icon` colored white in our CSS. `lightning-button`'s hover style recolors its icon to the button background, which makes the icon disappear.
- Row action buttons in a table share one width (`min-width: 9.5rem`, centered text).
- No ellipsis in button labels ("Deactivate address", not "Deactivate address…").
- Destructive actions go in a separate "danger" block and open a confirm modal (`LightningModal`).

### Form controls
- **Yes/No and other 2–3 option choices:** the Amplify "View by" segmented toggle, `c-shipping-address-yes-no`. Never use `lightning-radio-group type="button"`: it has a separator line, a blue selected state, and internals we can't style.
  - Track: `rgb(233,233,233)`, `padding: 3.5px`, `border-radius: 999px`.
  - Options: height 34px, equal widths (`grid-auto-columns: 1fr`), 14px text at weight 500, padding `0 1.25rem`.
  - Selected: a white pill with a 1px `--dxp-g-neutral-1` border that slides (`transform 0.2s ease-in-out`). Nothing is selected until the user answers.
  - Hover: `rgba(0,0,0,0.05)`. Keyboard focus: `0 0 0 .125em #fff, 0 0 0 .3125em <brand>`. Honor `prefers-reduced-motion`.
- **Single choice with an icon** (location type): tiles in a 3-column grid with `grid-auto-rows: 1fr`, so every tile is the same height. Each icon sits in an outlined circle: 1.75rem, 1.5px border in the text color, white fill, `xx-small` icon. On the selected tile, the circle and icon use the brand color, with a brand border and tint on the tile.
- **Multi-select** (delivery days): pill chips; when selected, filled brand with white text.
- **Time ranges:** From/To comboboxes in 30-minute steps (6 AM–6 PM), saved as `"7:30 AM – 3:00 PM"`. Display stored hours in the same format by reading them with `parseRange` and writing them with `formatRange` from `c/shippingAddressHoursPicker`; show unreadable text as stored.
- **No help-text tooltips** (`field-level-help`). Use placeholder text for hints.
- When a label must span a column but the input is narrow, put a visible `<span class="question__label" aria-hidden="true">` above it, and use `variant="label-hidden"` with the real `label` on the input.

### Validation and errors
- Show errors **only on the fields, and only after Save is clicked**: the field's red border plus "Complete this field." under it (group errors such as "Choose a delivery location type." for tiles and chips).
- No red outlines around whole sections, no "· required" suffixes, no errors before the user acts.
- One error banner above the footer (`.alert.alert_error`, `role="alert"`). No duplicate hint text in the footer.
- Status banners: `.alert_info`, `.alert_warn`, `.alert_success`, `.alert_error`, each with a `lightning-icon` that has empty alt text.

### Layout
- Every component sets `container-type: inline-size` and responds to its own width with container queries, not viewport media queries:
  - List: hide the secondary columns below 900px, stack rows below 560px.
  - Forms: two columns at `minmax(0,1.25fr) minmax(0,1fr)`, one column below 760px.
- Tables: `table-layout: fixed` with % widths on the header cells and `overflow-wrap: anywhere`, so column widths don't change between pages.
- Footer: sticky, right-aligned buttons, no top border.
- Page pattern: breadcrumb (when embedded in the manager), `.page-title`, optional `.lede` + `.rule`, then `.section` blocks with `.section__head` and `.section__body`.

## 3. Code standards

### LWC structure
- One **exposed manager** per page (`lightningCommunity__Page` + `lightningCommunity__Default` targets) that owns data loading and view state. Presentational children take `@api` inputs and send events up (`saved`, `cancel`, `edit`, `add`, …).
- **Shared CSS module:** a CSS-only bundle (e.g. `shippingAddressStyles`) imported with `@import 'c/<module>';`. Custom properties set on a parent's `:host` inherit into child components.
- **Shared JS utils module** (e.g. `shippingAddressUtils`) for icons, error-message extraction and tracking context.
- Custom controls use **native inputs** that are visually hidden (`.visually-hidden`), inside `<fieldset>` + `<legend>`. Expose `@api validate()` / `@api reportValidity()` that return a boolean and show the errors.
- Reusable controls get their own small component (e.g. `shippingAddressYesNo`) instead of repeated markup.
- Use `lwc:if`, `for:each` with keys, getters for derived UI state, and `handle…` method names. Add JSDoc on public methods. Use API version 66.0.
- `setTimeout` is allowed only to bound a wait (e.g. the 3s Addrexx capture), with a comment explaining why; the lint rule flags it.

### Apex
- **Access follows the flows, not object permissions.** Permissions can't change because of how Affiliation-based sharing works with the flows. Pattern:
  - A `with sharing` `@AuraEnabled` controller handles validation and errors, and hands off to a `without sharing` data service (`WITH SYSTEM_MODE`, `AccessLevel.SYSTEM_MODE`).
  - The data service scopes every query the same way the flow did (here: the user's contact account OR owned by the user, active, not superseded).
- `AuraHandledException` with user-safe messages. Enums for constants. ApexDoc on classes and public methods.
- Return picklist values as ordered `List<String>`, not `Set`.
- Tests: `@IsTest` class per controller, no `SeeAllData`, `Assert` class, private data helpers (a `TestDataFactory` name collides with existing org classes). 80% minimum coverage.
- Tracking: call `PortalTrackingFlowStart.trackFlowStart` when a view opens and `PortalTrackingFlowEnd.trackFlowEnd` on completion, best-effort (never block the user).

### Access (each new class or page)
- Grant Apex class access to the **"CALM - Customer Community Plus Login"** profile. Missing access shows "The Apex request is invalid".
- Grant Visualforce page access to the same profiles and permission sets as `GenericAddressValidation`, including `Customer_Portal_Access` and the site guest permission set.
- In custportal these grants were made directly (`SetupEntityAccess` inserts) and are **not in project metadata yet**. Record every new grant so a deployable permission set can be built before other orgs.

### Addrexx (address verification)
- Keep the Visualforce iframe; Addrexx needs a normal page (it injects jQuery and finds fields by `addrexxid` across the document), which an LWC can't provide.
- For a different look, make a **variant page** (e.g. `ShippingAddressValidation`) with:
  - the same controller (`GenericAddressValidationController`), the same loader script, and the same `addrexxid` fields in the same order;
  - the same postMessage contract (`addressValidated`, and replies to `captureValues`);
  - its own styles only.
- Point the wrapper at it with `<c-generic-addrexx page-name="…">`. Set `label=""` to hide the wrapper's header.
- **Hide, don't remove,** Last Verified Date and Address Status: Addrexx writes into them and the page reads them back.
- Address inputs turn off autofill (it covers the suggestion list): `autocomplete="off"`, `data-1p-ignore`, `data-lpignore`, `data-bwignore`, `data-form-type="other"`.
- Read the verified address from the window `message` event, checking the origin (`isTrustedAddressMessage`). The page is cached (`scontrolCaching=1`), so test changes with a cache-busting URL.

## 4. Accessibility
- Apply non-visual fixes directly: accessible names (the iframe `title`), roles, labels, `aria-live` on counts and status panels, assistive text for icon-only or color-only information, and `aria-sort` / `aria-current` on tables and pagers.
- **Don't change colors for contrast.** Report the finding with ratios and leave it for product design. Open findings:
  - List day pills: off-day text about 4.1:1 (needs 4.5:1), and on/off differ only by color.
  - Yes/No toggle: the selected pill against the track is about 1.2:1 (needs 3:1).

## 5. Open items carried forward
- Profile and page access exists only in custportal; it needs a deployable permission set.
- Saving an edit to an address with open orders (the copy-and-move path) hasn't been tested in the browser.
- P.O. box blocking is on hold; the notice under the Verification panel is the only warning.
- The custportal Theme panel isn't on the berry/slab-serif brand yet; when it is, remove the override in the shared styles.

## 6. Reference files
| What | Where |
|---|---|
| Shared styles (tokens, brand override, alerts, headings) | `force-app/main/default/lwc/shippingAddressStyles/` |
| Segmented Yes/No toggle | `force-app/main/default/lwc/shippingAddressYesNo/` |
| Tiles, chips, form layout, validation | `force-app/main/default/lwc/shippingAddressDetailsForm/` |
| Table, pager, sort, row actions | `force-app/main/default/lwc/shippingAddressList/` |
| Manager / view-state pattern | `force-app/main/default/lwc/shippingAddressManager/` |
| Controller → system-mode service | `force-app/main/default/classes/ShippingAddressController.cls`, `ShippingAddressDataService.cls` |
| Addrexx variant page | `force-app/main/default/pages/ShippingAddressValidation.page` |
| Toggle options mockup (with "View by" values) | `mockups/yes-no-toggle-options.html` |
