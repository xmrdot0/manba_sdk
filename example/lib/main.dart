import 'package:flutter/material.dart';
import 'package:manba_sdk/manba_sdk.dart';

import 'shop.dart';

/// The app's ID in Manba. Keep it the same for an installed app.
const demoAccountId = 'ACC-DEMO';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Manba.setDebugLevel(ManbaLogLevel.debug);
  await Manba.init(accountId: demoAccountId, token: 'mnb_test_example');
  runApp(const DemoShopApp());
}
