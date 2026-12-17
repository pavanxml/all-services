part of 'app.dart';

const _plum = Color(0xff783a62);
const _spice = Color(0xffaa411c);
Color _accent(String channel) => switch (channel) {
  'shop' => _plum,
  'food' => _spice,
  _ => teal,
};

class _ChannelTabs extends StatelessWidget {
  const _ChannelTabs({required this.channel, required this.select});
  final String channel;
  final ValueChanged<String> select;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      color: Colors.white,
    ),
    padding: const EdgeInsets.all(4),
    child: Row(
      children: [
        for (final (id, label, icon) in const [
          ('services', 'Services', Icons.grid_view_rounded),
          ('shop', 'Shop', Icons.shopping_bag_outlined),
          ('food', 'Food', Icons.restaurant_rounded),
        ])
          Expanded(
            flex: id == 'services' ? 12 : 10,
            child: Semantics(
              selected: id == channel,
              button: true,
              child: Material(
                color: id == channel ? _accent(id) : Colors.white,
                borderRadius: BorderRadius.circular(13),
                child: InkWell(
                  key: Key('tab-$id'),
                  borderRadius: BorderRadius.circular(13),
                  onTap: () => select(id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          icon,
                          color: id == channel ? Colors.white : _accent(id),
                          size: 18,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: id == channel ? Colors.white : ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class MarketBasket {
  final lines = <String, Data>{};
  String? _fingerprint, _key;
  int get count => lines.values.fold(0, (n, l) => n + (l['quantity'] as int));
  int get total => lines.values.fold(
    0,
    (n, l) => n + (l['quantity'] as int) * (l['price'] as int),
  );
  int quantity(Data product, Data option) =>
      lines["${product['id']}/${option['variant']}"]?['quantity'] as int? ?? 0;
  bool adjust(Data product, Data option, int change) {
    final key = "${product['id']}/${option['variant']}";
    final next = quantity(product, option) + change;
    if (next < 0 ||
        next > 10 ||
        next > (option['available'] as int) ||
        (!lines.containsKey(key) && lines.length >= 20)) {
      return false;
    }
    if (next == 0) {
      lines.remove(key);
    } else {
      lines[key] = {
        'item': product,
        'option': option,
        'quantity': next,
        'price': option['price'],
      };
    }
    return true;
  }

  List<Data> get orderLines => [
    for (final line in lines.values)
      {
        'product': line['item']['id'],
        'variant': line['option']['variant'],
        'quantity': line['quantity'],
      },
  ];
  String orderKey(Data draft) {
    final fingerprint = jsonEncode(draft);
    if (_fingerprint != fingerprint) {
      _key = requestKey();
      _fingerprint = fingerprint;
    }
    return _key!;
  }

  void clear() {
    lines.clear();
    _key = null;
    _fingerprint = null;
  }
}

class _MarketPhoto extends StatelessWidget {
  const _MarketPhoto(this.item, {required this.side, this.radius = 16});
  final Data item;
  final double side, radius;
  @override
  Widget build(BuildContext context) {
    final i = item['photo'] as int;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: side,
        child: OverflowBox(
          alignment: Alignment(i % 3 - 1.0, i ~/ 3 - 1.0),
          minWidth: side * 3,
          maxWidth: side * 3,
          minHeight: side * 3,
          maxHeight: side * 3,
          child: Image.asset(
            "assets/${item['channel']}.png",
            package: 'onecare_mobile',
            filterQuality: FilterQuality.medium,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}

class _MarketShelf extends StatefulWidget {
  const _MarketShelf({
    super.key,
    required this.api,
    required this.city,
    required this.channel,
    required this.query,
    required this.basket,
    required this.changed,
  });
  final OnecareApi api;
  final Data city;
  final String channel, query;
  final MarketBasket basket;
  final VoidCallback changed;
  @override
  State<_MarketShelf> createState() => _MarketShelfState();
}

class _MarketShelfState extends State<_MarketShelf> {
  bool get food => widget.channel == 'food';
  Color get accent => _accent(widget.channel);
  String? department;
  bool vegetarian = false;
  Future<List<Data>> load() =>
      widget.api.list("/market/${widget.city['id']}/${widget.channel}");
  late Future<List<Data>> inventory = load();

  Future<void> choose(Data item) async {
    final options = (item['options'] as List).cast<Data>();
    Data? selected = options
        .where((o) => (o['available'] as int) > 0)
        .firstOrNull;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) {
          final option = selected;
          final count = option == null
              ? 0
              : widget.basket.quantity(item, option);
          final canAdd =
              option != null &&
              count < math.min(10, option['available'] as int);
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: _MarketPhoto(
                      item,
                      side: math.min(MediaQuery.sizeOf(ctx).width - 44, 275.0),
                    ),
                  ),
                  const SizedBox(height: 18),
                  strong(item['name'] as String, size: 23),
                  const SizedBox(height: 6),
                  Text(
                    item['description'] as String,
                    style: const TextStyle(color: muted),
                  ),
                  const SizedBox(height: 12),
                  strong(
                    options.length == 1 ? 'Option' : 'Choose a size',
                    size: 15,
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final o in options)
                        ChoiceChip(
                          label: Text(o['variant'] as String),
                          selected: o == selected,
                          showCheckmark: false,
                          onSelected: o['available'] == 0
                              ? null
                              : (_) => update(() => selected = o),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (option != null)
                    strong(
                      '${inr(option['price'])} · incl. pilot GST',
                      size: 16,
                    ),
                  if (count > 0) Text('$count in your basket'),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    key: const Key('market-add'),
                    style: FilledButton.styleFrom(backgroundColor: accent),
                    icon: const Icon(Icons.add_shopping_cart_rounded, size: 19),
                    label: Text(
                      option == null
                          ? 'Sold out'
                          : canAdd
                          ? 'Add to basket'
                          : 'Quantity limit reached',
                    ),
                    onPressed: !canAdd
                        ? null
                        : () {
                            final added = widget.basket.adjust(item, option, 1);
                            Navigator.pop(ctx);
                            widget.changed();
                            if (!added) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Basket limit reached.'),
                                ),
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget tile(Data item, double side) {
    final options = (item['options'] as List).cast<Data>();
    final available = options.any((o) => o['available'] > 0);
    final variant = options.first;
    final count = options.fold<int>(
      0,
      (n, o) => n + widget.basket.quantity(item, o),
    );
    return SizedBox(
      width: side,
      child: Material(
        color: Colors.white,
        child: InkWell(
          key: Key("product-${item['id']}"),
          onTap: () => choose(item),
          borderRadius: BorderRadius.circular(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  _MarketPhoto(item, side: side),
                  if (food)
                    Positioned(
                      top: 9,
                      left: 9,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Icon(
                          Icons.circle,
                          size: 12,
                          color: item['vegetarian'] == true
                              ? const Color(0xff148245)
                              : _spice,
                          semanticLabel: item['vegetarian'] == true
                              ? 'Vegetarian'
                              : 'Non-vegetarian',
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: softShadow,
                      ),
                      child: count > 0
                          ? strong('$count added', size: 12, color: accent)
                          : Icon(Icons.add_rounded, color: accent, size: 20),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                item['name'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: ink,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                food
                    ? (item['vegetarian'] == true
                          ? 'Veg · ${variant['variant']}'
                          : 'Non-veg · ${variant['variant']}')
                    : item['department'] as String,
                style: const TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 4),
              strong(
                available ? inr(variant['price']) : 'Sold out',
                size: 16,
                color: accent,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Data>>(
    future: inventory,
    builder: (ctx, s) {
      if (s.hasError) {
        return stateCard(
          'Could not load the catalogue.',
          retry: () => setState(() => inventory = load()),
        );
      }
      if (!s.hasData) return const LinearProgressIndicator();
      final items = s.data!;
      final groups = items.map((i) => i['department'] as String).toSet();
      final match = items
          .where(
            (i) =>
                (department == null || department == i['department']) &&
                (!vegetarian || i['vegetarian'] == true) &&
                "${i['name']} ${i['department']} ${i['description']}"
                    .toLowerCase()
                    .contains(widget.query),
          )
          .toList();
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.query.isEmpty && items.isNotEmpty)
              Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: food
                      ? const Color(0xff4d2418)
                      : const Color(0xff49223f),
                  borderRadius: BorderRadius.circular(21),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              food ? 'ONECARE KITCHEN' : 'ONECARE STUDIO',
                              style: const TextStyle(
                                color: gold,
                                fontWeight: FontWeight.w800,
                                fontSize: 10,
                                letterSpacing: 1.05,
                              ),
                            ),
                            const SizedBox(height: 6),
                            strong(
                              food ? 'What’s cooking?' : 'The style edit',
                              size: 22,
                              color: Colors.white,
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Pilot catalogue',
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _MarketPhoto(
                      items.first,
                      side: math.min(
                        133.0,
                        MediaQuery.sizeOf(context).width * .33,
                      ),
                      radius: 0,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 9),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (food)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: const Text('Veg only'),
                        selected: vegetarian,
                        onSelected: (value) =>
                            setState(() => vegetarian = value),
                      ),
                    ),
                  for (final group in <String?>[null, ...groups])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(group ?? 'All'),
                        showCheckmark: false,
                        selected: department == group,
                        onSelected: (_) => setState(() => department = group),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (match.isEmpty)
              stateCard('Nothing matches these filters.')
            else
              LayoutBuilder(
                builder: (ctx, box) {
                  final columns = box.maxWidth < 250
                      ? 1
                      : box.maxWidth >= 520
                      ? 3
                      : 2;
                  final side = (box.maxWidth - (columns - 1) * 14) / columns;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 22,
                    children: [for (final item in match) tile(item, side)],
                  );
                },
              ),
          ],
        ),
      );
    },
  );
}

class _BasketBar extends StatelessWidget {
  const _BasketBar({
    required this.basket,
    required this.channel,
    required this.open,
  });
  final MarketBasket basket;
  final String channel;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
    child: FilledButton(
      key: const Key('view-basket'),
      onPressed: open,
      style: FilledButton.styleFrom(backgroundColor: _accent(channel)),
      child: Row(
        children: [
          const Icon(Icons.shopping_bag_outlined, size: 20),
          const SizedBox(width: 9),
          Expanded(child: Text('View basket (${basket.count})')),
          Text(inr(basket.total)),
          const SizedBox(width: 5),
          const Icon(Icons.arrow_forward_rounded, size: 19),
        ],
      ),
    ),
  );
}

class _Checkout extends StatefulWidget {
  const _Checkout({
    required this.api,
    required this.basket,
    required this.channel,
    required this.city,
  });
  final OnecareApi api;
  final MarketBasket basket;
  final String channel;
  final Data city;
  @override
  State<_Checkout> createState() => _CheckoutState();
}

class _CheckoutState extends State<_Checkout> {
  final address = TextEditingController();
  late String pin = (widget.city['pins'] as List).first as String;
  Data? location;
  bool sending = false;
  String? error;
  MarketBasket get basket => widget.basket;
  @override
  void dispose() {
    address.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (sending || basket.count == 0) return;
    if (address.text.trim().length < 8) {
      setState(
        () => error = 'Enter a full street address with at least 8 characters.',
      );
      return;
    }
    if (location == null) {
      setState(
        () => error =
            'Pin your delivery address to check the 25 km service area.',
      );
      return;
    }
    final draft = <String, dynamic>{
      'channel': widget.channel,
      'cityId': widget.city['id'],
      'pin': pin,
      'address': address.text.trim(),
      'location': ?location,
      'lines': basket.orderLines,
      'expectedTotal': basket.total,
    };
    setState(() {
      sending = true;
      error = null;
    });
    try {
      final result =
          await widget.api.request(
                '/orders',
                method: 'POST',
                body: {...draft, 'idempotencyKey': basket.orderKey(draft)},
              )
              as Data;
      basket.clear();
      if (!mounted) return;
      setState(() => sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text("Pilot order ${result['reference']} placed")),
      );
      Navigator.pop(context, true);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          sending = false;
          error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          sending = false;
          error =
              'Could not confirm the order. Check Bookings before trying again.';
        });
      }
    }
  }

  Future<void> refresh() async {
    setState(() => sending = true);
    try {
      final products = await widget.api.list(
        "/market/${widget.city['id']}/${widget.channel}",
      );
      final fresh = MarketBasket();
      for (final line in basket.lines.values) {
        final item = products
            .where((i) => i['id'] == line['item']['id'])
            .firstOrNull;
        if (item == null) continue;
        final option = (item['options'] as List)
            .cast<Data>()
            .where((o) => o['variant'] == line['option']['variant'])
            .firstOrNull;
        if (option != null && option['available'] > 0) {
          fresh.adjust(
            item,
            option,
            math.min(line['quantity'] as int, option['available'] as int),
          );
        }
      }
      if (mounted) {
        setState(() {
          basket.lines
            ..clear()
            ..addAll(fresh.lines);
          error =
              'Updated to the current prices and availability. Review before placing.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Could not refresh. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !sending,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.channel == 'food' ? 'Food basket' : 'Shopping bag'),
        actions: [
          IconButton(
            tooltip: 'Refresh basket',
            onPressed: sending ? null : refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      bottomNavigationBar: basket.count == 0
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: FilledButton(
                  key: const Key('place-order'),
                  onPressed: sending ? null : submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent(widget.channel),
                  ),
                  child: Text(
                    sending
                        ? 'Please wait…'
                        : 'Place pilot order · ${inr(basket.total)}',
                  ),
                ),
              ),
            ),
      body: SafeArea(
        top: false,
        child: AbsorbPointer(
          absorbing: sending,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (basket.count == 0)
                stateCard('Your basket is empty. Go back to browse.')
              else ...[
                for (final line in basket.lines.values)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Tiles(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          _MarketPhoto(
                            line['item'] as Data,
                            side: 84,
                            radius: 12,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                strong(
                                  line['item']['name'] as String,
                                  size: 16,
                                ),
                                Text(
                                  "${line['option']['variant']} · ${inr(line['price'])} each",
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 13,
                                  ),
                                ),
                                Row(
                                  children: [
                                    IconButton(
                                      tooltip: 'Remove one',
                                      onPressed: () => setState(() {
                                        basket.adjust(
                                          line['item'],
                                          line['option'],
                                          -1,
                                        );
                                      }),
                                      icon: Icon(
                                        line['quantity'] == 1
                                            ? Icons.delete_outline
                                            : Icons.remove_rounded,
                                      ),
                                    ),
                                    strong('${line['quantity']}', size: 16),
                                    IconButton(
                                      tooltip: 'Add one',
                                      onPressed:
                                          line['quantity'] >=
                                                  line['option']['available'] ||
                                              line['quantity'] >= 10
                                          ? null
                                          : () => setState(() {
                                              basket.adjust(
                                                line['item'],
                                                line['option'],
                                                1,
                                              );
                                            }),
                                      icon: const Icon(Icons.add_rounded),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Tiles(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      strong("Delivery · ${widget.city['name']}", size: 18),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: pin,
                        decoration: const InputDecoration(
                          labelText: 'Delivery PIN code',
                        ),
                        items: [
                          for (final p in widget.city['pins'] as List)
                            DropdownMenuItem(
                              value: p as String,
                              child: Text(p),
                            ),
                        ],
                        onChanged: (v) => setState(() => pin = v!),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        key: const Key('order-address'),
                        controller: address,
                        onChanged: (_) {
                          if (error != null) setState(() => error = null);
                        },
                        maxLength: 240,
                        decoration: const InputDecoration(
                          labelText: 'Flat, street and locality',
                        ),
                      ),
                      if (widget.city['center_lat'] != null)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.map_outlined),
                          label: Text(
                            location == null
                                ? 'Set delivery pin'
                                : 'Change delivery pin',
                          ),
                          onPressed: () async {
                            FocusScope.of(context).unfocus();
                            final point = await Navigator.push<Data>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => LocationPicker(
                                  city: {
                                    ...widget.city,
                                    'radius_km': math.min(
                                      25,
                                      (widget.city['radius_km'] as num),
                                    ),
                                  },
                                  location: location,
                                ),
                              ),
                            );
                            if (!mounted) return;
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) FocusScope.of(context).unfocus();
                            });
                            if (point != null) {
                              setState(() {
                                location = point;
                                error = null;
                              });
                            }
                          },
                        ),
                      if (location != null) ...[
                        const Text(
                          'Track your courier to pickup, then to your door when they share location. Valhalla (FOSSGIS) receives both map points and logs requests.',
                        ),
                        TextButton(
                          onPressed: () => setState(() => location = null),
                          child: const Text('Remove tracking pin'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Pilot order only. Prices include sample GST. No payment, real goods or restaurant delivery.',
                  style: TextStyle(color: muted, fontSize: 13, height: 1.45),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(error!, style: const TextStyle(color: _spice)),
                  ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
