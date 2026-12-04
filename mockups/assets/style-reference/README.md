# Style reference screenshots

Design screenshots supplied by the user on 2026-12-04, used as the style reference for the LWC builds. Screenshots 04–09 (PD Scheduling and Contact Support) are the direct reference for the PD Scheduling build, which comes later. They supersede the layout in `../../pdScheduling-dashboard.html` (summary filter cards, week strip). All the screenshots also serve as general guidance on fonts and colors.

**Approach:** use standard LWC / SLDS styling (base components, styling hooks) wherever possible, and add custom design only where it's needed to match these screenshots.

| File | Shows |
|---|---|
| `01-impl-dashboard-welcome-modal.png` | Implementation Dashboard welcome modal: success notice panel, outline + primary buttons in a gray footer |
| `02-impl-wizard-step1-first-day.png` | 3-step wizard modal, step 1: numbered stepper, date input with a "Needs review" chip, Back / Save & Continue |
| `03-impl-wizard-step2-enrollment.png` | Wizard step 2: radio list with helper text and an inline "Other" text input |
| `04-pd-scheduling-all.png` | PD Scheduling, All tab: page header, primary + outline buttons, tabs with count badges, 2-column session cards, status chips, expandable Session Details |
| `05-pd-scheduling-to-schedule.png` | PD Scheduling, To Schedule tab, including the "Incomplete (2/3)" / Resume scheduling state |
| `06-pd-scheduling-scheduled.png` | PD Scheduling, Scheduled tab |
| `07-pd-scheduling-completed.png` | PD Scheduling, Completed tab |
| `08-pd-scheduling-card-expanded.png` | Completed card with Session Details expanded |
| `09-contact-support-modal.png` | Contact Support modal: text inputs, radio group, Submit in the footer |
| `10-digital-access-by-program.png` | Digital program access: segmented "View by" toggle, search + filter dropdowns, grouped collapsible table with subject chips |
| `11-digital-access-row-expanded.png` | Digital access row expanded into scrolling school lists |

## What to take from them

These were judged by eye. No colors were sampled from the images.

- **Headings:** a dark slab-serif typeface for page, modal and card titles.
- **Body:** a clean sans-serif. Uppercase letter-spaced labels for table headers, "STATUS:" and "SESSION DETAILS".
- **Primary action:** a berry/magenta fill with white text and a fully rounded (pill) shape. The same color is used for the active tab underline and for links.
- **Secondary action:** a white button with a thin gray border, pill-shaped in the modals and slightly rounded on the page.
- **Modals:** white body, light gray footer band, X in the top right.
- **Status chips:** small, with a tinted background and a leading icon. Completed uses mint with a green check. To Schedule and Incomplete use an amber warning triangle. Scheduled uses gray with an outline circle.
- **Notice panel:** a soft mint background with a green check icon.
- **Page background:** light gray, with cards on white with a subtle shadow.
- **Subject chips:** pastel (Literacy yellow, Math teal, Science lavender).

## Fonts and colors come from LWR `--dxp` styling hooks

The components run in our LWR site, so **fonts and colors are set in the site's Theme panel and read in the LWC CSS through `--dxp` hooks.** Don't hard-code font families or brand colors in components. Source: [How --dxp Styling Hooks Map to Theme Panel Properties](https://developer.salesforce.com/docs/platform/exp-cloud-lwr/guide/brand-hooks-map.html). The hook names below were checked against `../site-styles/site-theme.css`.

**Text levels.** Each level has `-font-family`, `-font-size`, `-font-style`, `-font-weight`, `-text-decoration`, `-text-transform`, `-line-height`, `-letter-spacing` and `-color`.

| Theme panel | Hook prefix |
|---|---|
| Heading 1 | `--dxp-s-text-heading-extra-large-*` |
| Heading 2 | `--dxp-s-text-heading-large-*` |
| Heading 3 | `--dxp-s-text-heading-medium-*` |
| Heading 4 | `--dxp-s-text-heading-small-*` |
| Heading 5 | `--dxp-s-text-heading-extra-small-*` |
| Heading 6 | `--dxp-s-text-heading-extra-extra-small-*` |
| Paragraph 1 | `--dxp-s-body-*` |
| Paragraph 2 | `--dxp-s-body-small-*` |
| Base font | `--dxp-s-html-font-family`, `--dxp-s-html-font-size`, `--dxp-s-html-font-size-mobile` |
| Buttons | `--dxp-s-button-font-family` (also `-font-weight`, `-text-transform`, `-letter-spacing`, `-radius-border`) |
| Form labels, inputs, captions | `--dxp-s-form-element-{label,input-text,caption-text}-*` (we've confirmed `label` and `caption-text` in the theme; `input-text` is assumed from the same pattern) |

Example: a page title uses `font-family: var(--dxp-s-text-heading-extra-large-font-family);`.

**Colors:**
- Brand: `--dxp-g-brand` and `-1` to `-3`.
- Brand foreground: `--dxp-g-brand-contrast`.
- Background: `--dxp-g-root`.
- Text: `--dxp-g-root-contrast`.
- Links: `--dxp-s-link-text-color` and `-hover`.
- Buttons: primary is `--dxp-s-button-color*`, secondary is `--dxp-s-secondary-button-*`, and tertiary is `--dxp-s-tertiary-button-*`.
- Form fields and dropdowns: `--dxp-s-form-element-*` and `--dxp-s-dropdown-*`.

**Getting the screenshot look:** set the slab-serif face on the heading levels and the berry color as Brand / Primary Button in the custportal site's Theme panel. The font itself has to be loaded through the site's custom fonts setup ("Add Custom Fonts" in the same guide). The Staging theme is currently blue (`rgb(1, 105, 228)`) with Benton Sans everywhere, so the components will look like that until the theme changes.

The status chips, subject chips, notice panel and mint/amber colors have no Theme panel property. They're component-level custom CSS.
