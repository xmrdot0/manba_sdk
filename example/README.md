# Manba example

A small shop that shows where its own install came from, sells things, and
opens Manba links. Nothing is really sold.

```sh
flutter run   # Sends to the live phase 0 project, as "Manba demo shop".
```

With the Firebase emulators instead (`DEVELOPMENT.md` in the repository):

```sh
flutter run --dart-define=MANBA_EMULATOR=10.0.2.2   # Android emulator
flutter run --dart-define=MANBA_EMULATOR=localhost  # iOS simulator
```

Installed this way it is organic. To count as a new install again, uninstall
it first.

## See a real attributed install

Google Play only names the link to an app that it installed itself:

1. Make an upload key, once, and keep it safe. Never commit it.

   ```sh
   keytool -genkey -v -keystore ~/manba-upload.jks -keyalg RSA -keysize 2048 \
     -validity 10000 -alias upload
   ```

2. Write `android/key.properties`, which git ignores:

   ```
   storeFile=/Users/you/manba-upload.jks
   storePassword=...
   keyAlias=upload
   keyPassword=...
   ```

3. `flutter build appbundle`, and upload
   `build/app/outputs/bundle/release/app-release.aab` to an internal testing
   release in the Play Console. Add yourself as a tester and accept the
   invitation.
4. In the dashboard, make a link with the Android app ID
   `io.manba.shop` and the screen `/offer/12`.
5. On an Android phone without the app, open the link and install from the page
   it leads to. The app opens on the offer and names the link's network.
