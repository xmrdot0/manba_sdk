## 0.1.2

* iOS: test builds, which did not come from the App Store, are organic with the
  reason `apple_test_data`. Apple answers them with a sample ad, which counted
  as a real Apple Ads install.

## 0.1.1

* An install whose source the server refused, or never confirmed, is sent again
  at every launch until the server has it.

## 0.1.0

First test version.

* Attribution on Android through the Google Play install referrer, and on iOS
  through Apple Ads.
* Links to both stores, with deep links and, on Android, deferred deep links.
* Rejects clicks made after the download began, and clicks repeated more than
  20 times in an hour.
* Events, purchases, users and profiles, with the same calls as `nabd_engage`.
