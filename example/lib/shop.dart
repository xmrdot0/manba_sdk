import 'dart:async';

import 'package:flutter/material.dart';
import 'package:manba_sdk/manba_sdk.dart';

const products = [
  (id: '11', name: 'Coffee', price: 24.0),
  (id: '12', name: 'Dates', price: 45.5),
  (id: '13', name: 'Perfume', price: 180.0),
];

class DemoShopApp extends StatefulWidget {
  const DemoShopApp({super.key});

  @override
  State<DemoShopApp> createState() => _DemoShopAppState();
}

class _DemoShopAppState extends State<DemoShopApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late final StreamSubscription<ManbaDeepLink> _links;

  @override
  void initState() {
    super.initState();
    // One place for every link: tapped before the install, or after it.
    _links = Manba.onDeepLink.listen((link) => _open(link.path));
  }

  @override
  void dispose() {
    _links.cancel();
    super.dispose();
  }

  /// The app decides what a path means, and ignores those it doesn't know.
  void _open(String path) {
    for (final product in products) {
      if (path != '/offer/${product.id}') continue;
      _navigator.currentState?.push(
        MaterialPageRoute<void>(
          builder: (_) => OfferScreen(name: product.name, price: product.price),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Manba shop',
    navigatorKey: _navigator,
    theme: ThemeData(colorSchemeSeed: const Color(0xFFFF5A36)),
    home: const ShopScreen(),
  );
}

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  final _link = TextEditingController();
  late final StreamSubscription<ManbaAttribution> _decided;
  ManbaAttribution? _attribution;

  @override
  void initState() {
    super.initState();
    _decided = Manba.onAttributionChanged.listen(
      (value) => setState(() => _attribution = value),
    );
    Manba.getAttribution().then((value) {
      if (mounted) setState(() => _attribution ??= value);
    });
    Manba.recordScreenView('Shop');
  }

  @override
  void dispose() {
    _decided.cancel();
    _link.dispose();
    super.dispose();
  }

  Future<void> _openLink() async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri.tryParse(_link.text.trim());
    if (uri != null && await Manba.handleLink(uri)) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('That is not a Manba link.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final source = _attribution;
    return Scaffold(
      appBar: AppBar(title: const Text('Manba shop')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.hub),
              title: const Text('This install came from'),
              subtitle: Text(
                source == null
                    ? 'not known yet'
                    : [
                        source.status.name,
                        ?source.network,
                        ?source.campaign,
                        ?source.reason,
                      ].join(' · '),
              ),
            ),
          ),
          for (final product in products)
            ListTile(
              title: Text(product.name),
              subtitle: Text('${product.price.toStringAsFixed(2)} SAR'),
              trailing: BuyButton(name: product.name, price: product.price),
            ),
          const Divider(height: 32),
          TextField(
            controller: _link,
            decoration: InputDecoration(
              labelText: 'Open a Manba link, https://.../l/...',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: 'Open',
                onPressed: _openLink,
                icon: const Icon(Icons.arrow_forward),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OfferScreen extends StatelessWidget {
  const OfferScreen({super.key, required this.name, required this.price});

  final String name;
  final double price;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Offer: $name')),
    body: Center(
      child: BuyButton(name: name, price: price),
    ),
  );
}

class BuyButton extends StatelessWidget {
  const BuyButton({super.key, required this.name, required this.price});

  final String name;
  final double price;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: () {
      Manba.recordChargedEvent(
        {
          'Amount': price,
          'Currency': 'SAR',
          // The order number: this order counts once, however often it is sent.
          'Charged ID': 'demo_${DateTime.now().microsecondsSinceEpoch}',
        },
        [
          {'name': name, 'qty': 1},
        ],
      );
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Bought: $name')));
    },
    child: const Text('Buy'),
  );
}
