# Keycloak SSO: How Portal Users Are Matched

**Scope:** The Customer Portal "Amplify Login" Auth Provider (`KeycloakDevCI`, OpenID Connect) and its registration handler, `CustomerPortalRegistrationHandler`.

## Summary

When someone signs in to the Customer Portal through Keycloak, Salesforce links that Keycloak identity to an **existing** portal user. The link is based on the Keycloak user ID (the OIDC `sub` claim), which Salesforce stores in `User.Keycloak_User_BK__c`. Email is not used for matching. SSO never creates a user.

## Identifiers

| Value | Where it lives | Who sets it | Role in matching |
|---|---|---|---|
| Keycloak user UUID (`sub` claim) | In the Keycloak token | Keycloak | The identity being matched |
| `User.Keycloak_User_BK__c` | Salesforce User | Boomi integration | **Matching key on first login.** 36 characters, unique, external ID. Holds the same value as `sub`. |
| `ThirdPartyAccountLink.RemoteIdentifier` | Salesforce system object | Salesforce, automatically | **Matching key on later logins.** Stores `sub` together with the Auth Provider and the User. |
| `User.FederationIdentifier` | Salesforce User | The handler, on first login | Not used for matching. A copy of `sub` kept for reporting, and now redundant. |
| `User.Email` | Salesforce User | Contact-driven process | Not used for matching. |

## Flow

### First login (no link exists yet)

1. The user signs in at Keycloak. Keycloak returns a token to Salesforce containing `sub`.
2. Salesforce calls `createUser` on the handler.
3. The handler looks up the user:
   ```sql
   SELECT Id FROM User
   WHERE Keycloak_User_BK__c = :sub
     AND IsActive = true
     AND IsPortalEnabled = true
   LIMIT 2
   ```
4. Outcome:
   - **Exactly one match:** the login succeeds. Salesforce creates a `ThirdPartyAccountLink` from `sub` to that user, and the handler copies `sub` into `FederationIdentifier` if that field is blank.
   - **No match:** the login is rejected with `NO_MATCHING_USER`.
   - **More than one match:** the login is rejected with `AMBIGUOUS_MATCH`. This should never happen because the field is unique.
   - **`sub` missing from the token:** the login is rejected with `SUBJECT_MISSING`.

### Every later login

1. Salesforce finds the user directly through the existing `ThirdPartyAccountLink`, using `sub`. The handler's lookup query does not run.
2. Salesforce calls `updateUser`, which does nothing on purpose. Keycloak does not overwrite Salesforce user fields.

## Behaviors to be aware of

- **Email changes have no effect on login.** Email can differ between Keycloak, User, and Contact without blocking or misrouting anyone.
- **A user without a BK cannot sign in through SSO.** Boomi must load `Keycloak_User_BK__c` before a user's first SSO login. This is the most likely cause of `NO_MATCHING_USER`.
- **Internal (non-portal) and inactive users never match,** even if they have a BK.
- **If a Keycloak account is recreated,** it gets a new `sub`. The old link no longer applies, so the next login goes through first-login matching again. Boomi must update `Keycloak_User_BK__c` to the new UUID.
- **To unlink a user,** delete their `ThirdPartyAccountLink` record (Setup → Users → the user → Third-Party Account Links). Their next login goes through first-login matching again.

## Troubleshooting

Rejected logins appear in **Setup → Identity Provider Event Log**. Each message includes the reason code and the Keycloak subject, for example `SSO login rejected: NO_MATCHING_USER | subject=<uuid>`. To find the user that should have matched:

```sql
SELECT Id, Username, IsActive, IsPortalEnabled
FROM User
WHERE Keycloak_User_BK__c = '<uuid>'
```

## Configuration

- The Auth Provider's registration handler is `CustomerPortalRegistrationHandler`.
- The "Execute Registration As" user needs Manage External Users and read access to `User.Keycloak_User_BK__c`.
- Default scopes are `openid profile email`. Only `openid` (which supplies `sub`) is needed for matching.
