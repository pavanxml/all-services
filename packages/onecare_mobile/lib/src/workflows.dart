part of 'app.dart';

Future<bool> fields(
  BuildContext context,
  String title,
  List<String> labels,
  Future<void> Function(List<String>) submit,
) async {
  final controllers = labels.map((_) => TextEditingController()).toList();
  try {
    return await showDialog<bool>(
          context: context,
          builder: (context) {
            final form = GlobalKey<FormState>();
            var busy = false;
            String? error;
            return StatefulBuilder(
              builder: (context, update) => AlertDialog(
                title: Text(title),
                content: Form(
                  key: form,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final (index, label) in labels.indexed)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: input(controllers[index], label),
                          ),
                        if (error != null)
                          Text(
                            error!,
                            style: const TextStyle(color: Colors.red),
                          ),
                      ],
                    ),
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () async {
                            if (!form.currentState!.validate()) return;
                            update(() {
                              busy = true;
                              error = null;
                            });
                            try {
                              await submit(
                                controllers
                                    .map((controller) => controller.text.trim())
                                    .toList(),
                              );
                              if (context.mounted) Navigator.pop(context, true);
                            } catch (value) {
                              if (context.mounted) {
                                update(() {
                                  busy = false;
                                  error = value.toString();
                                });
                              }
                            }
                          },
                    child: Text(busy ? 'Saving…' : 'Save'),
                  ),
                ],
              ),
            );
          },
        ) ??
        false;
  } finally {
    // Let the dialog finish its exit animation before disposing its fields.
    Future<void>.delayed(const Duration(milliseconds: 400), () {
      for (final controller in controllers) {
        controller.dispose();
      }
    });
  }
}

class BookingList extends StatefulWidget {
  const BookingList({
    super.key,
    required this.api,
    required this.actor,
    required this.changes,
    required this.workspace,
    required this.revision,
    required this.refresh,
  });
  final OnecareApi api;
  final Data actor;
  final ValueNotifier<int> changes;
  final Workspace workspace;
  final int revision;
  final VoidCallback refresh;
  @override
  State<BookingList> createState() => _BookingListState();
}

class _BookingListState extends State<BookingList> {
  int page = 1;
  int filterRevision = 0;
  String status = '';
  String channel = '';
  Widget channelTabs() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(18),
    ),
    child: Row(
      children: [
        for (final option in const [
          ('', 'All', Icons.grid_view_rounded, night),
          ('services', 'Services', Icons.home_repair_service_outlined, teal),
          ('shop', 'Shop', Icons.shopping_bag_outlined, Color(0xff873c68)),
          ('food', 'Food', Icons.restaurant_rounded, Color(0xffaf4016)),
        ])
          Expanded(
            child: Semantics(
              selected: channel == option.$1,
              button: true,
              child: InkWell(
                key: Key('orders-${option.$1}'),
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  if (channel != option.$1) {
                    setState(() {
                      channel = option.$1;
                      page = 1;
                      status = '';
                      filterRevision++;
                    });
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 170),
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: channel == option.$1
                        ? option.$4
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    children: [
                      Icon(
                        option.$3,
                        size: 19,
                        color: channel == option.$1 ? Colors.white : option.$4,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        option.$2,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: channel == option.$1 ? Colors.white : night,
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
  );
  bool get worker =>
      widget.workspace == Workspace.employee ||
      widget.workspace == Workspace.partner;
  Future<void> open(Data item) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => BookingDetail(
          api: widget.api,
          workspace: widget.workspace,
          actor: widget.actor,
          changes: widget.changes,
          bookingId: item['id'] as String,
        ),
      ),
    );
    if (mounted) widget.refresh();
  }

  Widget filters() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final code in [
          '',
          if (!worker) 'requested',
          'assigned',
          'accepted',
          'in_progress',
          'completed',
          'cancelled',
        ])
          Padding(
            padding: const EdgeInsets.only(right: 7),
            child: ChoiceChip(
              key: Key('filter-$code'),
              selected: status == code,
              showCheckmark: false,
              selectedColor: night,
              backgroundColor: Colors.white,
              shape: const StadiumBorder(),
              side: BorderSide(color: status == code ? night : line),
              label: Text(
                code.isEmpty ? 'All' : titleCase(code),
                style: TextStyle(
                  color: status == code ? Colors.white : muted,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              onSelected: (_) => setState(() {
                page = 1;
                status = code;
                filterRevision++;
              }),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => RemotePage<Data>(
    key: ValueKey((page, filterRevision)),
    load: () => widget.api.get(
      '/bookings?page=$page${channel.isEmpty ? "" : "&channel=$channel"}${status.isEmpty ? "" : "&status=$status"}',
    ),
    revision: widget.revision,
    builder: (snapshot, retry) => Frame(
      title: switch (widget.workspace) {
        Workspace.customer => 'Your bookings',
        Workspace.partner => 'Your jobs',
        Workspace.employee => 'Field assignments',
        Workspace.admin => 'Booking dispatch',
      },
      subtitle: switch (widget.workspace) {
        Workspace.customer =>
          'Track appointments, purchases and food deliveries.',
        Workspace.partner =>
          "Welcome, ${widget.actor['name']}. Review your service requests.",
        Workspace.employee =>
          "${widget.actor['name']}  ·  ${DateFormat('EEEE, d MMM').format(DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)))} IST",
        Workspace.admin =>
          'Assign requests and monitor progress across cities.',
      },
      action:
          (widget.workspace == Workspace.partner ||
              widget.workspace == Workspace.employee)
          ? PopupMenuButton<String>(
              tooltip: 'Dispatch location',
              icon: squareIcon(Icons.my_location_rounded),
              onSelected: (choice) => action(context, () async {
                if (choice == 'share') {
                  final position = await currentLocation();
                  await widget.api.request(
                    '/worker/location',
                    method: 'POST',
                    body: position,
                  );
                } else {
                  await widget.api.request(
                    '/worker/location',
                    method: 'DELETE',
                  );
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        choice == 'share'
                            ? 'Location shared for 30 minutes of dispatch.'
                            : 'Dispatch location removed.',
                      ),
                    ),
                  );
                }
              }),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'share',
                  child: Text('Share current location'),
                ),
                PopupMenuItem(
                  value: 'clear',
                  child: Text('Remove dispatch location'),
                ),
              ],
            )
          : null,
      refresh: () async => retry(),
      children: remoteList(snapshot, retry, (data) {
        final items = (data['items'] as List).cast<Data>();
        return [
          channelTabs(),
          const SizedBox(height: 12),
          if (worker && status.isEmpty && page == 1) ...[
            _WorkSummary(
              workspace: widget.workspace,
              items: items,
              open: open,
              partial: data['hasMore'] == true,
            ),
            const SizedBox(height: 12),
          ],
          filters(),
          const SizedBox(height: 12),
          if (items.isEmpty)
            stateCard(
              status.isEmpty
                  ? (worker
                        ? 'No assigned jobs yet. Use the location button above to share your dispatch location.'
                        : 'No bookings yet.')
                  : 'No ${titleCase(status).toLowerCase()} bookings.',
            ),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Tiles(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item['reference'] as String,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .5,
                              color: muted,
                            ),
                          ),
                        ),
                        pill(item['status'] as String),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        ServiceArt(
                          item['category_id'] as String,
                          service: item['service_id'] as String,
                          size: 48,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              strong(item['service_name'] as String, size: 17),
                              const SizedBox(height: 4),
                              Text(
                                "${item['city_name']}  ·  ${item['pin']}",
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    detailLine(
                      Icons.schedule_rounded,
                      "${ist(item['scheduled_at'] as String)} IST",
                    ),
                    if (widget.workspace == Workspace.admin)
                      detailLine(
                        Icons.people_alt_outlined,
                        "${item['customer_name']}  ·  ${item['assigned_name'] ?? 'Unassigned'}",
                      ),
                    if (worker)
                      detailLine(
                        Icons.location_on_outlined,
                        item['address'] as String,
                      ),
                    if (item['organization_name'] != null)
                      detailLine(
                        Icons.business_outlined,
                        item['organization_name'] as String,
                      ),
                    const Divider(height: 18, color: line),
                    Row(
                      children: [
                        Expanded(
                          child: strong(
                            inr(item['total_paise'] as int),
                            size: 17,
                          ),
                        ),
                        Flexible(
                          flex: 2,
                          child: TextButton.icon(
                            key: Key("view-${item['reference']}"),
                            onPressed: () => open(item),
                            iconAlignment: IconAlignment.end,
                            icon: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 17,
                            ),
                            label: Text(
                              worker
                                  ? 'View job'
                                  : widget.workspace == Workspace.admin &&
                                        item['status'] == 'requested'
                                  ? 'Review request'
                                  : 'View booking',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          if (page > 1 || data['hasMore'] == true)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: page > 1 ? () => setState(() => page--) : null,
                  child: const Text('Previous'),
                ),
                Text('Page $page'),
                TextButton(
                  onPressed: data['hasMore'] == true
                      ? () => setState(() => page++)
                      : null,
                  child: const Text('Next'),
                ),
              ],
            ),
        ];
      }),
    ),
  );
}

class _WorkSummary extends StatelessWidget {
  const _WorkSummary({
    required this.workspace,
    required this.items,
    required this.open,
    required this.partial,
  });
  final Workspace workspace;
  final List<Data> items;
  final ValueChanged<Data> open;
  final bool partial;
  @override
  Widget build(BuildContext context) {
    final partner = workspace == Workspace.partner;
    final active =
        items
            .where(
              (item) => [
                'assigned',
                'accepted',
                'in_progress',
              ].contains(item['status']),
            )
            .toList()
          ..sort(
            (a, b) => (a['scheduled_at'] as String).compareTo(
              b['scheduled_at'] as String,
            ),
          );
    final focus =
        active.where((item) => item['status'] == 'in_progress').firstOrNull ??
        (partner
            ? active.where((item) => item['status'] == 'assigned').firstOrNull
            : null) ??
        active.firstOrNull;
    return Container(
      decoration: BoxDecoration(
        gradient: ocean,
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                partner ? Icons.work_outline_rounded : Icons.route_rounded,
                color: gold,
                size: 19,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  partner ? 'JOB QUEUE' : 'FIELD SCHEDULE',
                  style: const TextStyle(
                    color: gold,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
              Text(
                '${active.length} active',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (focus == null)
            strong('No active jobs', color: Colors.white, size: 21)
          else ...[
            strong(
              focus['service_name'] as String,
              color: Colors.white,
              size: 22,
            ),
            const SizedBox(height: 6),
            detailLine(
              Icons.calendar_today_outlined,
              "${ist(focus['scheduled_at'] as String)} IST  ·  ${focus['city_name']}",
              color: seafoam,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () => open(focus),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: night,
                minimumSize: const Size(0, 42),
              ),
              label: Text(
                focus['status'] == 'assigned'
                    ? 'Review assignment'
                    : 'Continue job',
              ),
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            ),
          ],
          if (partial)
            const Text(
              'Based on the latest 50 jobs',
              style: TextStyle(color: seafoam, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

class BookingDetail extends StatefulWidget {
  const BookingDetail({
    super.key,
    required this.api,
    required this.workspace,
    required this.actor,
    required this.bookingId,
    required this.changes,
  });
  final OnecareApi api;
  final Workspace workspace;
  final Data actor;
  final String bookingId;
  final ValueNotifier<int> changes;
  @override
  State<BookingDetail> createState() => _BookingDetailState();
}

class _BookingDetailState extends State<BookingDetail>
    with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  String get root => '/bookings/${widget.bookingId}';
  bool working = false;
  bool shareOnAcceptance = false;
  final scroll = ScrollController();
  bool takeShareIntent() {
    final enabled = shareOnAcceptance;
    shareOnAcceptance = false;
    return enabled;
  }

  int revision = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.changes.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() => revision++);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.changes.removeListener(_refresh);
    scroll.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() callback) async {
    setState(() => working = true);
    await action(context, callback);
    if (mounted) {
      setState(() {
        working = false;
        revision++;
      });
    }
  }

  Future<void> dispatch(Data item) async {
    final roster = await widget.api.list(
      '/admin/bookings/${item['id']}/assignees',
    );
    if (!mounted) return;
    final chosen = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Choose an assignee'),
        children: [
          if (roster.isEmpty)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No eligible assignees. Pinned bookings require a recent worker location within range.',
              ),
            ),
          for (final person in roster)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, person['id']),
              child: Text(
                '${person['name']} · ${titleCase(person['role'] as String)}'
                '${person['distance_km'] == null ? '' : " · ${person['distance_km']} km"}',
              ),
            ),
        ],
      ),
    );
    if (chosen != null) {
      await widget.api.transition(item, 'assigned', assigneeId: chosen);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Booking details'),
      actions: [
        IconButton(
          tooltip: 'Refresh booking',
          onPressed: working ? null : _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 630),
        child: RemotePage<Data>(
          revision: revision,
          load: () => widget.api.get(root),
          builder: (snapshot, retry) => Column(
            children: [
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  children: remoteList(snapshot, retry, (item) {
                    final status = item['status'] as String;
                    final customer = widget.workspace == Workspace.customer;
                    final admin = widget.workspace == Workspace.admin;
                    final owner = item['customer_id'] == widget.actor['id'];
                    final worker =
                        !admin &&
                        !customer &&
                        item['assigned_to'] == widget.actor['id'];
                    final pinned =
                        item['latitude'] != null && item['longitude'] != null;
                    final offerRoute = pinned && worker && status == 'assigned';
                    final lines = (item['order_lines'] as List?)?.cast<Data>();
                    final liveVisit =
                        pinned &&
                        (worker || (customer && owner)) &&
                        (status == 'accepted' || status == 'in_progress');
                    final next = {
                      'assigned': ('accepted', 'Accept job'),
                      'accepted': (
                        'in_progress',
                        lines == null
                            ? 'Start service'
                            : item['pickup_name'] == null
                            ? 'Out for delivery'
                            : 'Confirm pickup',
                      ),
                      'in_progress': (
                        'completed',
                        lines == null ? 'Complete service' : 'Mark delivered',
                      ),
                    }[status];
                    return [
                      if (liveVisit) ...[
                        Tiles(
                          child: _VisitMap(
                            key: ValueKey(item['id']),
                            item: item,
                            api: widget.api,
                            worker: worker,
                            owner: customer && owner,
                            takeShareIntent: takeShareIntent,
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _ServiceBanner(
                        item,
                        caption: item['reference'] as String,
                      ),
                      if (lines != null) ...[
                        const SizedBox(height: 14),
                        Tiles(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              strong(
                                item['category_id'] == 'food'
                                    ? 'ONECARE Kitchen'
                                    : 'ONECARE Studio',
                                size: 17,
                              ),
                              const Text(
                                'Pilot order · No physical delivery',
                                style: TextStyle(color: muted, fontSize: 12),
                              ),
                              if (item['pickup_name'] != null) ...[
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Icon(
                                      item['picked_up_at'] == null
                                          ? Icons.storefront_rounded
                                          : Icons.check_circle_rounded,
                                      color: teal,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        "${item['picked_up_at'] == null ? 'Pickup' : 'Collected'} · ${item['pickup_name']}",
                                        style: const TextStyle(
                                          color: teal,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              for (final entry in lines)
                                Padding(
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          "${entry['quantity']} × ${entry['name']} · ${entry['variant']}",
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      strong(
                                        inr(entry['quantity'] * entry['price']),
                                        size: 14,
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      if (status != 'cancelled') ...[
                        _VisitTrack(item),
                        const SizedBox(height: 14),
                      ],
                      if (working) const LinearProgressIndicator(),
                      if (admin && status == 'requested')
                        FilledButton(
                          onPressed: working
                              ? null
                              : () => run(() => dispatch(item)),
                          child: const Text('Assign booking'),
                        ),
                      if (offerRoute) ...[
                        const Text(
                          'Share your location with this customer while this visit is open. Valhalla (FOSSGIS) receives both map points and logs route requests.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: muted,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton.icon(
                          onPressed: working
                              ? null
                              : () => run(() async {
                                  shareOnAcceptance = true;
                                  try {
                                    await widget.api.transition(
                                      item,
                                      'accepted',
                                    );
                                    if (mounted && scroll.hasClients) {
                                      scroll.jumpTo(0);
                                    }
                                  } catch (_) {
                                    shareOnAcceptance = false;
                                    rethrow;
                                  }
                                }),
                          icon: const Icon(Icons.route_rounded),
                          label: const Text('Accept & share route'),
                        ),
                        TextButton(
                          onPressed: working
                              ? null
                              : () => run(() async {
                                  shareOnAcceptance = false;
                                  await widget.api.transition(item, 'accepted');
                                }),
                          child: const Text('Accept without sharing'),
                        ),
                      ] else if (!admin && !customer && next != null)
                        FilledButton(
                          onPressed: working
                              ? null
                              : () => run(() async {
                                  await widget.api.transition(item, next.$1);
                                  if (mounted &&
                                      scroll.hasClients &&
                                      lines != null) {
                                    scroll.jumpTo(0);
                                  }
                                }),
                          child: Text(next.$2),
                        ),
                      if (admin && status == 'requested' ||
                          !admin && !customer && next != null)
                        const SizedBox(height: 14),
                      Tiles(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                squareIcon(
                                  Icons.location_on_outlined,
                                  size: 36,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: strong(
                                    item['city_name'] as String,
                                    size: 17,
                                  ),
                                ),
                                Text(
                                  item['pin'] as String,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              item['address'] as String,
                              style: const TextStyle(height: 1.4),
                            ),
                            if (item['organization_name'] != null)
                              detailLine(
                                Icons.business_outlined,
                                item['organization_name'] as String,
                              ),
                            if (!customer)
                              detailLine(
                                Icons.person_outline_rounded,
                                item['customer_name'] as String,
                              ),
                            if ((item['notes'] as String?)?.isNotEmpty == true)
                              detailLine(
                                Icons.notes_rounded,
                                item['notes'] as String,
                              ),
                            const SizedBox(height: 10),
                            if (pinned && !liveVisit)
                              _VisitMap(
                                key: ValueKey(item['id']),
                                item: item,
                                api: widget.api,
                                worker:
                                    !admin &&
                                    !customer &&
                                    item['assigned_to'] == widget.actor['id'],
                                owner: owner,
                              )
                            else if (!pinned)
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: working
                                      ? null
                                      : () => run(() async {
                                          final map = await widget.api.get(
                                            '$root/map',
                                          );
                                          if (!await launchUrl(
                                            Uri.parse(map['url'] as String),
                                            mode:
                                                LaunchMode.externalApplication,
                                          )) {
                                            throw const ApiError(
                                              'Could not open your maps app.',
                                              0,
                                            );
                                          }
                                        }),
                                  icon: const Icon(Icons.directions_outlined),
                                  label: const Text('Open directions'),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _Receipt(
                        net: (item['net_paise'] ?? item['total_paise']) as int,
                        total: item['total_paise'] as int,
                        paid: item['payment_status'] == 'paid',
                      ),
                      const SizedBox(height: 12),
                      if (customer &&
                          owner &&
                          status == 'completed' &&
                          item['payment_status'] != 'paid')
                        FilledButton(
                          onPressed: working
                              ? null
                              : () => run(() async {
                                  final result =
                                      await widget.api.request(
                                            '$root/payment',
                                            method: 'POST',
                                          )
                                          as Data;
                                  if (result['checkoutUrl']
                                      case final String url) {
                                    await launchUrl(
                                      Uri.parse(url),
                                      mode: LaunchMode.externalApplication,
                                    );
                                  }
                                }),
                          child: const Text('Sandbox checkout'),
                        ),
                      if ((customer || admin) &&
                          item['payment_status'] == 'paid')
                        FilledButton.tonal(
                          onPressed: working
                              ? null
                              : () => run(() async {
                                  final result = await widget.api.get(
                                    '$root/invoice',
                                  );
                                  final doc = result['document'] as Data;
                                  if (!context.mounted) return;
                                  await showDialog<void>(
                                    context: context,
                                    builder: (context) => AlertDialog(
                                      title: const Text('Sandbox GST preview'),
                                      content: Text(
                                        '${result['reference']}\n${doc['service_name']}\nNet ${inr(doc['net_paise'] as int)}\n'
                                        'CGST ${inr(doc['cgst_paise'] as int)} · SGST ${inr(doc['sgst_paise'] as int)}\n'
                                        'IGST ${inr(doc['igst_paise'] as int)}\nTotal ${inr(doc['total_paise'] as int)}',
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context),
                                          child: const Text('Close'),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                          child: const Text('View invoice preview'),
                        ),
                    ];
                  }),
                ),
              ),
              if (snapshot.data case final Data item) _footer(item),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _footer(Data item) {
    final customer = widget.workspace == Workspace.customer;
    final admin = widget.workspace == Workspace.admin;
    final owner = item['customer_id'] == widget.actor['id'];
    final status = item['status'];
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if ((admin || (customer && owner)) &&
                  item['payment_status'] != 'paid' &&
                  ['requested', 'assigned', 'accepted'].contains(status))
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xffa5374c),
                    ),
                    onPressed: working
                        ? null
                        : () async {
                            final confirmed = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Cancel this booking?'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Keep booking'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Cancel booking'),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed == true && mounted) {
                              await run(() async {
                                await widget.api.transition(item, 'cancelled');
                              });
                            }
                          },
                    child: const Text(
                      'Cancel booking',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),

              Expanded(
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.headset_mic_outlined, size: 18),
                  onPressed: () => fields(
                    context,
                    'Booking support',
                    ['Subject', 'Message'],
                    (values) async {
                      await widget.api.request(
                        '/support',
                        method: 'POST',
                        body: {
                          'bookingId': item['id'],
                          'subject': values[0],
                          'message': values[1],
                        },
                      );
                    },
                  ),
                  label: const Text('Get help'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Updates extends StatefulWidget {
  const Updates({
    super.key,
    required this.api,
    required this.revision,
    required this.refresh,
    required this.open,
  });
  final OnecareApi api;
  final int revision;
  final VoidCallback refresh;
  final Future<void> Function(String) open;
  @override
  State<Updates> createState() => _UpdatesState();
}

class _UpdatesState extends State<Updates> {
  bool unreadOnly = false;
  Future<void> read(Data item) async {
    if (item['read_at'] != null) return;
    await widget.api.request(
      "/notifications/${item['id']}/read",
      method: 'PATCH',
    );
    widget.refresh();
  }

  @override
  Widget build(BuildContext context) => RemotePage<List<Data>>(
    revision: widget.revision,
    load: () => widget.api.list('/notifications'),
    builder: (snapshot, retry) => Frame(
      title: 'Updates',
      refresh: () async => retry(),
      children: remoteList(snapshot, retry, (items) {
        final unread = items.where((n) => n['read_at'] == null).toList();
        final visible = unreadOnly ? unread : items;
        return [
          Row(
            children: [
              ChoiceChip(
                selected: !unreadOnly,
                onSelected: (_) => setState(() => unreadOnly = false),
                label: const Text('All updates'),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: ChoiceChip(
                  selected: unreadOnly,
                  onSelected: (_) => setState(() => unreadOnly = true),
                  label: Text('Unread (${unread.length})'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (visible.isEmpty)
            stateCard(
              unreadOnly
                  ? 'You’re all caught up.'
                  : 'You’ll see booking updates here.',
            ),
          for (final item in visible) notification(context, item),
        ];
      }),
    ),
  );
  Widget notification(BuildContext context, Data item) {
    final unread = item['read_at'] == null;
    final message = item['message'] as String;
    final parts = message.split(' · ');
    final isBooking = item['booking_id'] != null;
    final status = parts.length == 2 && isBooking
        ? parts.last.replaceAll(' ', '_')
        : '';
    final (icon, bg, fg) = switch (status) {
      'completed' => (Icons.task_alt_rounded, mint, teal),
      'cancelled' => (
        Icons.event_busy_outlined,
        const Color(0xffffeaec),
        const Color(0xffac3a4e),
      ),
      'assigned' || 'accepted' => (Icons.person_pin_outlined, seafoam, teal),
      'in_progress' => (
        Icons.handyman_outlined,
        const Color(0xfffff0d8),
        const Color(0xff92540c),
      ),
      _ => (Icons.notifications_none_rounded, canvas, muted),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Tiles(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => action(context, () async {
            await read(item);
            if (mounted && isBooking) {
              await widget.open(item['booking_id'] as String);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 15, 5, 15),
            child: Row(
              children: [
                squareIcon(icon, background: bg, color: fg, size: 40),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      strong(
                        status.isEmpty
                            ? item['title'] as String
                            : 'Booking ${status.replaceAll('_', ' ')}',
                        size: 15,
                      ),
                      const SizedBox(height: 5),
                      Text(
                        status.isEmpty ? message : parts.first,
                        style: const TextStyle(
                          color: teal,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "${ist(item['created_at'] as String)} IST",
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (unread)
                  IconButton(
                    tooltip: 'Mark as read',
                    onPressed: () => action(context, () => read(item)),
                    icon: const Icon(
                      Icons.mark_email_read_outlined,
                      color: teal,
                      size: 20,
                    ),
                  )
                else if (isBooking)
                  const Padding(
                    padding: EdgeInsets.only(right: 10),
                    child: Icon(Icons.chevron_right_rounded, color: muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Verification extends StatelessWidget {
  const Verification({
    super.key,
    required this.api,
    required this.revision,
    required this.refresh,
  });
  final OnecareApi api;
  final int revision;
  final VoidCallback refresh;
  @override
  Widget build(BuildContext context) => RemotePage<Data>(
    revision: revision,
    load: () => api.get('/partner/profile'),
    builder: (snapshot, retry) => Frame(
      title: 'Verification',
      subtitle: 'Your business profile and verification status.',
      children: remoteList(
        snapshot,
        retry,
        (item) => [
          Tiles(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: strong(
                        item['business_name'] as String? ?? 'Business profile',
                      ),
                    ),
                    pill(item['status'] as String),
                  ],
                ),
                const SizedBox(height: 15),
                detailLine(
                  item['status'] == 'approved'
                      ? Icons.verified_rounded
                      : Icons.fact_check_outlined,
                  switch (item['status']) {
                    'approved' => 'Verified for service assignments.',
                    'pending' =>
                      'Submit your review PDF while your profile is pending.',
                    'rejected' => 'Check the review note before resubmitting.',
                    _ => 'Add your business name to start verification.',
                  },
                ),
                if (item['note'] case final String note)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(note),
                  ),
                if (item['status'] != 'approved')
                  TextButton(
                    onPressed: () async {
                      if (await fields(
                        context,
                        'Submit business profile',
                        ['Business name'],
                        (values) async {
                          await api.request(
                            '/partner/profile',
                            method: 'POST',
                            body: {'businessName': values.first},
                          );
                        },
                      )) {
                        refresh();
                      }
                    },
                    child: const Text('Submit profile'),
                  ),
                if (item['status'] == 'pending')
                  OutlinedButton.icon(
                    onPressed: () => action(context, () async {
                      final file = await openFile(
                        acceptedTypeGroups: const [
                          XTypeGroup(
                            label: 'PDF',
                            extensions: ['pdf'],
                            uniformTypeIdentifiers: ['com.adobe.pdf'],
                            mimeTypes: ['application/pdf'],
                          ),
                        ],
                      );
                      if (file == null) return;
                      if (await file.length() > 750000) {
                        throw const ApiError(
                          'Choose a PDF smaller than 750 KB.',
                          0,
                        );
                      }
                      await api.request(
                        '/partner/evidence',
                        method: 'POST',
                        body: {
                          'pdfBase64': base64Encode(await file.readAsBytes()),
                        },
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Document submitted.')),
                        );
                      }
                    }),
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('Upload review PDF'),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class Providers extends StatelessWidget {
  const Providers({
    super.key,
    required this.api,
    required this.revision,
    required this.refresh,
  });
  final OnecareApi api;
  final int revision;
  final VoidCallback refresh;
  @override
  Widget build(BuildContext context) => RemotePage<List<Data>>(
    revision: revision,
    load: () => api.list('/admin/partners'),
    builder: (snapshot, retry) => Frame(
      title: 'Providers',
      subtitle: 'Review partner profiles by city.',
      action: TextButton.icon(
        onPressed: () => reviewSignups(context, api, refresh),
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
        label: const Text('Signups'),
      ),
      refresh: () async => retry(),
      children: remoteList(
        snapshot,
        retry,
        (items) => [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Tiles(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: strong(
                            item['business_name'] as String,
                            size: 18,
                          ),
                        ),
                        pill(item['status'] as String),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text('${item['name']}  ·  ${item['city_name']}'),
                    if (item['status'] == 'pending')
                      Wrap(
                        children: [
                          for (final (decision, label) in [
                            ('approved', 'Approve'),
                            ('rejected', 'Reject'),
                          ])
                            TextButton(
                              onPressed: () async {
                                if (await fields(
                                  context,
                                  '$label provider',
                                  ['Review note'],
                                  (values) async {
                                    await api.request(
                                      '/admin/partners/${item['user_id']}',
                                      method: 'PATCH',
                                      body: {
                                        'decision': decision,
                                        'note': values.first,
                                      },
                                    );
                                  },
                                )) {
                                  refresh();
                                }
                              },
                              child: Text(label),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class Overview extends StatelessWidget {
  const Overview({
    super.key,
    required this.api,
    required this.revision,
    required this.signOut,
    required this.open,
  });
  final OnecareApi api;
  final int revision;
  final Future<void> Function() signOut;
  final ValueChanged<int> open;
  @override
  Widget build(BuildContext context) => RemotePage<Data>(
    revision: revision,
    load: () => api.get('/admin/summary'),
    builder: (snapshot, retry) => Frame(
      title: 'Operations',
      subtitle: 'Marketplace activity over the last seven days.',
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Account security',
            icon: const Icon(Icons.shield_outlined),
            onPressed: () => openSecurity(context, api),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => action(context, signOut),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      children: remoteList(snapshot, retry, (data) {
        final activity = (data['activity'] as List).cast<Data>();
        int count(String? status) => activity
            .where((row) => status == null || row['status'] == status)
            .fold(0, (n, row) => n + (row['count'] as int));
        return [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: ocean,
              borderRadius: BorderRadius.circular(23),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TOTAL BOOKINGS',
                  style: TextStyle(
                    color: gold,
                    letterSpacing: 1.4,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                strong('${count(null)}', size: 40, color: Colors.white),
                const SizedBox(height: 8),
                Text(
                  '${count('requested')} awaiting dispatch',
                  style: const TextStyle(color: seafoam),
                ),
                const SizedBox(height: 15),
                if (count(null) > 0)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(5),
                    child: Row(
                      children: [
                        for (final (num, color) in [
                          (count('completed'), const Color(0xff67e3c3)),
                          (count('requested'), gold),
                          (
                            count('assigned') +
                                count('accepted') +
                                count('in_progress'),
                            Colors.white,
                          ),
                          (count('cancelled'), const Color(0xff739299)),
                        ])
                          if (num > 0)
                            Expanded(
                              flex: num,
                              child: Container(height: 8, color: color),
                            ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    for (final (num, label, color) in [
                      (count('completed'), 'Done', const Color(0xff67e3c3)),
                      (count('requested'), 'New', gold),
                      (
                        count('assigned') +
                            count('accepted') +
                            count('in_progress'),
                        'Active',
                        Colors.white,
                      ),
                      (
                        count('cancelled'),
                        'Cancelled',
                        const Color(0xff9cbcc3),
                      ),
                    ])
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: color),
                          const SizedBox(width: 5),
                          Text(
                            '$num $label',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          strong('Operations queue'),
          const SizedBox(height: 12),
          for (final (label, value, icon, tab) in [
            (
              'Pending signups',
              data['pendingSignups'] ?? 0,
              Icons.person_add_alt_1_rounded,
              0,
            ),
            (
              'Booking dispatch',
              count('requested'),
              Icons.calendar_month_rounded,
              1,
            ),
            (
              'Approved providers',
              data['approvedPartners'],
              Icons.verified_user_outlined,
              2,
            ),
            (
              'Open support tickets',
              data['openTickets'],
              Icons.headset_mic_outlined,
              3,
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Tiles(
                padding: EdgeInsets.zero,
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 5,
                  ),
                  leading: squareIcon(
                    icon,
                    background: tab == 1
                        ? const Color(0xfffff0d8)
                        : tab == 3
                        ? const Color(0xffe7eeff)
                        : seafoam,
                    color: tab == 1
                        ? const Color(0xff94550c)
                        : tab == 3
                        ? const Color(0xff3d5da7)
                        : teal,
                  ),
                  title: strong(label, size: 15),
                  onTap: () =>
                      tab == 0 ? reviewSignups(context, api, retry) : open(tab),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      strong('$value', size: 18),
                      const Icon(Icons.chevron_right_rounded, color: muted),
                    ],
                  ),
                ),
              ),
            ),
        ];
      }),
    ),
  );
}

class SupportPage extends StatelessWidget {
  const SupportPage({
    super.key,
    required this.api,
    required this.admin,
    required this.revision,
    required this.refresh,
  });
  final OnecareApi api;
  final bool admin;
  final int revision;
  final VoidCallback refresh;
  @override
  Widget build(BuildContext context) => RemotePage<List<Data>>(
    revision: revision,
    load: () => api.list('/support'),
    builder: (snapshot, retry) => Frame(
      title: 'Support',
      subtitle: admin
          ? 'Review open requests and close resolved cases.'
          : 'Get help with ONECARE.',
      action: admin
          ? null
          : IconButton(
              tooltip: 'Create ticket',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () async {
                if (await fields(
                  context,
                  'New support request',
                  ['Subject', 'Message'],
                  (values) async {
                    await api.request(
                      '/support',
                      method: 'POST',
                      body: {'subject': values[0], 'message': values[1]},
                    );
                  },
                )) {
                  refresh();
                }
              },
            ),
      children: remoteList(
        snapshot,
        retry,
        (items) => [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Tiles(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: strong(item['subject'] as String, size: 17),
                        ),
                        pill(item['status'] as String),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (item['reference'] != null)
                      detailLine(
                        Icons.receipt_long_outlined,
                        item['reference'] as String,
                      ),
                    if (admin && item['opened_by'] != null)
                      detailLine(
                        Icons.person_outline_rounded,
                        item['opened_by'] as String,
                      ),
                    Text(
                      item['message'] as String,
                      style: const TextStyle(color: muted, height: 1.5),
                    ),
                    if (admin && item['status'] == 'open')
                      TextButton(
                        onPressed: () => action(context, () async {
                          await api.request(
                            '/support/${item['id']}/resolve',
                            method: 'PATCH',
                          );
                          refresh();
                        }),
                        child: const Text('Resolve ticket'),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class Account extends StatefulWidget {
  const Account({
    super.key,
    required this.api,
    required this.actor,
    required this.workspace,
    required this.signOut,
  });
  final OnecareApi api;
  final Data actor;
  final Workspace workspace;
  final Future<void> Function() signOut;
  @override
  State<Account> createState() => _AccountState();
}

class _AccountState extends State<Account> {
  int revision = 0;
  void refresh() {
    if (mounted) setState(() => revision++);
  }

  @override
  Widget build(BuildContext context) => Frame(
    title: 'Your account',
    children: [
      _Profile(widget.actor, widget.workspace),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () => showRoadPreview(context, widget.workspace),
        icon: const Icon(Icons.route_outlined),
        label: const Text('Preview visit route'),
      ),
      const SizedBox(height: 16),
      if (widget.workspace == Workspace.customer) ...[
        RemotePage<List<Data>>(
          revision: revision,
          load: () => widget.api.list('/organizations'),
          builder: (snapshot, retry) => Tiles(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    squareIcon(Icons.business_outlined, size: 36),
                    const SizedBox(width: 10),
                    Expanded(child: strong('Business accounts', size: 18)),
                  ],
                ),
                const SizedBox(height: 10),
                ...remoteList(
                  snapshot,
                  retry,
                  (items) => items.isEmpty
                      ? [const Text('Add a business account for GST billing.')]
                      : items
                            .map(
                              (item) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(item['name'] as String),
                                subtitle: Text(item['gstin'] as String),
                              ),
                            )
                            .toList(),
                ),
                TextButton(
                  onPressed: () async {
                    if (await fields(
                      context,
                      'Add business account',
                      ['Business name', 'GSTIN', 'Billing address'],
                      (values) async {
                        await widget.api.request(
                          '/organizations',
                          method: 'POST',
                          body: {
                            'name': values[0],
                            'gstin': values[1],
                            'billingAddress': values[2],
                          },
                        );
                      },
                    )) {
                      refresh();
                    }
                  },
                  child: const Text('Add business'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        RemotePage<(Data, List<Data>)>(
          revision: revision,
          load: () async => (
            await widget.api.get('/subscription'),
            await widget.api.list('/plans'),
          ),
          builder: (snapshot, retry) => Tiles(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    squareIcon(
                      Icons.workspace_premium_outlined,
                      size: 36,
                      color: const Color(0xff995107),
                      background: const Color(0xfffff0d8),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: strong('Membership', size: 18)),
                  ],
                ),
                const SizedBox(height: 6),
                ...remoteList(
                  snapshot,
                  retry,
                  (data) => [
                    if (data.$1['status'] != 'none')
                      Row(
                        children: [
                          Expanded(child: Text(data.$1['name'] as String)),
                          pill(data.$1['status'] as String),
                        ],
                      ),
                    if (data.$1['status'] == 'trial') ...[
                      Text(
                        'Trial ends ${ist(data.$1['ends_at'] as String)} IST',
                      ),
                      TextButton(
                        onPressed: () => action(context, () async {
                          await widget.api.request(
                            '/subscription',
                            method: 'PATCH',
                          );
                          refresh();
                        }),
                        child: const Text('Cancel trial'),
                      ),
                    ],
                    if (data.$1['status'] == 'none')
                      for (final plan in data.$2) ...[
                        Text(plan['description'] as String),
                        TextButton(
                          onPressed: () => action(context, () async {
                            await widget.api.request(
                              '/subscription/${plan['id']}',
                              method: 'POST',
                            );
                            refresh();
                          }),
                          child: const Text('Start free trial'),
                        ),
                      ],
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Tiles(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: squareIcon(Icons.shield_outlined, size: 36),
              title: strong('Account security', size: 15),
              subtitle: const Text(
                'Two-step sign-in and recovery',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right, color: muted),
              onTap: () => openSecurity(context, widget.api),
            ),
            const Divider(height: 1, color: line),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: squareIcon(Icons.headset_mic_outlined, size: 36),
              title: strong('Support', size: 15),
              subtitle: const Text(
                'Questions and help requests',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              trailing: const Icon(Icons.chevron_right, color: muted),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(),
                    body: StatefulBuilder(
                      builder: (context, update) => SupportPage(
                        api: widget.api,
                        admin: false,
                        revision: revision,
                        refresh: () => update(() => revision++),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const Divider(height: 1, color: line),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: squareIcon(
                Icons.logout_rounded,
                size: 36,
                color: const Color(0xffaa3d45),
                background: const Color(0xffffeeee),
              ),
              title: strong(
                'Sign out',
                size: 15,
                color: const Color(0xffaa3d45),
              ),
              onTap: () => action(context, widget.signOut),
            ),
          ],
        ),
      ),
    ],
  );
}
