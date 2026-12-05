# BZSF-1743 — Proposed Jira Stories (CTP-211 SSO)

Gap analysis of the CTP-211 requirements sheet against existing children of [BZSF-1743](https://amplify-education.atlassian.net/browse/BZSF-1743).
Nothing has been created in Jira yet.

**How to use:** for each item, set **Decision** to `Create`, `Skip`, `Merge into #__`, or `Change`, and add notes under **Comments**. Edit any field directly if wording should change.

🔒 = blocked by an open decision (would be created in Draft/Blocked with the blocker named).

---

## Already covered (no action)

| Reqs | Ticket | Notes |
|---|---|---|
| 1.1, 1.4 | BZSF-1756 (Done) | Login validated with a test user in both systems. |
| 2.2 (User), part of 2.7 / 3.10 / 5.9 | BZSF-2592 (In UAT, in staging) | Keycloak User BK, Integration Status, Integration Message on User. |
| 3.2, 3.4, 3.9 (design) | BZSF-1936, BZSF-2159 | Design only. |
| 2.5, 4.12 | BZSF-1745/1746/1747/1750/1937/2087 | Duplicate prevention and cleanup. |
| 6.12 | BZSF-1744 (Done) | |
| 2.4, part of 9.7 | BZSF-1876 (Backlog) | Account-level gap only. |
| 1.9 | BZSF-2528 (under BZSF-1863) | Navigation decision. |
| Requirements refinement | BZSF-2600 | |

---

## Authentication & Navigation

### 3. Verify SSO navigation in both directions (portal ↔ Amplify Admin)
- **Reqs:** 1.2, 1.3
- **Type:** Task
- **Scope:** Scripted test of Keycloak → Salesforce and Salesforce → Keycloak navigation, with 0 credential prompts. Record the result.
- **Acceptance:** Both directions pass with a recorded test result. A user with no matching identity gets an error page, not a second login form.
- **Blocked by:** —
- **Open question:** Was Salesforce → Keycloak already recorded under BZSF-1756? If yes, skip.
- **Decision:**
- **Comments:**

### 4. Keep public pages unauthenticated under SSO
- **Reqs:** 1.8
- **Type:** Story
- **Scope:** Confirm guest access stays in place for shipment status, help articles, submit a PO, and the webform once SSO redirect is on.
- **Acceptance:** With no session, each listed public page loads with 0 login redirects.
- **Blocked by:** 🔒 Approved page / entry-point inventory (1.7, D-01)
- **Decision:**
- **Comments:**

### 5. Login page coexistence and Keycloak-down error page
- **Reqs:** 5.6, 8.10
- **Type:** Story
- **Scope:** Configure the portal login page to show only the options in the approved policy (SSO button, username/password backdoor, or SSO redirect). Show a clear error, with no protected data, when Keycloak is unavailable.
- **Acceptance:** Login page matches the policy. With Keycloak disabled in a test, protected pages show the error and no data.
- **Blocked by:** 🔒 Login coexistence policy (D-09/D-10)
- **Decision:**
- **Comments:**

### 6. Spike: per-user SSO-only enforcement
- **Reqs:** 5.7, 10.9
- **Type:** Spike
- **Scope:** Confirm whether Salesforce can block local login per user after a verified Keycloak login, and whether it can be set through the API.
- **Acceptance:** Written answer, with an approved alternative if it is not supported.
- **Blocked by:** —
- **Decision:**
- **Comments:**

### 22. Build Amplify navigation on Salesforce pages
- **Reqs:** 1.9, 1.10, 1.11
- **Type:** Story
- **Scope:** Implement the chosen approach (Lightning Out, shared library, or static nav). No login, matching, or provisioning logic in the component. Any library loaded as a static resource and tested under LWR/CSP/LWS.
- **Acceptance:** Navigation works in both directions in a sandbox with 0 CSP errors. Code review confirms no identity calls or tokens.
- **Blocked by:** 🔒 BZSF-2528 decision
- **Decision:**
- **Comments:**

---

## Identity Fields & Write-back

### 2. Map Keycloak claims to the Salesforce User
- **Reqs:** 1.6, 2.1
- **Type:** Story
- **Scope:** Update the registration handler / user mapping to use the agreed claims (federated ID, email, org context, role attributes).
- **Acceptance:** A decoded test token in each environment contains every listed claim, and the user resolves to exactly 1 Salesforce record.
- **Blocked by:** 🔒 Approved claim list (1.6); 🔒 which Salesforce ID is the key (2.1)
- **Decision:**
- **Comments:**

### 7. Add remaining identity link and status fields
- **Reqs:** 2.2, 2.7, 2.8, 3.10, 5.9, 8.14
- **Type:** Story
- **Scope:** Fields not covered by BZSF-2592: onboarding user ID, last-verified date, migration status values (not started / invited / credential set / verified / exception / Needs confirmation), and Contact-level equivalents for contacts with no portal User. Add to support page layouts.
- **Acceptance:** Fields exist with permissions and layout. Missing or stale data shows "Needs confirmation".
- **Blocked by:** 🔒 Field contract (2.3): owner, mutability, classification, backfill; 🔒 Contact vs User decision
- **Decision:**
- **Comments:**

### 9. Write identifiers and status back to Salesforce after verification
- **Reqs:** 2.7, 3.10, 8.2
- **Type:** Story
- **Scope:** Integration user writes Keycloak ID, onboarding ID, and status only after the link is verified. Failed write-back sets status to "incomplete" and creates a Case (see #11). Least-privilege integration user permissions.
- **Acceptance:** Successful request shows IDs and a completion timestamp. A re-run leaves values unchanged. Integration user can update only the listed fields.
- **Blocked by:** #7
- **Decision:**
- **Comments:**

---

## Provisioning & Lifecycle

### 8. Outbound provisioning event on eligible Contact Type
- **Reqs:** 3.1, 3.2, 3.3, 4.11, 8.4, 8.6
- **Type:** Story
- **Scope:** When a Contact is created with, or gains, an eligible Contact Type, publish one provisioning request with the approved payload, an idempotency key, and a correlation ID. Skip Inactive contacts.
- **Acceptance:** Eligible type → 1 request. Ineligible or Inactive → 0 requests. Payload contains only approved fields.
- **Blocked by:** 🔒 Eligible Contact Type list (3.1); 🔒 D-08 orchestrator (Boomi)
- **Decision:**
- **Comments:**

### 10. Inbound Salesforce endpoint to create or link a Contact
- **Reqs:** 3.8, 3.9, 7.6
- **Type:** Story
- **Scope:** Accept Keycloak ID, name, email, and district org ID; create or link exactly 1 Contact; return the Salesforce ID. Only from intentional, authorized actions, with the same duplicate checks.
- **Acceptance:** Valid call creates or links 1 Contact. Existing contact returns the existing ID. Duplicate email in the same account returns "pending review" and creates 0 contacts.
- **Blocked by:** 🔒 Scope of reverse creation (3.8 sources conflict); 🔒 API contract (BZSF-1936/2159)
- **Decision:**
- **Comments:**

### 19. Place floating users when an Account gets an Onboarding ID
- **Reqs:** 4.8
- **Type:** Story
- **Scope:** When Account.Onboarding_ID__c becomes populated, trigger enrollment of the Account's floating users and access recalculation.
- **Acceptance:** Floating user is enrolled within the agreed time after the Onboarding ID is set.
- **Blocked by:** 🔒 Floating-user policy (D-05, 4.7); trigger definition (design Q17)
- **Decision:**
- **Comments:**

### 20. Propagate Contact email changes
- **Reqs:** 2.9
- **Type:** Story
- **Scope:** Send individual email changes to Keycloak and onboarding; define the bulk district path.
- **Acceptance:** Changing an email in Salesforce leaves the linked Keycloak user matched by ID.
- **Blocked by:** 🔒 Email change process definition
- **Decision:**
- **Comments:**

---

## Exceptions & Matching

### 11. Exception Case framework
- **Reqs:** 4.4, 4.5, 4.13, 4.15, 8.5
- **Type:** Story
- **Scope:** Case record type, scenario templates (duplicate, missing account, missing mapping, existing Keycloak user, invalid type, downstream failure), queue, payload without credentials or tokens, and an operator replay action.
- **Acceptance:** Each failure type creates 1 Case with the source payload and 0 secrets. Replay after a data fix completes with 1 identity and closes the Case.
- **Blocked by:** 🔒 Queue owner
- **Decision:**
- **Comments:**

### 15. Migration cohort extract and classification report
- **Reqs:** 4.1, 4.2, 5.2, 9.7
- **Type:** Story
- **Scope:** Repeatable query/report classifying each in-scope record as safe match, safe create, floating, excluded, or manual review.
- **Acceptance:** Every record has exactly 1 class and class counts sum to the total.
- **Blocked by:** 🔒 D-04 matching order; 🔒 definition of "active user"
- **Decision:**
- **Comments:**

---

## Access Control

### 12. Contact Type → RAPs permission sync
- **Reqs:** 6.4, 6.7, 6.11, 3.7
- **Type:** Story
- **Scope:** Send add/remove of eligible Contact Types to the RAPs permission API. Remove only permissions no remaining type justifies. Elevated access granted as a separate step. Log previous/new type, source, result, and timestamp.
- **Acceptance:** Add → permission created. Remove with another justifying type → permission kept. Each change has a log entry.
- **Blocked by:** 🔒 Contact-type matrix (6.2); RAPs permission API (Jia's team)
- **Decision:**
- **Comments:**

### 13. RAPs → Salesforce Contact Type sync
- **Reqs:** 6.5
- **Type:** Story
- **Scope:** Receive RAPs permission changes and update the Contact Type, following the source-of-truth rule for conflicts.
- **Acceptance:** RAPs change updates the Contact Type within the agreed time. Conflicts follow the approved rule.
- **Blocked by:** 🔒 Source-of-truth decision; 🔒 matrix (6.2)
- **Decision:**
- **Comments:**

### 14. Update the Contact Type screen flow with Amplify Admin access text
- **Reqs:** 6.3
- **Type:** Story
- **Scope:** Explain the Amplify Admin access each Contact Type selection grants, using the mapped names.
- **Acceptance:** Every selectable type shows its mapped access description.
- **Blocked by:** 🔒 Matrix (6.2)
- **Decision:**
- **Comments:**

---

## Migration

### 16. One-time pre-launch Keycloak load
- **Reqs:** 5.3, 8.12
- **Type:** Story
- **Scope:** Salesforce side of the load for safe-create records: batch size, schedule, API call budget, and write-back.
- **Acceptance:** Every safe-create record has a Keycloak user and written-back IDs. A re-run creates 0 duplicates. Peak-load rehearsal has 0 limit errors.
- **Blocked by:** #9, #15
- **Decision:**
- **Comments:**

### 17. In-portal migration notice
- **Reqs:** 10.12
- **Type:** Story
- **Scope:** Show a migration message on login until the user completes the move.
- **Acceptance:** A migrating test user sees the notice until their status is verified.
- **Blocked by:** #7
- **Decision:**
- **Comments:**

---

## Contact Management

### 18. Single lifecycle path for all contact-creation entry points
- **Reqs:** 7.2, 7.3, 7.8
- **Type:** Story
- **Scope:** Route Contact Management, OMP, and flow-based creation through the same lifecycle logic. Mark paths as active, redirected, or transitional, with a message on transitional paths. Record the creation source (reuse Customer_Portal_Invite_Source__c).
- **Acceptance:** The same test contact created from each path gets the same matching, role, and org result and shows its source.
- **Blocked by:** 🔒 D-02 authoritative workflow
- **Decision:**
- **Comments:**

---

## Reporting

### 21. Identity and migration reports and dashboards
- **Reqs:** 8.13, 9.3, 9.4, 9.5, 9.6, 9.8
- **Type:** Story
- **Scope:** Salesforce reports for link status, provisioning status, access changes, exception backlog, and KPIs split by new vs existing users.
- **Acceptance:** Each view exists with filters and an owner. KPI reports show numerator and denominator.
- **Blocked by:** 🔒 Data owner; 🔒 KPI targets
- **Decision:**
- **Comments:**

---

## Non-dev Tasks

### T1. Firewall / allowlist changes for staging and production
- **Reqs:** 8.9 · **Owner:** Romer, Chris · **Blocked by:** —
- **Decision:**
- **Comments:**

### T2. Test fixtures and UAT scripts
- **Reqs:** 10.1–10.5, 10.10 · **Owner:** Emma, Chris · **Blocked by:** matrix for 10.3
- **Decision:**
- **Comments:**

### T3. Rollback runbook and staging rehearsal
- **Reqs:** 5.10 · **Owner:** Nancy, Nazma, Chris · **Blocked by:** 🔒 trigger thresholds
- **Decision:**
- **Comments:**

### T4. Support runbook, case templates, named owners
- **Reqs:** 10.13 · **Owner:** Nancy, Nazma · **Blocked by:** 🔒 owners
- **Decision:**
- **Comments:**

### T5. Hypercare plan
- **Reqs:** 10.15 · **Owner:** Nazma · **Blocked by:** —
- **Decision:**
- **Comments:**

### T6. Customer migration communications
- **Reqs:** 10.11 · **Owner:** Emma, Nancy · **Blocked by:** —
- **Decision:**
- **Comments:**

---

## Out of scope for BZSF (link as dependencies)

| Owner | Reqs |
|---|---|
| Jia's team (Product Systems Foundation) | 1.5, 1.12, 3.4, 3.6, RAPs API for 6.4 |
| InfoSec | 8.7, 8.8 |
| CTP-212 / CTP-213 | 7.4, 7.5, 7.7 |
| Data team | 9.1, 9.2 |
| Business decisions (BZSF-2600) | 1.7, 4.9, 4.10, 4.16, 5.5, 5.8, 6.8, 6.9, 6.10 |

**General comments:**
