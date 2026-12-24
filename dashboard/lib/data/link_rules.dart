import 'dart:math';

/// What firestore.rules accepts in a link, said in words before saving.
/// Each returns null when the text is fine.
abstract final class LinkRules {
  static final _package = RegExp(
    r'^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+$',
  );
  static final _appStore = RegExp(r'^https://apps\.apple\.com/.+$');
  static final _web = RegExp(r'^https://\S+$');
  static final _path = RegExp(r'^/([^/\s]\S*)?$');

  static String? required(String text) => text.isEmpty ? 'Fill this in.' : null;

  static String? androidPackage(String text) =>
      text.isEmpty || _package.hasMatch(text)
      ? null
      : 'The app ID on Google Play, such as com.shop.app.';

  static String? appStoreUrl(String text) =>
      text.isEmpty || _appStore.hasMatch(text)
      ? null
      : 'Starts with https://apps.apple.com/';

  static String? webUrl(String text) =>
      text.isEmpty || _web.hasMatch(text) ? null : 'Starts with https://';

  static String? deepPath(String text) => text.isEmpty || _path.hasMatch(text)
      ? null
      : 'Starts with one /, without spaces, such as /offer/12.';
}

/// The end of a new link's address. Looks like `k3v9x2ab`.
String newLinkToken([Random? random]) {
  const letters = 'abcdefghijkmnpqrstuvwxyz23456789'; // Without l, o, 0 and 1.
  final source = random ?? Random.secure();
  return [
    for (var i = 0; i < 8; i++) letters[source.nextInt(letters.length)],
  ].join();
}
