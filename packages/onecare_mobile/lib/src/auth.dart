part of 'app.dart';

class SignIn extends StatefulWidget {
  const SignIn({
    super.key,
    required this.api,
    required this.workspace,
    this.onSignIn,
  });
  final OnecareApi api;
  final Workspace workspace;
  final ValueChanged<Data>? onSignIn;

  @override
  State<SignIn> createState() => _SignInState();
}

class _SignInState extends State<SignIn> {
  final form = GlobalKey<FormState>();
  final email = TextEditingController();
  final otp = TextEditingController();
  bool challenge = false;
  final password = TextEditingController();
  final name = TextEditingController();
  final phone = TextEditingController();
  bool loading = false, signingUp = false, visible = false;
  String? error;

  @override
  void dispose() {
    for (final field in [email, password, name, phone, otp]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (loading || !form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final user = signingUp
          ? await widget.api.register({
              'name': name.text.trim(),
              'email': email.text.trim(),
              'phone': phone.text,
              'password': password.text,
            })
          : challenge
          ? await widget.api.loginWithCode(
              email.text,
              password.text,
              widget.workspace,
              otp.text,
            )
          : await widget.api.login(email.text, password.text, widget.workspace);
      if (!mounted) return;
      final onSignIn = widget.onSignIn;
      if (onSignIn != null) {
        onSignIn(user);
      } else {
        Navigator.of(context).pop(user);
      }
    } catch (value) {
      if (mounted) {
        setState(() {
          if (value is ApiError && value.status == 428) {
            challenge = true;
          } else {
            error = value.toString();
          }
          otp.clear();
        });
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget field(
    String key,
    String label,
    String hint,
    IconData icon,
    TextEditingController controller,
    String autofill,
    String? Function(String value) validator, {
    TextInputType? keyboard,
  }) {
    final secret = controller == password;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 7),
          TextFormField(
            key: Key(key),
            controller: controller,
            autofillHints: [autofill],
            enabled: !loading,
            autocorrect: false,
            enableSuggestions: !secret,
            keyboardType: keyboard,
            obscureText: secret && !visible,
            textInputAction: secret
                ? TextInputAction.done
                : TextInputAction.next,
            onFieldSubmitted: secret ? (_) => submit() : null,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: Icon(icon, size: 20),
              suffixIcon: secret
                  ? IconButton(
                      tooltip: visible ? 'Hide password' : 'Show password',
                      onPressed: () => setState(() => visible = !visible),
                      icon: Icon(
                        visible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        size: 21,
                      ),
                    )
                  : null,
            ),
            validator: (value) => validator((value ?? '')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customer = widget.workspace == Workspace.customer;
    final (icon, description) = switch (widget.workspace) {
      Workspace.customer => (
        Icons.home_rounded,
        signingUp
            ? 'Book and track services for home or work.'
            : 'Sign in to book services and track your visits.',
      ),
      Workspace.partner => (
        Icons.handyman_rounded,
        'Manage your jobs and business verification.',
      ),
      Workspace.employee => (
        Icons.route_rounded,
        'See your field visits and update each job.',
      ),
      Workspace.admin => (
        Icons.space_dashboard_rounded,
        'Manage dispatch, providers and support.',
      ),
    };
    final compact =
        signingUp ||
        MediaQuery.sizeOf(context).height < 650 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    final wide = MediaQuery.sizeOf(context).width > 480;
    final tall = !wide && !compact && MediaQuery.sizeOf(context).height > 760;
    return Scaffold(
      backgroundColor: wide ? canvas : Colors.white,
      body: SafeArea(
        child: Align(
          alignment: wide ? Alignment.center : Alignment.topCenter,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.symmetric(vertical: wide ? 20 : 0),
            child: Container(
              width: 480,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(wide ? 28 : 0),
                boxShadow: wide
                    ? const [
                        BoxShadow(
                          color: Color(0x19002937),
                          blurRadius: 38,
                          offset: Offset(0, 16),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: const BoxDecoration(gradient: ocean),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        for (final left in [true, false])
                          Positioned(
                            left: left ? -120 : null,
                            right: left ? null : -120,
                            top: left ? 40 : -140,
                            child: Container(
                              width: 260,
                              height: 260,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0x0700ede2),
                                border: Border.all(
                                  color: const Color(0x3300e3d8),
                                ),
                              ),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.only(
                            top: compact
                                ? 12
                                : tall
                                ? 38
                                : 20,
                            bottom: compact
                                ? 28
                                : tall
                                ? 56
                                : 42,
                          ),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                compact ? 18 : 34,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x45001826),
                                  blurRadius: 22,
                                  offset: Offset(0, 7),
                                ),
                              ],
                            ),
                            child: Logo(
                              size: compact
                                  ? 80
                                  : tall
                                  ? 168
                                  : 146,
                            ),
                          ),
                        ),
                        if (widget.onSignIn == null)
                          Positioned(
                            left: 12,
                            top: 10,
                            child: IconButton(
                              onPressed: loading
                                  ? null
                                  : () => Navigator.maybePop(context),
                              tooltip: 'Back',
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white12,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(
                                Icons.arrow_back_rounded,
                                size: 21,
                              ),
                            ),
                          ),
                        const Positioned(
                          left: 0,
                          right: 0,
                          bottom: -1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(28),
                              ),
                            ),
                            child: SizedBox(height: 22),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(24, tall ? 16 : 4, 24, 21),
                    child: AutofillGroup(
                      child: Form(
                        key: form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Icon(icon, color: teal, size: 16),
                                const SizedBox(width: 6),
                                Text(
                                  widget.workspace.label.toUpperCase(),
                                  style: const TextStyle(
                                    color: teal,
                                    fontSize: 11,
                                    letterSpacing: 1.6,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            strong(
                              signingUp
                                  ? 'Create your account'
                                  : customer
                                  ? 'Welcome back'
                                  : 'Sign in',
                              size: 29,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              description,
                              style: const TextStyle(
                                color: muted,
                                height: 1.45,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (signingUp) ...[
                              field(
                                'full-name',
                                'Full name',
                                'Your full name',
                                Icons.person_outline_rounded,
                                name,
                                AutofillHints.name,
                                (s) =>
                                    s.trim().length < 2 || s.trim().length > 100
                                    ? 'Enter your full name'
                                    : null,
                                keyboard: TextInputType.name,
                              ),
                              field(
                                'phone',
                                'Mobile number',
                                '10-digit Indian mobile number',
                                Icons.phone_outlined,
                                phone,
                                AutofillHints.telephoneNumber,
                                (s) =>
                                    RegExp(r'^(\+91)?[6-9]\d{9}$').hasMatch(
                                      s.replaceAll(RegExp(r'[\s-]'), ''),
                                    )
                                    ? null
                                    : 'Enter a valid Indian mobile number',
                                keyboard: TextInputType.phone,
                              ),
                            ],
                            field(
                              'email',
                              'Email address',
                              'you@example.com',
                              Icons.alternate_email_rounded,
                              email,
                              AutofillHints.username,
                              (s) =>
                                  RegExp(
                                    r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                                  ).hasMatch(s.trim())
                                  ? null
                                  : 'Enter a valid email address',
                              keyboard: TextInputType.emailAddress,
                            ),
                            field(
                              'password',
                              'Password',
                              signingUp
                                  ? 'At least 12 characters'
                                  : 'Enter your password',
                              Icons.lock_outline_rounded,
                              password,
                              signingUp
                                  ? AutofillHints.newPassword
                                  : AutofillHints.password,
                              (s) => s.length < 12 || s.length > 128
                                  ? 'Use 12 to 128 characters'
                                  : null,
                            ),
                            if (challenge) ...[
                              const SizedBox(height: 16),
                              TextFormField(
                                key: const Key('auth-code'),
                                controller: otp,
                                autofocus: true,
                                textInputAction: TextInputAction.done,
                                autocorrect: false,
                                enableSuggestions: false,
                                obscureText: true,
                                autofillHints: const [
                                  AutofillHints.oneTimeCode,
                                ],
                                onFieldSubmitted: (_) => submit(),
                                validator: (v) => (v ?? '').trim().isEmpty
                                    ? 'Enter a code'
                                    : null,
                                decoration: const InputDecoration(
                                  labelText: 'Authenticator or recovery code',
                                  prefixIcon: Icon(Icons.shield_outlined),
                                  helperText:
                                      'Use a fresh 6-digit code or a saved recovery code.',
                                  helperMaxLines: 2,
                                ),
                              ),
                            ],
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    error!,
                                    style: TextStyle(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.error,
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 22),
                            FilledButton(
                              key: const Key('submit-auth'),
                              onPressed: loading ? null : submit,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      loading
                                          ? 'Connecting…'
                                          : signingUp
                                          ? 'Create account'
                                          : 'Sign in',
                                      style: const TextStyle(fontSize: 16),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  if (!loading)
                                    const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 20,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (customer)
                              Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    signingUp
                                        ? 'Already have an account?'
                                        : 'New to ONECARE?',
                                    style: const TextStyle(
                                      color: muted,
                                      fontSize: 13,
                                    ),
                                  ),
                                  TextButton(
                                    key: const Key('toggle-auth'),
                                    onPressed: loading
                                        ? null
                                        : () {
                                            form.currentState?.reset();
                                            password.clear();
                                            challenge = false;
                                            otp.clear();
                                            setState(() {
                                              signingUp = !signingUp;
                                              visible = false;
                                              error = null;
                                            });
                                          },
                                    child: Text(
                                      signingUp ? 'Sign in' : 'Create account',
                                    ),
                                  ),
                                ],
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.only(top: 6),
                                child: Text(
                                  'Use your assigned ONECARE account.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12, color: muted),
                                ),
                              ),
                            if (!signingUp && !challenge)
                              TextButton.icon(
                                key: const Key('preview-route'),
                                onPressed: () =>
                                    showRoadPreview(context, widget.workspace),
                                icon: const Icon(Icons.route_rounded, size: 19),
                                label: const Text('Preview visit route'),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
