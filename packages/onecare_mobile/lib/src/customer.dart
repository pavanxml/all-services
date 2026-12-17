part of 'app.dart';

class Discover extends StatefulWidget {
  const Discover({
    super.key,
    required this.api,
    required this.actor,
    required this.signIn,
    required this.booked,
    required this.account,
    required this.initialCity,
    required this.cityChanged,
    required this.baskets,
  });
  final Map<String, MarketBasket> baskets;
  final OnecareApi api;
  final Data? actor;
  final Future<bool> Function() signIn;
  final VoidCallback booked, account;
  final String? initialCity;
  final ValueChanged<String> cityChanged;
  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  late Future<List<Data>> cities = widget.api.list('/cities');
  Future<List<Data>>? catalog;
  late String? cityId = widget.initialCity;
  String? category;
  final search = TextEditingController();
  bool allCategories = false;
  String query = '';
  String channel = 'services';
  final scroll = ScrollController();
  final servicesKey = GlobalKey();

  @override
  void dispose() {
    scroll.dispose();
    search.dispose();
    super.dispose();
  }

  Future<void> pickCity(List<Data> items, String current) async {
    final chosen = await showModalBottomSheet<Data>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
          children: [
            strong('Choose your city', size: 25),
            const SizedBox(height: 10),
            for (final item in items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: squareIcon(Icons.location_on_outlined),
                title: Text(item['name'] as String),
                subtitle: Text(
                  'PIN codes: ${(item['pins'] as List).join(', ')}',
                ),
                trailing: item['id'] == current
                    ? const Icon(Icons.check_circle, color: teal)
                    : null,
                onTap: () => Navigator.pop(context, item),
              ),
          ],
        ),
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        cityId = chosen['id'] as String;
        widget.cityChanged(cityId!);
        scroll.jumpTo(0);
        catalog = widget.api.list('/catalog/$cityId');
        query = '';
        search.clear();
        category = null;
      });
    }
  }

  void clearSearch() {
    search.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      query = '';
      category = null;
    });
    scroll.jumpTo(0);
  }

  void filter(String id) {
    setState(() => category = category == id ? null : id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = servicesKey.currentContext;
      if (anchor != null && category != null) {
        Scrollable.ensureVisible(
          anchor,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> book(Data item, Data city) async {
    if (widget.actor == null && !await widget.signIn()) return;
    if (!mounted) return;
    final booked = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BookService(api: widget.api, service: item, city: city),
      ),
    );
    if (booked == true && mounted) widget.booked();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Data>>(
    future: cities,
    builder: (context, snapshot) {
      final options = snapshot.data ?? [];
      final city =
          options
              .where((value) => value['id'] == (cityId ?? 'hyderabad'))
              .firstOrNull ??
          options.firstOrNull;
      if (city != null) catalog ??= widget.api.list('/catalog/${city['id']}');
      final serviceMode = channel == 'services';
      final basket = widget.baskets.putIfAbsent(
        '${city?['id']}/$channel',
        MarketBasket.new,
      );
      return ColoredBox(
        color: Colors.white,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                controller: scroll,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 7),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xffd0f5ee), Color(0xffeafbec)],
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Logo(size: 48),
                            const SizedBox(width: 11),
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: city == null
                                    ? null
                                    : () => pickCity(
                                        options,
                                        city['id'] as String,
                                      ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'YOUR LOCATION',
                                      style: TextStyle(
                                        color: teal,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 1.1,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            city?['name'] as String? ??
                                                'Choose city',
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -.5,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 20,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (widget.actor == null)
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: night,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                  ),
                                ),
                                onPressed: widget.signIn,
                                icon: const Icon(
                                  Icons.person_outline_rounded,
                                  size: 18,
                                ),
                                label: const Text('Sign in'),
                              )
                            else
                              IconButton(
                                tooltip: 'Your account',
                                onPressed: widget.account,
                                icon: CircleAvatar(
                                  backgroundColor: night,
                                  child: strong(
                                    (widget.actor!['name'] as String)
                                        .characters
                                        .first
                                        .toUpperCase(),
                                    size: 17,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 13),
                        _ChannelTabs(
                          channel: channel,
                          select: (id) {
                            clearSearch();
                            setState(() {
                              channel = id;
                              allCategories = false;
                            });
                          },
                        ),
                        const SizedBox(height: 11),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: softShadow,
                          ),
                          child: TextField(
                            controller: search,
                            key: const Key('service-search'),
                            textInputAction: TextInputAction.search,
                            onChanged: (value) {
                              if (scroll.hasClients) scroll.jumpTo(0);
                              setState(() {
                                query = value.trim().toLowerCase();
                                category = null;
                              });
                            },
                            decoration: InputDecoration(
                              hintText: switch (channel) {
                                'shop' => 'Search kurtas, shoes, bags…',
                                'food' => 'Search biryani, dosa, pizza…',
                                _ => 'Search services, tutors, pet care…',
                              },
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: const BorderSide(
                                  color: Color(0xffcbe6df),
                                ),
                              ),
                              prefixIcon: const Icon(
                                Icons.search_rounded,
                                color: teal,
                              ),
                              suffixIcon: query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      onPressed: clearSearch,
                                      icon: const Icon(Icons.close_rounded),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!serviceMode && city != null)
                    _MarketShelf(
                      key: ValueKey('${city['id']}/$channel'),
                      api: widget.api,
                      city: city,
                      channel: channel,
                      query: query,
                      basket: basket,
                      changed: () => setState(() {}),
                    )
                  else ...[
                    if (query.isEmpty)
                      Image.asset(
                        'assets/neighbourhood.webp',
                        package: 'onecare_mobile',
                        excludeFromSemantics: true,
                        fit: BoxFit.cover,
                        height: (MediaQuery.sizeOf(context).width * .39).clamp(
                          116.0,
                          198.0,
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      child: snapshot.hasError
                          ? stateCard(
                              snapshot.error.toString(),
                              retry: () => setState(() {
                                cities = widget.api.list('/cities');
                              }),
                            )
                          : snapshot.hasData && city == null
                          ? stateCard('No service cities are available yet.')
                          : FutureBuilder<List<Data>>(
                              key: ValueKey(city?['id']),
                              future: catalog,
                              builder: (context, results) {
                                if (results.hasError) {
                                  return stateCard(
                                    results.error.toString(),
                                    retry: () => setState(() {
                                      catalog = widget.api.list(
                                        '/catalog/${city?['id']}',
                                      );
                                    }),
                                  );
                                }
                                if (!results.hasData) {
                                  return const LinearProgressIndicator();
                                }
                                final data = results.data!;
                                final categories = {
                                  for (final item in data)
                                    item['category_id'] as String: item,
                                };
                                const top = [
                                  'cleaning',
                                  'repairs',
                                  'beauty',
                                  'pets',
                                  'auto',
                                  'fitness',
                                  'learning',
                                  'photo',
                                  'salon',
                                  'workplace',
                                  'events',
                                  'tech',
                                  'plumbing',
                                  'electrical',
                                  'moving',
                                ];
                                final order = [
                                  ...top.where(categories.containsKey),
                                  ...categories.keys.where(
                                    (id) => !top.contains(id),
                                  ),
                                ];
                                final shown = data
                                    .where(
                                      (item) =>
                                          (category == null ||
                                              item['category_id'] ==
                                                  category) &&
                                          "${item['name']} ${item['category_name']} ${item['description']}"
                                              .toLowerCase()
                                              .contains(query),
                                    )
                                    .toList();
                                final large =
                                    MediaQuery.textScalerOf(context).scale(12) >
                                    14;
                                final cols = large
                                    ? 2
                                    : MediaQuery.sizeOf(context).width < 360
                                    ? 3
                                    : 4;
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (query.isEmpty) ...[
                                      Row(
                                        children: [
                                          Expanded(
                                            child: strong(
                                              'Explore services',
                                              size: 21,
                                            ),
                                          ),
                                          TextButton(
                                            onPressed: () => setState(
                                              () => allCategories =
                                                  !allCategories,
                                            ),
                                            child: Text(
                                              allCategories
                                                  ? 'Show less'
                                                  : 'View all',
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      LayoutBuilder(
                                        builder: (context, box) => Wrap(
                                          spacing: 8,
                                          runSpacing: 13,
                                          children: [
                                            for (final id
                                                in allCategories
                                                    ? order
                                                    : order.take(
                                                        cols == 3 ? 6 : 8,
                                                      ))
                                              SizedBox(
                                                width:
                                                    (box.maxWidth -
                                                        8 * (cols - 1)) /
                                                    cols,
                                                child: Material(
                                                  color: category == id
                                                      ? seafoam
                                                      : Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(17),
                                                  child: InkWell(
                                                    key: Key('category-$id'),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          17,
                                                        ),
                                                    onTap: () => filter(id),
                                                    child: Padding(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            vertical: 4,
                                                          ),
                                                      child: Column(
                                                        children: [
                                                          ServiceArt(
                                                            id,
                                                            size:
                                                                (box.maxWidth /
                                                                        cols *
                                                                        .62)
                                                                    .clamp(
                                                                      48.0,
                                                                      68.0,
                                                                    ),
                                                          ),
                                                          const SizedBox(
                                                            height: 6,
                                                          ),
                                                          Text(
                                                            categories[id]!['category_name']
                                                                as String,
                                                            textAlign: TextAlign
                                                                .center,
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 12,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  letterSpacing:
                                                                      -.15,
                                                                  height: 1.22,
                                                                ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 19),
                                      const Divider(height: 1, color: line),
                                      const SizedBox(height: 10),
                                    ],
                                    Row(
                                      key: servicesKey,
                                      children: [
                                        Expanded(
                                          child: strong(
                                            query.isNotEmpty
                                                ? 'Search results'
                                                : category == null
                                                ? 'Book a service'
                                                : categories[category]?['category_name']
                                                          as String? ??
                                                      'Services',
                                            size: 21,
                                          ),
                                        ),
                                        if (category != null)
                                          TextButton(
                                            onPressed: clearSearch,
                                            child: const Text('All services'),
                                          )
                                        else
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 10,
                                            ),
                                            child: Text(
                                              '${shown.length} · Pilot prices',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: muted,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    if (shown.isEmpty)
                                      stateCard(
                                        'No services found. Try a different search.',
                                      ),
                                    for (final item in shown)
                                      _Offering(
                                        item: item,
                                        open: () => book(item, city!),
                                      ),
                                  ],
                                );
                              },
                            ),
                    ),
                  ],
                ],
              ),
            ),
            if (!serviceMode && city != null && basket.count > 0)
              _BasketBar(
                basket: basket,
                channel: channel,
                open: () async {
                  if (widget.actor == null && !await widget.signIn()) return;
                  if (!context.mounted) return;
                  final ordered = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _Checkout(
                        api: widget.api,
                        basket: basket,
                        channel: channel,
                        city: city,
                      ),
                    ),
                  );
                  if (!mounted) return;
                  setState(() {});
                  if (ordered == true) widget.booked();
                },
              ),
          ],
        ),
      );
    },
  );
}

class _Offering extends StatelessWidget {
  const _Offering({required this.item, required this.open});
  final Data item;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final price = item['price_paise'] as int;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Tiles(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
        child: Row(
          children: [
            ServiceArt(
              item['category_id'] as String,
              service: item['id'] as String,
              size: 46,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  strong(item['name'] as String, size: 15),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${inr(price)} + GST',
                        style: const TextStyle(
                          color: teal,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        "${item['duration_minutes']} min",
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            FilledButton.tonal(
              key: Key("book-${item['id']}"),
              onPressed: open,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 42),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('Book'),
            ),
          ],
        ),
      ),
    );
  }
}

class BookService extends StatefulWidget {
  const BookService({
    super.key,
    required this.api,
    required this.service,
    required this.city,
  });
  final OnecareApi api;
  final Data service;
  final Data city;
  @override
  State<BookService> createState() => _BookServiceState();
}

class _BookServiceState extends State<BookService> {
  final address = TextEditingController();
  final notes = TextEditingController();
  late String pin = (widget.city['pins'] as List).first as String;
  late Future<List<Data>> organizations = widget.api.list('/organizations');
  String? organization;
  DateTime? day;
  TimeOfDay? time;
  String key = requestKey();
  String? lastPayload;
  Data? location;
  bool saving = false;

  @override
  void dispose() {
    address.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (address.text.trim().length < 8 || day == null || time == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a full address and select a date and time.'),
        ),
      );
      return;
    }
    final appointment = DateTime.utc(
      day!.year,
      day!.month,
      day!.day,
      time!.hour,
      time!.minute,
    ).subtract(const Duration(hours: 5, minutes: 30));
    if (!appointment.isAfter(DateTime.now().toUtc())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Choose a future time in India.')),
      );
      return;
    }
    final payload = <String, dynamic>{
      'cityId': widget.city['id'],
      'serviceId': widget.service['id'],
      'pin': pin,
      'address': address.text.trim(),
      'notes': notes.text.trim(),
      'scheduledAt': appointment.toIso8601String(),
      if (organization != null) 'organizationId': organization,
      if (location != null) 'location': location,
    };
    final fingerprint = jsonEncode(payload);
    if (lastPayload != null && lastPayload != fingerprint) key = requestKey();
    lastPayload = fingerprint;
    setState(() => saving = true);
    await action(context, () async {
      await widget.api.request(
        '/bookings',
        method: 'POST',
        body: {...payload, 'idempotencyKey': key},
      );
      if (mounted) Navigator.pop(context, true);
    });
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final price = widget.service['price_paise'] as int;
    final tax = (price * (widget.service['gst_bps'] as int) / 10000).round();
    final now = DateTime.now().toUtc().add(
      const Duration(hours: 5, minutes: 30),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Book a service')),
      bottomNavigationBar: Material(
        color: Colors.white,
        elevation: 10,
        child: SafeArea(
          top: false,
          child: Center(
            heightFactor: 1,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 610),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        strong(inr(price + tax), size: 19),
                        const Text(
                          'Total incl. GST',
                          style: TextStyle(fontSize: 12, color: muted),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      key: const Key('confirm-booking'),
                      onPressed: saving ? null : save,
                      child: Text(saving ? 'Requesting…' : 'Confirm booking'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),

      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 610),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 27),
            children: [
              _ServiceBanner(
                widget.service,
                caption:
                    "${widget.city['name']}   /   ${widget.service['duration_minutes']} min",
                description: widget.service['description'] as String,
              ),
              const SizedBox(height: 22),
              _stepTitle(1, 'Service address'),
              const SizedBox(height: 13),
              DropdownButtonFormField<String>(
                initialValue: pin,
                decoration: const InputDecoration(labelText: 'PIN code'),
                items: (widget.city['pins'] as List)
                    .cast<String>()
                    .map(
                      (value) =>
                          DropdownMenuItem(value: value, child: Text(value)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => pin = value!),
              ),
              const SizedBox(height: 9),
              input(
                address,
                'Flat, street and locality',
                key: const Key('booking-address'),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (widget.city['center_lat'] != null)
                    OutlinedButton.icon(
                      icon: const Icon(Icons.map_outlined),
                      label: Text(
                        location == null ? 'Choose on map' : 'Edit pin on map',
                      ),
                      onPressed: () async {
                        final result = await Navigator.of(context).push<Data>(
                          MaterialPageRoute(
                            builder: (_) => LocationPicker(
                              city: widget.city,
                              location: location,
                            ),
                          ),
                        );
                        if (result != null && mounted) {
                          setState(() => location = result);
                        }
                      },
                    ),
                  TextButton(
                    onPressed: () async {
                      await fields(
                        context,
                        'Set map pin',
                        ['Latitude', 'Longitude'],
                        (values) async {
                          final latitude = double.tryParse(values[0]);
                          final longitude = double.tryParse(values[1]);
                          if (latitude == null ||
                              longitude == null ||
                              !latitude.isFinite ||
                              !longitude.isFinite ||
                              latitude.abs() > 90 ||
                              longitude.abs() > 180) {
                            throw const ApiError(
                              'Enter valid latitude and longitude.',
                              0,
                            );
                          }
                          if (pinDistance(widget.city, {
                                'latitude': latitude,
                                'longitude': longitude,
                              }) >
                              (widget.city['radius_km'] as num)) {
                            throw const ApiError(
                              'Choose a point inside the service area.',
                              0,
                            );
                          }
                          if (mounted) {
                            setState(
                              () => location = {
                                'latitude': latitude,
                                'longitude': longitude,
                              },
                            );
                          }
                        },
                      );
                    },
                    child: const Text('Enter coordinates'),
                  ),
                  if (location != null)
                    TextButton(
                      onPressed: () => setState(() => location = null),
                      child: const Text('Remove pin'),
                    ),
                ],
              ),
              if (location != null) ...[
                Text(
                  "Map pin set · ${km(pinDistance(widget.city, location!))} from ${widget.city['name']} centre",
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
                const SizedBox(height: 6),
                const Text(
                  'A pinned booking shows the live route once your professional shares their location. Valhalla (FOSSGIS) receives both map points and logs route requests. Remove the pin to book with an address only.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: muted),
                ),
              ],
              const SizedBox(height: 9),
              TextField(
                controller: notes,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),
              const SizedBox(height: 18),
              _stepTitle(2, 'Appointment'),
              const SizedBox(height: 12),
              _DayStrip(
                now: now,
                day: day,
                select: (value) => setState(() {
                  day = value;
                  if (DateUtils.isSameDay(value, now) &&
                      time != null &&
                      time!.hour * 60 + time!.minute <=
                          now.hour * 60 + now.minute) {
                    time = null;
                  }
                }),
              ),
              const SizedBox(height: 14),
              const Text(
                'Preferred time · IST',
                style: TextStyle(
                  color: muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final hour in [9, 11, 13, 15, 17, 19])
                      Padding(
                        padding: const EdgeInsets.only(right: 7),
                        child: ChoiceChip(
                          label: Text(
                            DateFormat(
                              'h a',
                            ).format(DateTime(2026, 1, 1, hour)),
                          ),
                          showCheckmark: false,
                          selected: time == TimeOfDay(hour: hour, minute: 0),
                          onSelected:
                              DateUtils.isSameDay(day, now) && now.hour >= hour
                              ? null
                              : (_) => setState(
                                  () => time = TimeOfDay(hour: hour, minute: 0),
                                ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(
                      day == null
                          ? 'Choose date'
                          : DateFormat('d MMM').format(day!),
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: day ?? now,
                        firstDate: now,
                        lastDate: now.add(const Duration(days: 89)),
                        currentDate: now,
                      );
                      if (picked != null && mounted) {
                        setState(() => day = picked);
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.schedule),
                    label: Text(
                      time == null
                          ? 'Choose time (IST)'
                          : '${time!.format(context)} IST',
                    ),
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime:
                            time ?? const TimeOfDay(hour: 10, minute: 0),
                      );
                      if (picked != null && mounted) {
                        setState(() => time = picked);
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              FutureBuilder<List<Data>>(
                future: organizations,
                builder: (_, snapshot) {
                  if (snapshot.hasError) {
                    return stateCard(
                      snapshot.error.toString(),
                      retry: () => setState(() {
                        organizations = widget.api.list('/organizations');
                      }),
                    );
                  }
                  if (snapshot.data?.isNotEmpty != true) {
                    return const SizedBox();
                  }
                  return DropdownButtonFormField<String>(
                    initialValue: organization,
                    decoration: const InputDecoration(labelText: 'Book for'),
                    items: [
                      const DropdownMenuItem(child: Text('Personal')),
                      for (final org in snapshot.data!)
                        DropdownMenuItem(
                          value: org['id'] as String,
                          child: Text(org['name'] as String),
                        ),
                    ],
                    onChanged: (value) => setState(() => organization = value),
                  );
                },
              ),
              const SizedBox(height: 8),
              _stepTitle(3, 'Review'),
              const SizedBox(height: 12),
              _Receipt(net: price, total: price + tax),
              const SizedBox(height: 10),
              detailLine(
                Icons.info_outline_rounded,
                'We’ll send your request for assignment. No payment is taken now.',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
