part of 'app.dart';

void openSecurity(BuildContext context, OnecareApi api) {
  Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => _Security(api: api)),
  );
}

class _Security extends StatefulWidget {
  const _Security({required this.api});
  final OnecareApi api;
  @override
  State<_Security> createState() => _SecurityState();
}

class _SecurityState extends State<_Security> {
  final password = TextEditingController();
  final code = TextEditingController();
  bool busy = false;
  String? secret;
  List<String>? recovery;
  int revision = 0;
  Timer? expiry;

  @override
  void dispose() {
    expiry?.cancel();
    code.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    setState(() => busy = true);
    await action(context, () async {
      final first = secret == null;
      if (first && password.text.isEmpty ||
          !first && code.text.trim().isEmpty) {
        throw const ApiError('Complete the required fields.', 400);
      }
      final result =
          await widget.api.request(
                first ? '/auth/factor/setup' : '/auth/factor/confirm',
                method: 'POST',
                body: {
                  if (first) 'password': password.text,
                  if (code.text.trim().isNotEmpty) 'code': code.text.trim(),
                },
              )
              as Data;
      if (!mounted) return;
      password.clear();
      code.clear();
      expiry?.cancel();
      if (first) {
        secret = result['secret'] as String;
        expiry = Timer(const Duration(minutes: 10), () {
          if (!mounted) return;
          setState(() {
            secret = null;
            code.clear();
            revision++;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Setup expired. Start again with a fresh key.'),
            ),
          );
        });
      } else {
        secret = null;
        recovery = (result['recoveryCodes'] as List).cast<String>();
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Account security')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 530),
          child: RemotePage<Data>(
            revision: revision,
            load: () => widget.api.get('/auth/factor'),
            builder: (snapshot, retry) => ListView(
              padding: const EdgeInsets.all(18),
              children: remoteList(snapshot, retry, (state) {
                final enabled = state['enabled'] == true;
                final needsCode = enabled && state['recovered'] != true;
                return [
                  Container(
                    padding: const EdgeInsets.all(21),
                    decoration: BoxDecoration(
                      gradient: ocean,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          color: gold,
                          size: 30,
                        ),
                        const SizedBox(height: 14),
                        strong(
                          recovery != null
                              ? 'Two-step sign-in is on'
                              : secret != null
                              ? 'Link your authenticator'
                              : 'Two-step sign-in',
                          size: 23,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          recovery != null
                              ? 'Save these one-time recovery codes in a private place. You will only see them once.'
                              : secret != null
                              ? 'In your authenticator, add a time-based account named ONECARE. Enter the setup key within 10 minutes.'
                              : enabled
                              ? 'Enabled  ·  ${state['remaining']} recovery codes left. Link a new app to replace your key and codes.'
                              : 'Protect your account with a free authenticator app. No SMS is required.',
                          style: const TextStyle(
                            color: Colors.white,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (recovery != null) ...[
                    Tiles(
                      child: SelectableText(
                        recovery!.join('\n'),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          height: 2,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('I saved my codes'),
                    ),
                  ] else ...[
                    if (secret == null) ...[
                      TextField(
                        controller: password,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'Current password',
                          prefixIcon: Icon(Icons.lock_outline),
                        ),
                      ),
                      if (needsCode) const SizedBox(height: 15),
                    ] else ...[
                      Tiles(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            strong('Private setup key', size: 16),
                            const SizedBox(height: 8),
                            SelectableText(
                              secret!,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 16,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Time based  ·  6 digits  ·  30 seconds  ·  SHA-1',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (needsCode || secret != null)
                      TextField(
                        controller: code,
                        autocorrect: false,
                        enableSuggestions: false,
                        obscureText: true,
                        keyboardType: secret == null
                            ? TextInputType.text
                            : TextInputType.number,
                        decoration: InputDecoration(
                          labelText: secret == null
                              ? 'Current OTP or recovery code'
                              : 'New 6-digit code',
                          prefixIcon: const Icon(Icons.pin_outlined),
                        ),
                      ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: busy ? null : submit,
                      child: Text(
                        busy
                            ? 'Checking…'
                            : secret != null
                            ? 'Verify and enable'
                            : enabled
                            ? 'Replace authenticator'
                            : 'Set up authenticator',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Confirming a new key signs out your other devices. Never share a setup key or recovery code.',
                      style: TextStyle(color: muted, height: 1.5),
                    ),
                  ],
                ];
              }),
            ),
          ),
        ),
      ),
    ),
  );
}
