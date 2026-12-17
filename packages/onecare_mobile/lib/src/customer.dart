part of 'app.dart';

class Discover extends StatefulWidget {
  const Discover({
    super.key,
    required this.api,
    required this.actor,
    required this.signIn,
    required this.booked,
  });
  final OnecareApi api;
  final Data? actor;
  final Future<bool> Function() signIn;
  final VoidCallback booked;
  @override
  State<Discover> createState() => _DiscoverState();
}

class _DiscoverState extends State<Discover> {
  late Future<List<Data>> cities = widget.api.list('/cities');
  Future<List<Data>>? catalog;
  String? cityId, category;
  bool allCategories = false;
  String query = '';
  final scroll = ScrollController();
  final servicesKey = GlobalKey();

  @override
  void dispose() {
    scroll.dispose();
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
        catalog = widget.api.list('/catalog/$cityId');
        category = null;
      });
    }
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
      return ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(19, 15, 19, 24),
        children: [
          Row(
            children: [
              const Brand(),
              const Spacer(),
              if (widget.actor == null)
                OutlinedButton(
                  onPressed: widget.signIn,
                  child: const Text('Sign in'),
                )
              else
                CircleAvatar(
                  backgroundColor: seafoam,
                  child: Text(
                    (widget.actor!['name'] as String).characters.first,
                    style: const TextStyle(color: teal),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            borderRadius: BorderRadius.circular(15),
            onTap: city == null
                ? null
                : () => pickCity(options, city['id'] as String),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  squareIcon(Icons.location_on_outlined, size: 35),
                  const SizedBox(width: 9),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'SERVICE LOCATION',
                        style: TextStyle(
                          color: muted,
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.35,
                        ),
                      ),
                      const SizedBox(height: 3),
                      strong(
                        city?['name'] as String? ?? 'Select city',
                        size: 16,
                      ),
                    ],
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.keyboard_arrow_down_rounded, size: 19),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('service-search'),
            onChanged: (value) =>
                setState(() => query = value.trim().toLowerCase()),
            decoration: const InputDecoration(
              hintText: 'Search cleaning, AC repair, plumbing…',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 15),
          if (query.isEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 170,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const ColoredBox(color: night),
                    Image.asset(
                      'assets/technician.webp',
                      package: 'onecare_mobile',
                      fit: BoxFit.cover,
                      alignment: Alignment.topRight,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [night, Color(0xc3113034), Color(0x00113034)],
                          stops: [0, 0.45, 0.92],
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.all(17),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'HOME & WORKPLACE',
                              style: TextStyle(
                                color: Color(0xffc5ffeb),
                                fontSize: 9,
                                letterSpacing: 1.8,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 7),
                            strong(
                              'Everyday help.\nOne place.',
                              color: Colors.white,
                              size: 28,
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              style: TextButton.styleFrom(
                                foregroundColor: night,
                                backgroundColor: mint,
                                minimumSize: const Size(0, 33),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                              ),
                              onPressed: () {
                                final anchor = servicesKey.currentContext;
                                if (anchor != null) {
                                  Scrollable.ensureVisible(
                                    anchor,
                                    duration: const Duration(milliseconds: 320),
                                  );
                                }
                              },
                              child: const Text(
                                'Explore services  →',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
          ],
          if (snapshot.hasError)
            stateCard(
              snapshot.error.toString(),
              retry: () => setState(() => cities = widget.api.list('/cities')),
            )
          else
            FutureBuilder<List<Data>>(
              future: catalog,
              builder: (context, results) {
                if (results.hasError) {
                  return stateCard(
                    results.error.toString(),
                    retry: () => setState(
                      () =>
                          catalog = widget.api.list('/catalog/${city?['id']}'),
                    ),
                  );
                }
                if (!results.hasData) return const LinearProgressIndicator();
                final data = results.data!;
                final categories = {
                  for (final item in data) item['category_id'] as String: item,
                };
                const topCategories = [
                  'cleaning',
                  'repairs',
                  'plumbing',
                  'electrical',
                  'carpentry',
                  'pest',
                  'painting',
                  'moving',
                ];
                final categoryOrder = [
                  ...topCategories.where(categories.containsKey),
                  ...categories.keys.where(
                    (key) => !topCategories.contains(key),
                  ),
                ];
                final shown = data
                    .where(
                      (item) =>
                          (category == null ||
                              item['category_id'] == category) &&
                          '${item['name']} ${item['category_name']}'
                              .toLowerCase()
                              .contains(query),
                    )
                    .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (query.isEmpty) ...[
                      Row(
                        children: [
                          Expanded(
                            child: strong('What do you need?', size: 22),
                          ),
                          TextButton(
                            onPressed: () =>
                                setState(() => allCategories = !allCategories),
                            child: Text(
                              allCategories ? 'Show less' : 'View all',
                            ),
                          ),
                        ],
                      ),
                      GridView.count(
                        crossAxisCount: 4,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 7,
                        mainAxisSpacing: 7,
                        childAspectRatio: 0.99,
                        children: [
                          for (final (index, key)
                              in (allCategories
                                      ? categoryOrder
                                      : categoryOrder.take(8))
                                  .indexed)
                            Material(
                              color: category == key ? seafoam : Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(15),
                                side: BorderSide(
                                  color: category == key ? teal : line,
                                ),
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(15),
                                onTap: () => setState(
                                  () => category = category == key ? null : key,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    squareIcon(
                                      serviceIcon(
                                        categories[key]!['icon'] as String,
                                      ),
                                      background:
                                          _palette[index % _palette.length],
                                      size: 34,
                                    ),
                                    const SizedBox(height: 5),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 3,
                                      ),
                                      child: Text(
                                        categories[key]!['category_name']
                                            as String,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          height: 1.05,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 19),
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
                                : categories[category]!['category_name']
                                      as String,
                            size: 23,
                          ),
                        ),
                        if (category != null)
                          TextButton(
                            onPressed: () => setState(() => category = null),
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (shown.isEmpty)
                      stateCard('No services match your search.'),
                    for (final item in shown)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: Tiles(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              squareIcon(serviceIcon(item['icon'] as String)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    strong(item['name'] as String, size: 15),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${inr(item['price_paise'] as int)} + GST  ·  ${item['duration_minutes']} min',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              FilledButton.tonal(
                                onPressed: () async {
                                  if (widget.actor == null &&
                                      !await widget.signIn()) {
                                    return;
                                  }
                                  if (!context.mounted) return;
                                  final booked = await Navigator.of(context)
                                      .push<bool>(
                                        MaterialPageRoute(
                                          builder: (_) => BookService(
                                            api: widget.api,
                                            service: item,
                                            city: city!,
                                          ),
                                        ),
                                      );
                                  if (booked == true && mounted) {
                                    widget.booked();
                                  }
                                },
                                child: const Text('Book'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
        ],
      );
    },
  );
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
    return Scaffold(
      appBar: AppBar(title: const Text('Book a service')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 610),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 27),
            children: [
              Tiles(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    squareIcon(serviceIcon(widget.service['icon'] as String)),
                    const SizedBox(height: 12),
                    strong(widget.service['name'] as String, size: 28),
                    const SizedBox(height: 6),
                    Text(widget.service['description'] as String),
                    const SizedBox(height: 10),
                    Text(
                      '${inr(price)} + ${inr(tax)} GST',
                      style: const TextStyle(color: muted),
                    ),
                    const SizedBox(height: 4),
                    strong('${inr(price + tax)} total', size: 19),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              strong('Service address'),
              const SizedBox(height: 9),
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
                  OutlinedButton.icon(
                    icon: Icon(
                      location == null
                          ? Icons.my_location
                          : Icons.check_circle_outline,
                    ),
                    label: Text(
                      location == null
                          ? 'Pin current location'
                          : 'Update map pin',
                    ),
                    onPressed: () => action(context, () async {
                      final position = await currentLocation();
                      if (mounted) setState(() => location = position);
                    }),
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
              if (location != null)
                Text(
                  'Map pin set · ${widget.city['radius_km']} km service radius',
                  style: const TextStyle(fontSize: 12, color: muted),
                ),
              const SizedBox(height: 9),
              TextField(
                controller: notes,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),
              const SizedBox(height: 18),
              strong('Appointment'),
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
                      final now = DateTime.now().toUtc().add(
                        const Duration(hours: 5, minutes: 30),
                      );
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
                      retry: () => setState(
                        () => organizations = widget.api.list('/organizations'),
                      ),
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
              const SizedBox(height: 15),
              FilledButton(
                onPressed: saving ? null : save,
                child: Text(saving ? 'Requesting…' : 'Confirm booking'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
