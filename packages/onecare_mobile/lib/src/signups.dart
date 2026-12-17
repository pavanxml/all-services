part of 'app.dart';

Future<void> reviewSignups(
  BuildContext context,
  OnecareApi api,
  VoidCallback refresh,
) async {
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => WorkspaceScope(
        workspace: Workspace.admin,
        child: _SignupQueue(api: api),
      ),
    ),
  );
  if (context.mounted) refresh();
}

class _SignupQueue extends StatefulWidget {
  const _SignupQueue({required this.api});
  final OnecareApi api;

  @override
  State<_SignupQueue> createState() => _SignupQueueState();
}

class _SignupQueueState extends State<_SignupQueue> {
  bool busy = false;
  int revision = 0;

  Future<void> decide(Data item, bool approve) async {
    if (busy) return;
    final verb = approve ? 'Approve' : 'Decline';
    final partner = item['role'] == 'partner';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('$verb this signup?'),
        content: Text(
          "${item['name']} · ${item['city_name']}\n${item['email']}\n\n"
          "${!approve
              ? 'This decision is final. The applicant will be unable to sign in.'
              : partner
              ? 'This allows sign-in. The business still needs separate verification before receiving jobs.'
              : 'This allows employee sign-in and eligibility for jobs in this city.'}",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm-signup'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(verb),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => busy = true);
    await action(context, () async {
      await widget.api.request(
        '/admin/signups/${item['id']}',
        method: 'PATCH',
        body: {'decision': approve ? 'approved' : 'rejected'},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approve ? 'Account approved' : 'Application declined',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    });
    if (mounted) {
      setState(() {
        busy = false;
        revision++;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Signup reviews'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: busy ? null : () => setState(() => revision++),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: RemotePage<List<Data>>(
            revision: revision,
            load: () => widget.api.list('/admin/signups'),
            builder: (snapshot, retry) => Frame(
              title: 'Pending signups',
              subtitle:
                  'Check the applicant’s identity and city before granting access. Contact details are self-reported.',
              refresh: () async => retry(),
              children: snapshot.connectionState == ConnectionState.waiting
                  ? [const LinearProgressIndicator()]
                  : remoteList(
                      snapshot,
                      retry,
                      (items) => [
                        if (items.isEmpty)
                          stateCard(
                            'All caught up. No signups are waiting for review.',
                          ),
                        if (items.length == 100)
                          const Text(
                            'Showing the oldest 100 applications. Review these to see more.',
                          ),
                        for (final item in items)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 14),
                            child: Tiles(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      squareIcon(
                                        item['role'] == 'partner'
                                            ? Icons.handyman_rounded
                                            : Icons.badge_outlined,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item['role'] == 'partner'
                                                  ? 'SERVICE PARTNER'
                                                  : 'EMPLOYEE',
                                              style: const TextStyle(
                                                color: teal,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 11,
                                                letterSpacing: 1.1,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            strong(
                                              item['name'] as String,
                                              size: 18,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 26),
                                  for (final (icon, value) in [
                                    (
                                      Icons.location_on_outlined,
                                      item['city_name'] as String,
                                    ),
                                    (
                                      Icons.alternate_email_rounded,
                                      item['email'] as String,
                                    ),
                                    (
                                      Icons.phone_outlined,
                                      item['phone'] as String,
                                    ),
                                    (
                                      Icons.schedule_rounded,
                                      '${ist(item['created_at'] as String)} IST',
                                    ),
                                  ])
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        children: [
                                          Icon(icon, size: 17, color: muted),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              value,
                                              style: const TextStyle(
                                                fontSize: 14,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton(
                                          onPressed: busy
                                              ? null
                                              : () => decide(item, false),
                                          child: const Text('Decline'),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: FilledButton(
                                          onPressed: busy
                                              ? null
                                              : () => decide(item, true),
                                          child: const Text('Approve'),
                                        ),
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
          ),
        ),
      ),
    ),
  );
}
