# manba_sdk

Mobile attribution SDK for Flutter: which ad, link or influencer brought each
install, and what those users bought afterwards.

> **Early test version.** It sends data to a test backend. Don't send real
> customer data. The package is proprietary: see the license.

Supports Android (minSdk 24) and iOS (15.0+). On other platforms it does
nothing.

## Usage

```dart
import 'package:manba_sdk/manba_sdk.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Manba.init(accountId: 'ACC-123', token: 'mnb_test_...');
  runApp(const MyApp());
}
```

That is enough to count installs. The SDK never throws into your app. Problems
are printed in debug builds.

### Where the install came from

```dart
final source = await Manba.getAttribution();
source?.status;   // pending, attributed, organic, rejected or existing
source?.network;  // 'TikTok'
source?.campaign; // 'ramadan_1'

// Fires once in the life of an install, when it is decided.
Manba.onAttributionChanged.listen((source) => print(source.network));
```

| Status | Meaning |
|---|---|
| `pending` | Not decided yet, for example offline. Tries again by itself |
| `attributed` | A link or an Apple ad brought it |
| `organic` | None did, or not within 7 days |
| `rejected` | A click claimed it, but the click looks like fraud |
| `existing` | The app was on the phone before Manba was added |

### Links

Make links in the dashboard. One link works for both stores and can open a
screen of your app.

```dart
// Your app decides what a path means. Listen in one place.
Manba.onDeepLink.listen((link) => router.go(link.path));

// Give Manba every link that opened the app, for example from `app_links`.
AppLinks().uriLinkStream.listen((uri) async {
  if (await Manba.handleLink(uri)) return; // Arrives on onDeepLink.
  // Not a Manba link: handle it as before.
});
```

On Android, a user who taps a link without having the app is taken to the
screen after installing it (`link.isDeferred`). On iOS this is not possible yet.

### Purchases, events and users

The same calls as `nabd_engage`.

```dart
Manba.recordChargedEvent(
  {'Amount': 50.5, 'Currency': 'SAR', 'Charged ID': 'order_1001'},
  [{'name': 'Shirt', 'qty': 2}],
);
Manba.recordEvent('Product Viewed', {'id': 'SKU-88'});
Manba.recordScreenView('Cart');

Manba.onUserLogin({'Identity': 'user_123', 'Name': 'Ahmed'});
Manba.profileSet({'Plan': 'gold'});
Manba.logout();
```

`Amount` and `Currency` make a purchase count as revenue. With your order
number as `Charged ID` it counts once, however often it is sent.

### Settings

```dart
Manba.setOptOut(true);  // Stop recording and attribution. Remembered.
Manba.setOffline(true); // Keep everything on the device for now.
Manba.setDebugLevel(ManbaLogLevel.debug); // Debug builds only.
```

## What it can and cannot see

* **Android:** Google Play tells the app which link was tapped before the
  install. This is proof, not a guess.
* **iOS:** only Apple Ads. Other networks appear as organic, because Apple
  gives no proof of them. Builds that did not come from the App Store are
  organic. Manba does not guess from IP addresses, and does not
  ask for tracking permission.
* Installing again after uninstalling counts as a new install.
* Purchases are what the app reports. Compare them with your own sales before
  paying anyone by them.

## Privacy

The SDK sends: what you pass to it, the store's referrer text, the phone's
model, system version, language and time zone, the app's version, and random IDs
it makes itself. On iOS it also asks Apple whether an Apple ad brought the
install. It never reads the advertising ID, location or contacts, and it does
not fingerprint phones. Its iOS privacy manifest is included.
