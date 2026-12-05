# PD Scheduling POC: Planning

Static local build of the "Implementation dashboard / Professional Development Scheduling" page and its 3-step scheduling wizard. Nothing is pushed to GitHub until we say so.

**How to respond:** write your answer on the `**A:**` line under each question. If you leave one blank, I'll use the **Default** listed.

---

## Decisions so far

- **Format:** standalone HTML + vanilla JS. SLDS class names and styling hooks where quick, so a later LWC port is easy.
- **State:** in-memory only, static mock data, no persistence across reloads.
- **Files:** a single `.html` file holding the dashboard and the wizard modal.
- **Scope:** the gray side-nav (logo, icon rail, "UP", logout) is NOT built. It was only part of the mockup frame. We build the header bar ("Implementation dashboard / Professional Development Scheduling" + search) and everything below it. The wizard is a standard centered modal overlay.

---

## Questions

### Wizard Step 1: Date and program (not in the screenshots)

**Q4. What does Step 1 contain?**
My guess: a program picker, a date picker or calendar, and a time slot. "Learning specialist available" appears once a date is chosen. Do you have a mockup, or should I design it?
**Default:** I design it from that guess.
**A:**
- Types of attendees. This is a picklist. Other values would include Coaches, Principals, Teaching Aides, Teachers, Intervisionists. It's a multi-select picklist.
- Number of attendes. Integer field.
- Grade Level is a multi-select picklist at the data level, but presented with this pills.
- Training Location: Addresses entered by customer. Just mock the UI as you see it for this, it won't be made functional.

**Q5. Where do specialist availability, the subject tag (Math / Science / CKLA) and time slots come from?**
**Default:** a hard-coded list of a few available dates, each with a specialist, time window and subject.
**A:**
- Just use static data for the left sidebar. The data source doesn't matter. I'm not after a fully functional model of things. You can use the same info you see in the screenshot.

### Dashboard behavior

**Q6. How do the four summary cards count (Launch / Strengthen / Advance / Coach)?**
Is "3 / 5 sessions scheduled" the number of scheduled sessions in that program family against an entitlement of 5?
**Default:** yes. The count is scheduled sessions by family, and the denominator is a fixed entitlement.
**A:**
- Yes, this will be driven by backend data. Irrelevant for the demo. Just make cards that are similar to the screenshot of the main screen.

**Q7. The "To Schedule" tab badge says 20, but the column header says "To Schedule (4)".**
What does each number mean?
**Default:** the header counts the cards shown (4). The badge is the total unscheduled seats across all programs (20).
**A:**
- it doesn't matter for the mockups.

**Q8. What do the tabs do?**
All, To Schedule, Scheduled and Completed.
**Default:** All shows the two-column layout. The other three show only their own list, full width.
**A:**

**Q9. What does the filter icon next to "To Schedule" do?**
**Default:** a small dropdown that filters by program family (Launch / Strengthen / Advance / Coach).
**A:**

**Q10. What do the Schedule buttons do?**
**Default:** the top-right Schedule button opens the wizard at Step 1 with no program chosen. A card's Schedule button opens it with that program preselected.
**A:**

**Q11. How does the calendar strip behave?**
- Does clicking a day filter the Scheduled list?
- Do the arrows move by week or by month?
- What do the Upcoming and Today toggles do?
- Does two dots on one day mean two sessions?

**Default:** day click filters the list, and clicking it again clears the filter. The arrows move by week. Upcoming shows all future sessions and Today jumps to the current week. One dot per session on a day.
**A:**

**Q12. What does the pencil icon on a scheduled session do?**
**Default:** reopens the wizard prefilled, with Reschedule and Cancel session options.
**A:**

**Q13. What happens to an in-progress draft?**
- Does "Discard changes" delete the draft and restore the "N / 5 available" count?
- Does closing with the X save it as a draft (Resume shows on the dashboard)?

**Default:** Discard deletes the draft. X saves the draft at the current step.
**A:**

### Wizard details

**Q14. Which fields are required (Next disabled until valid)?**
**Default:** Step 2: attendee type, number of attendees, at least one grade, a location. Step 3: first name, last name, email, role. Phone is optional.
**A:**

**Q15. Step 2 options.**
- What are the attendee-type options (it's a multi-select, e.g. "Teachers, Interventionists…")?
- Is the grade list fixed (Pre K/TK, K, 1–8, 9+) with multi-select chips?
- Are the colored grade badges in the screenshot just selected-state styling?

**Default:** attendee types are Teachers, Interventionists, Coaches, Administrators, Other. Grades are the fixed multi-select chips. The colored badges are selected-state styling.
**A:**

**Q16. What does "Add new address" do (training location and ship-to)?**
**Default:** an inline form that adds a new radio option. Fields: name, type (School / District / Other), street, city, state, ZIP.
**A:**

**Q17. What happens after "Complete scheduling"?**
**Default:** the modal closes, a success toast shows, and the session appears in Scheduled with counts updated.
**A:**

### Mock data

**Q19. Which data variations should I include?**
**Default:** the cases in the screenshots, plus an empty-state version (nothing scheduled) and a few past sessions on the Completed tab.
**A:**

---

## Build order

Each step stands alone, so you can review before I continue.

1. **Foundation:** header bar, page container, mock data file, site styles. Static, no side-nav.
2. **Dashboard static layout:** title, tabs, four summary cards, To Schedule cards in all three states (draft with Resume, partly available, fully available). Match the screenshots first.
3. **Scheduled column:** calendar strip and session cards.
4. **Dashboard interactions:** tab filtering, filter control, calendar-to-list behavior, counts and badge computed from data.
5. **Wizard shell:** modal, 3-segment progress bar, left summary rail, Back / Next, Discard, X.
6. **Wizard Step 2:** session details.
7. **Wizard Step 3:** contact and materials, plus the Add-address inline form.
8. **Wizard Step 1:** date and program. Blocked on Q4 and Q5.
9. **End-to-end wiring:** Schedule → wizard → Complete → card moves to Scheduled. Resume, edit and reschedule, discard, counts update.
10. **Empty and edge states, polish.** Then we decide whether to port to LWC.

First pass is steps 1–3, then pause for review.
