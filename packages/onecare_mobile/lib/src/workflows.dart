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
    required this.workspace,
    required this.revision,
    required this.refresh,
  });
  final OnecareApi api;
  final Data actor;
  final Workspace workspace;
  final int revision;
  final VoidCallback refresh;
  @override
  State<BookingList> createState() => _BookingListState();
}

class _BookingListState extends State<BookingList> {
  int page = 1;
  @override
  Widget build(BuildContext context) => RemotePage<Data>(
    load: () => widget.api.get('/bookings?page=$page'),
    revision: widget.revision + page,
    builder: (snapshot, retry) => Frame(
      title: switch (widget.workspace) {
        Workspace.customer => 'Your bookings',
        Workspace.partner => 'Your jobs',
        Workspace.employee => 'Field assignments',
        Workspace.admin => 'Booking dispatch',
      },
      subtitle: switch (widget.workspace) {
        Workspace.customer => 'Appointments, payments and service updates.',
        Workspace.partner => 'Accept assignments and keep customers updated.',
        Workspace.employee => 'Review appointments and open directions.',
        Workspace.admin =>
          'Assign requests and monitor progress across cities.',
      },
      action:
          (widget.workspace == Workspace.partner ||
              widget.workspace == Workspace.employee)
          ? PopupMenuButton<String>(
              tooltip: 'Dispatch location',
              icon: const Icon(Icons.my_location_rounded),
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
          if (items.isEmpty) stateCard('No bookings to display.'),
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
                          child: Text(
                            item['reference'] as String,
                            style: const TextStyle(
                              color: muted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        pill(item['status'] as String),
                      ],
                    ),
                    const SizedBox(height: 8),
                    strong(item['service_name'] as String, size: 19),
                    const SizedBox(height: 6),
                    Text(
                      '${item['city_name']}  ·  ${ist(item['scheduled_at'] as String)} IST',
                      style: const TextStyle(color: muted),
                    ),
                    if (widget.workspace == Workspace.admin)
                      Text(
                        '${item['customer_name']}  ·  ${item['assigned_name'] ?? 'Unassigned'}',
                      ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Expanded(
                          child: strong(
                            inr(item['total_paise'] as int),
                            size: 16,
                          ),
                        ),
                        TextButton(
                          onPressed: () async {
                            await Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => BookingDetail(
                                  api: widget.api,
                                  workspace: widget.workspace,
                                  actor: widget.actor,
                                  bookingId: item['id'] as String,
                                ),
                              ),
                            );
                            widget.refresh();
                          },
                          child: const Text('View booking  →'),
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

class BookingDetail extends StatefulWidget {
  const BookingDetail({
    super.key,
    required this.api,
    required this.workspace,
    required this.actor,
    required this.bookingId,
  });
  final OnecareApi api;
  final Workspace workspace;
  final Data actor;
  final String bookingId;
  @override
  State<BookingDetail> createState() => _BookingDetailState();
}

class _BookingDetailState extends State<BookingDetail> {
  String get root => '/bookings/${widget.bookingId}';
  bool working = false;
  int revision = 0;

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
    appBar: AppBar(title: const Text('Booking details')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 630),
        child: RemotePage<Data>(
          revision: revision,
          load: () => widget.api.get(root),
          builder: (snapshot, retry) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            children: remoteList(snapshot, retry, (item) {
              final status = item['status'] as String;
              final customer = widget.workspace == Workspace.customer;
              final admin = widget.workspace == Workspace.admin;
              final owner = item['customer_id'] == widget.actor['id'];
              final next = {
                'assigned': ('accepted', 'Accept job'),
                'accepted': ('in_progress', 'Start service'),
                'in_progress': ('completed', 'Complete service'),
              }[status];
              return [
                Tiles(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: strong(
                              item['reference'] as String,
                              size: 16,
                            ),
                          ),
                          pill(status),
                        ],
                      ),
                      const SizedBox(height: 12),
                      strong(item['service_name'] as String, size: 26),
                      const SizedBox(height: 8),
                      Text(
                        '${ist(item['scheduled_at'] as String)} IST  ·  ${item['city_name']}',
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${item['address']}, ${item['pin']}',
                        style: const TextStyle(color: muted),
                      ),
                      if ((item['notes'] as String?)?.isNotEmpty == true)
                        Text(item['notes'] as String),
                      const SizedBox(height: 14),
                      strong(inr(item['total_paise'] as int), size: 23),
                      const Text('Includes GST'),
                      const SizedBox(height: 9),
                      Text(
                        item['assigned_name'] == null
                            ? 'Awaiting assignment'
                            : 'Assigned to ${item['assigned_name']}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: working
                      ? null
                      : () => run(() async {
                          final map = await widget.api.get('$root/map');
                          if (!await launchUrl(
                            Uri.parse(map['url'] as String),
                            mode: LaunchMode.externalApplication,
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
                if (admin && status == 'requested')
                  FilledButton(
                    onPressed: working ? null : () => run(() => dispatch(item)),
                    child: const Text('Assign booking'),
                  ),
                if (!admin && !customer && next != null)
                  FilledButton(
                    onPressed: working
                        ? null
                        : () => run(() async {
                            await widget.api.transition(item, next.$1);
                          }),
                    child: Text(next.$2),
                  ),
                if ((admin || (customer && owner)) &&
                    ['requested', 'assigned', 'accepted'].contains(status))
                  TextButton(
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
                    child: const Text('Cancel booking'),
                  ),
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
                            if (result['checkoutUrl'] case final String url) {
                              await launchUrl(
                                Uri.parse(url),
                                mode: LaunchMode.externalApplication,
                              );
                            }
                          }),
                    child: const Text('Sandbox checkout'),
                  ),
                if ((customer || admin) && item['payment_status'] == 'paid')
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
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Close'),
                                  ),
                                ],
                              ),
                            );
                          }),
                    child: const Text('View invoice preview'),
                  ),
                TextButton(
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
                  child: const Text('Get help'),
                ),
              ];
            }),
          ),
        ),
      ),
    ),
  );
}

class Updates extends StatelessWidget {
  const Updates({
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
    load: () => api.list('/notifications'),
    builder: (snapshot, retry) => Frame(
      title: 'Updates',
      subtitle: 'Booking and account activity.',
      refresh: () async => retry(),
      children: remoteList(
        snapshot,
        retry,
        (items) => [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Tiles(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: squareIcon(Icons.notifications_none_rounded),
                  title: strong(item['title'] as String, size: 16),
                  subtitle: Text(item['message'] as String),
                  trailing: item['read_at'] == null
                      ? IconButton(
                          tooltip: 'Mark as read',
                          icon: const Icon(Icons.done),
                          onPressed: () => action(context, () async {
                            await api.request(
                              '/notifications/${item['id']}/read',
                              method: 'PATCH',
                            );
                            refresh();
                          }),
                        )
                      : null,
                ),
              ),
            ),
        ],
      ),
    ),
  );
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
      subtitle: 'Submit your business details for review.',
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
  });
  final OnecareApi api;
  final int revision;
  final Future<void> Function() signOut;
  @override
  Widget build(BuildContext context) => RemotePage<Data>(
    revision: revision,
    load: () => api.get('/admin/summary'),
    builder: (snapshot, retry) => Frame(
      title: 'Operations',
      subtitle: 'Marketplace activity over the last seven days.',
      action: IconButton(
        tooltip: 'Sign out',
        onPressed: () => action(context, signOut),
        icon: const Icon(Icons.logout),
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
              color: night,
              borderRadius: BorderRadius.circular(23),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'BOOKINGS THIS WEEK',
                  style: TextStyle(
                    color: Color(0xffc5e4db),
                    letterSpacing: 1.3,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 6),
                strong('${count(null)}', size: 44, color: Colors.white),
                const SizedBox(height: 6),
                Text(
                  '${count('requested')} awaiting dispatch',
                  style: const TextStyle(color: Color(0xffc5ffeb)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final (label, value, icon) in [
            ('Completed services', count('completed'), Icons.task_alt),
            (
              'Approved providers',
              data['approvedPartners'],
              Icons.verified_user_outlined,
            ),
            (
              'Open support tickets',
              data['openTickets'],
              Icons.headset_mic_outlined,
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Tiles(
                child: Row(
                  children: [
                    squareIcon(icon),
                    const SizedBox(width: 12),
                    Expanded(child: Text(label)),
                    strong('$value'),
                  ],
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
                    Text(item['message'] as String),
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
    subtitle: widget.actor['email'] as String,
    children: [
      Tiles(
        child: Row(
          children: [
            squareIcon(Icons.person_outline),
            const SizedBox(width: 12),
            Expanded(child: strong(widget.actor['name'] as String, size: 19)),
            Text(widget.workspace.label),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (widget.workspace == Workspace.customer) ...[
        RemotePage<List<Data>>(
          revision: revision,
          load: () => widget.api.list('/organizations'),
          builder: (snapshot, retry) => Tiles(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                strong('Business accounts'),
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
                strong('Membership'),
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
      OutlinedButton.icon(
        onPressed: () => Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(),
              body: SupportPage(
                api: widget.api,
                admin: false,
                revision: revision,
                refresh: refresh,
              ),
            ),
          ),
        ),
        icon: const Icon(Icons.headset_mic_outlined),
        label: const Text('Support'),
      ),
      TextButton.icon(
        onPressed: () => action(context, widget.signOut),
        icon: const Icon(Icons.logout),
        label: const Text('Sign out'),
      ),
    ],
  );
}
