# Replacing the backend (not published)

Phase 0 runs on Firebase. This says what any server must do for the SDK, so
the switch touches one folder.

## What to change

1. Write a folder next to `lib/src/backend/firebase/` with the two interfaces
   of `lib/src/backend/manba_backend.dart`.
2. Return them from `connectBackend` in `lib/src/backend/connect.dart`. That
   is the only place that chooses the server.
3. Delete the Firebase folder and its packages. `test/manba_test.dart` runs
   the public API on another backend.
4. Serve `/l/<token>` (`dashboard/web/link/link.js` is what it must do), and
   implement `AdminRepository` and `AdminAuth` in the dashboard.

## Events (`ManbaBackend`)

The same contract as Nabd's `NabdBackend`, so they can share one server:

* `send` returns at once and never throws.
* A record survives being offline and the app being closed, and is delivered
  later, in the order it was sent.
* A record delivered twice is stored once, by its `id` (32 hex). A purchase
  with a `Charged ID` always has the same `id`, made from the account and the
  order number, so it is stored once even after a reinstall.

A record is Nabd's, plus `attr`: the status, network, campaign, ad group,
creative and link of the install, as known at that moment.

Events the SDK makes itself:

| Name | Properties |
|---|---|
| `App Launched` | none. Starts a visit |
| `App Installed` | none. Once, on the first open |
| `Install Attributed` | `Network`, `Campaign`, `Ad Group`, `Creative`, `Match Type` |
| `Deep Link Opened` | `Path`, `Deferred`, `Link` |
| `Screen Viewed` | `Screen Name` |
| `Charged` | the order, and `items` |

## Attribution (`ManbaAttributionStore`)

* `fetchClick(id)` gives the click, or null when it does not exist. It throws
  when it could not ask, and the SDK tries again.
* `fetchLinkPath(token)` gives the screen a link opens, in the same way.
* `saveInstall` survives being offline. It is called with `pending` first, then
  with the decision. The server must accept a decision only from `pending`, and
  only if it is true to the click. It answers true when the server has it. Until
  then the SDK sends the same decision again, once at every launch, so the
  server must accept a decision it already has.

A real server should decide by itself from the referrer that the SDK sends, and
use its own clock. Then the rules can change without updating any app. Keep
`rulesVersion` on each install, so that old numbers can be explained.

## Collections

| Collection | ID | Written by | Read by |
|---|---|---|---|
| `links` | the token | admins | anyone, by token |
| `clicks` | random | the link page, once | anyone, by ID; admins |
| `installs` | the device ID | the SDK | admins |
| `events`, `profiles`, `identities`, `anon` | as Nabd | the SDK | admins |
| `admins`, `projects` | as Nabd | by hand | the admin |

A click's ID is random and only its own phone learns it, so reading by ID
reveals nothing about anyone else.
