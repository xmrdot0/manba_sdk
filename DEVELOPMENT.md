# Development notes (not published to pub.dev)

## Layout

| Path | What it holds |
|---|---|
| `lib/src/manba.dart` | Public API |
| `lib/src/core/` | Identity, state and validation, no Firebase |
| `lib/src/attribution/` | Where the install came from, no Firebase |
| `lib/src/backend/` | What the SDK needs from a server, and which one it uses |
| `lib/src/backend/firebase/` | The only SDK code that knows Firebase |
| `android/`, `ios/` | Reads the install referrer and the Apple Ads token |
| `firebase/` | Security rules, indexes and hosting |
| `dashboard/` | Admin dashboard (Flutter web) |
| `dashboard/web/link/` | The page behind `/l/...`, which records a click |
| `example/` | Small shop for trying the SDK |

Firebase is temporary, as in Nabd and Adasa. Add a feature to an interface
first, then to the Firebase version, and note in [BACKEND.md](BACKEND.md) what
the next server must do for it.

## How an install is decided

1. The link page stores a click and sends the phone to Google Play with the
   click's ID in the `referrer`.
2. On the first open the SDK asks Google Play for the referrer, reads that
   click, and decides (`decision.dart`).
3. It stores the install. `isTrueDecision` in `firestore.rules` compares it
   with the click and refuses a claim that is not true.

The same limits are in both places: 7 days, 20 clicks an hour, no click after
the download began. **Change them together**, and raise
`attributionRulesVersion` and `rulesVersion`: a test fails when they differ.

## The Firebase project

`manba-phase0`, on the free plan, with Firestore in `me-central2` (Dammam) and
email/password sign-in. The dashboard is at <https://manba-phase0.web.app>, and
links are `https://manba-phase0.web.app/l/<token>`.

Its values, which are not secret, are in three places:

* `lib/src/backend/firebase/firebase_config.dart`
* `dashboard/lib/data/firebase/firebase_options.dart`
* `dashboard/web/link/config.js`

To deploy a change:

```sh
cd dashboard && flutter build web --output=../firebase/hosting
cd ../firebase && firebase deploy --only firestore,hosting
```

Build again before deploying if the last build was for the emulators.

## Dashboard access

Given by hand in the Firebase console: in the `admins` collection, add a
document named after the account's Firebase Auth ID (the dashboard shows it to
anyone without access), with one of:

| Field | Type | Gives |
|---|---|---|
| `owner` | boolean `true` | Every app |
| `accounts` | array of account IDs | Those apps only |

To name an app, add a document to `projects`: the document ID is the account
ID, with a `name` field. The security rules enforce access, not only the
dashboard.

## Links that open an installed app

Phones only do this when the link's site names the app. For each app, add to
`dashboard/web/.well-known/`, build and deploy:

* `assetlinks.json` for Android, with the package and the SHA-256 of its
  signing key (Play Console, App integrity).
* `apple-app-site-association` for iOS, with the team and bundle ID and the
  path `/l/*`.

The app itself needs an intent filter with `android:autoVerify` for the site
and `/l/`, the Associated Domains entitlement on iOS, and a package such as
`app_links` to pass the link to `Manba.handleLink`. Turn off Flutter's own
handling (`flutter_deeplinking_enabled`, `FlutterDeepLinkingEnabled`), or both
will answer. Without all this a link still opens the store.

## Try it without the live project

The emulators need Java 21, for example the one in Android Studio:

```sh
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
cd dashboard
flutter build web --output=../firebase/hosting --dart-define=USE_EMULATOR=true
cd ../firebase
firebase emulators:start --only firestore,auth,hosting --project demo-manba
npm run seed   # In another terminal: an admin and a week of made-up data.
```

Then run the example (its README has the commands). Google Play only gives a
click's ID to an app installed from Play, so a real attributed install needs an
app on a Play test track. Install it through a link:
`https://<site>/l/<token>`.

Installing over an existing copy (`adb install -r`, or `flutter run` after
clearing the app's data) looks like an app that was there before Manba, so it
is `existing`. Uninstall first to test a new install.

## Test

```sh
flutter test                     # The SDK
(cd dashboard && flutter test)
(cd example && flutter test)
(cd firebase && npm test)        # The link page, and the rules on the emulator
```

## Known limits of phase 0

* The phone reports, and the rules check. The rules stop a false source, but
  not a made-up organic install, event or purchase: the API key is public, as
  in Nabd. Nor do they check the time of the first open, which is the phone's.
* A bot that opens a link can add clicks. Only the browser counts its own.
* The dashboard counts in the browser, at most 3,000 clicks, installs and
  purchases each, and says so when there are more.
* Clicks and installs are never deleted. Events carry `expireAt`, but deleting
  by it needs a TTL policy, which is not on the free plan.
* Erasing one person's data is done by hand in the console.
* Not built: purchases sent by a server, webhooks, comparing with another
  attribution tool, names for Apple's campaign numbers, SKAdNetwork, and
  deferred links on iOS.
