import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

part 'customer.dart';
part 'location.dart';
part 'workflows.dart';

Future<Data> currentLocation() async {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw const ApiError(
      'Allow location access in your device settings to use this feature.',
      0,
    );
  }
  final position = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high,
      timeLimit: Duration(seconds: 20),
    ),
  );
  return {'latitude': position.latitude, 'longitude': position.longitude};
}

const ink = Color(0xff222833);
const copper = Color(0xffa1442d);
const muted = Color(0xff645e59);
const canvas = Color(0xfffaf8f4);
const sand = Color(0xfff6e7dd);
const oat = Color(0xfff1ecda);
const line = Color(0xffece5dd);
const night = Color(0xff222226);
const _palette = [sand, oat, Color(0xffffeedf), Color(0xffe7edf4)];

void runOnecare(Workspace workspace) =>
    runApp(OnecareApp(workspace: workspace));

class OnecareApp extends StatelessWidget {
  const OnecareApp({super.key, required this.workspace, this.api});

  final Workspace workspace;
  final OnecareApi? api;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ONECARE ${workspace.label}',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: canvas,
      colorScheme: ColorScheme.fromSeed(
        seedColor: copper,
        surface: Colors.white,
      ),
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: ink,
        displayColor: ink,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: sand,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(17),
          borderSide: const BorderSide(color: line),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 15,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: copper,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    ),
    home: _Shell(workspace: workspace, api: api),
  );
}

Text strong(String value, {double size = 20, Color color = ink}) => Text(
  value,
  style: TextStyle(
    fontSize: size,
    color: color,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
    height: 1.12,
  ),
);

String inr(num paise) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: paise % 100 == 0 ? 0 : 2,
).format(paise / 100);
String ist(String raw) => DateFormat('d MMM, h:mm a').format(
  DateTime.parse(raw).toUtc().add(const Duration(hours: 5, minutes: 30)),
);
String titleCase(String status) => status
    .split('_')
    .map((word) => word[0].toUpperCase() + word.substring(1))
    .join(' ');

class Tiles extends StatelessWidget {
  const Tiles({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(21),
      border: Border.all(color: line),
    ),
    child: child,
  );
}

Widget squareIcon(
  IconData icon, {
  Color color = copper,
  Color background = sand,
  double size = 43,
}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    color: background,
    borderRadius: BorderRadius.circular(14),
  ),
  child: Icon(icon, color: color, size: size * 0.55),
);

Widget pill(String status) {
  final good = [
    'completed',
    'approved',
    'trial',
    'paid',
    'resolved',
  ].contains(status);
  final warm = ['requested', 'pending', 'open'].contains(status);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: good
          ? oat
          : warm
          ? const Color(0xffffefd8)
          : sand,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      titleCase(status),
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 11,
        color: good
            ? const Color(0xff4d5f3d)
            : warm
            ? const Color(0xff875017)
            : night,
      ),
    ),
  );
}

IconData serviceIcon(String code) => switch (code) {
  'ac' => Icons.ac_unit_rounded,
  'bolt' => Icons.bolt_rounded,
  'water' || 'drop' => Icons.water_drop_outlined,
  'sparkles' => Icons.auto_awesome_rounded,
  'tools' => Icons.handyman_outlined,
  'bug' => Icons.bug_report_outlined,
  'paint' => Icons.format_paint_outlined,
  'truck' => Icons.local_shipping_outlined,
  'laundry' => Icons.local_laundry_service_outlined,
  'car' => Icons.directions_car_outlined,
  'leaf' => Icons.spa_outlined,
  'wifi' => Icons.wifi_rounded,
  'office' => Icons.apartment_rounded,
  'care' => Icons.favorite_border_rounded,
  _ => Icons.build_circle_outlined,
};

class _Shell extends StatefulWidget {
  const _Shell({required this.workspace, this.api});
  final Workspace workspace;
  final OnecareApi? api;
  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late final OnecareApi api = widget.api ?? OnecareApi();
  Data? user;
  StreamSubscription<Data>? events;
  Timer? reloadTimer;
  int selected = 0;
  int revision = 0;
  Workspace get workspace => widget.workspace;

  void refresh() {
    if (mounted) setState(() => revision++);
  }

  void loggedIn(Data actor) {
    setState(() {
      user = actor;
      selected = 0;
      revision++;
    });
    events?.cancel();
    events = api.events().listen((_) {
      reloadTimer?.cancel();
      reloadTimer = Timer(const Duration(milliseconds: 300), refresh);
    });
  }

  Future<bool> signIn() async {
    final actor = await Navigator.of(context).push<Data>(
      MaterialPageRoute(
        builder: (_) => SignIn(api: api, workspace: workspace),
      ),
    );
    if (actor == null || !mounted) return false;
    loggedIn(actor);
    return true;
  }

  Future<void> signOut() async {
    await api.request('/auth/logout', method: 'POST');
    api.token = null;
    await events?.cancel();
    if (mounted) {
      setState(() {
        user = null;
        selected = 0;
      });
    }
  }

  @override
  void dispose() {
    reloadTimer?.cancel();
    api.token = null;
    events?.cancel();
    if (widget.api == null) api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (user == null && workspace != Workspace.customer) {
      return SignIn(api: api, workspace: workspace, onSignIn: loggedIn);
    }
    final entries = switch (workspace) {
      Workspace.customer => [
        (Icons.grid_view_rounded, 'Discover'),
        (Icons.event_note_rounded, 'Bookings'),
        (Icons.notifications_none_rounded, 'Updates'),
        (Icons.person_outline_rounded, 'Account'),
      ],
      Workspace.partner => [
        (Icons.work_outline_rounded, 'Jobs'),
        (Icons.verified_user_outlined, 'Verification'),
        (Icons.notifications_none_rounded, 'Updates'),
        (Icons.person_outline_rounded, 'Account'),
      ],
      Workspace.employee => [
        (Icons.route_outlined, 'Field jobs'),
        (Icons.notifications_none_rounded, 'Updates'),
        (Icons.person_outline_rounded, 'Account'),
      ],
      Workspace.admin => [
        (Icons.space_dashboard_outlined, 'Overview'),
        (Icons.calendar_month_outlined, 'Dispatch'),
        (Icons.fact_check_outlined, 'Providers'),
        (Icons.headset_mic_outlined, 'Support'),
      ],
    };
    final page = entries[selected].$2;
    final body = switch (page) {
      'Discover' => Discover(
        api: api,
        actor: user,
        signIn: signIn,
        booked: () {
          setState(() => selected = 1);
          refresh();
        },
      ),
      'Bookings' || 'Jobs' || 'Field jobs' || 'Dispatch' => BookingList(
        api: api,
        actor: user!,
        workspace: workspace,
        revision: revision,
        refresh: refresh,
      ),
      'Updates' => Updates(api: api, revision: revision, refresh: refresh),
      'Overview' => Overview(api: api, revision: revision, signOut: signOut),
      'Providers' => Providers(api: api, revision: revision, refresh: refresh),
      'Verification' => Verification(
        api: api,
        revision: revision,
        refresh: refresh,
      ),
      'Support' => SupportPage(
        api: api,
        admin: true,
        revision: revision,
        refresh: refresh,
      ),
      _ => Account(
        api: api,
        actor: user!,
        workspace: workspace,
        signOut: signOut,
      ),
    };
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: body,
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        height: 70,
        selectedIndex: selected,
        onDestinationSelected: (value) {
          if (user == null && value != 0) {
            unawaited(signIn());
            return;
          }
          setState(() => selected = value);
        },
        destinations: entries
            .map(
              (entry) =>
                  NavigationDestination(icon: Icon(entry.$1), label: entry.$2),
            )
            .toList(),
      ),
    );
  }
}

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
  final password = TextEditingController();
  final name = TextEditingController();
  final phone = TextEditingController();
  bool loading = false, signingUp = false, visible = false;
  String? error;

  @override
  void dispose() {
    for (final field in [email, password, name, phone]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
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
          : await widget.api.login(email.text, password.text, widget.workspace);
      if (!mounted) return;
      final onSignIn = widget.onSignIn;
      if (onSignIn != null) {
        onSignIn(user);
      } else {
        Navigator.of(context).pop(user);
      }
    } catch (value) {
      if (mounted) setState(() => error = value.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.onSignIn == null ? AppBar() : null,
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
            children: [
              const Brand(),
              const SizedBox(height: 23),
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(26),
                  color: night,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    squareIcon(
                      switch (widget.workspace) {
                        Workspace.customer => Icons.home_outlined,
                        Workspace.partner => Icons.handyman_outlined,
                        Workspace.employee => Icons.route_outlined,
                        Workspace.admin => Icons.space_dashboard_outlined,
                      },
                      color: Colors.white,
                      background: const Color(0xff4e3c39),
                    ),
                    const SizedBox(height: 15),
                    strong(
                      widget.workspace == Workspace.customer
                          ? 'Home starts here.'
                          : '${widget.workspace.label} workspace',
                      size: 30,
                      color: Colors.white,
                    ),
                    const SizedBox(height: 8),
                    Text(switch (widget.workspace) {
                      Workspace.customer =>
                        'Book essential services for your home or workplace.',
                      Workspace.partner => 'Manage your jobs and verification.',
                      Workspace.employee =>
                        'See your assignments and update field progress.',
                      Workspace.admin =>
                        'Manage dispatch, providers and support.',
                    }, style: const TextStyle(color: Color(0xffeadbd3))),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              strong(signingUp ? 'Create your account' : 'Sign in', size: 26),
              const SizedBox(height: 13),
              Form(
                key: form,
                child: Column(
                  children: [
                    if (signingUp) ...[
                      input(name, 'Full name'),
                      const SizedBox(height: 10),
                      input(
                        phone,
                        'Indian mobile number',
                        keyboard: TextInputType.phone,
                      ),
                      const SizedBox(height: 10),
                    ],
                    input(
                      email,
                      'Email address',
                      keyboard: TextInputType.emailAddress,
                      key: const Key('email'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      key: const Key('password'),
                      controller: password,
                      obscureText: !visible,
                      decoration: InputDecoration(
                        labelText: 'Password',
                        suffixIcon: IconButton(
                          tooltip: visible ? 'Hide password' : 'Show password',
                          onPressed: () => setState(() => visible = !visible),
                          icon: Icon(
                            visible ? Icons.visibility_off : Icons.visibility,
                          ),
                        ),
                      ),
                      validator: (value) => (value ?? '').length < 12
                          ? 'Enter at least 12 characters'
                          : null,
                    ),
                  ],
                ),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: const TextStyle(color: Colors.red),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('submit-auth'),
                onPressed: loading ? null : submit,
                child: Text(
                  loading
                      ? 'Connecting…'
                      : signingUp
                      ? 'Create account'
                      : 'Sign in',
                ),
              ),
              if (widget.workspace == Workspace.customer)
                TextButton(
                  onPressed: loading
                      ? null
                      : () => setState(() {
                          signingUp = !signingUp;
                          error = null;
                        }),
                  child: Text(
                    signingUp
                        ? 'Already have an account? Sign in'
                        : 'New to ONECARE? Create an account',
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget input(
  TextEditingController controller,
  String label, {
  Key? key,
  TextInputType? keyboard,
  int lines = 1,
}) => TextFormField(
  key: key,
  controller: controller,
  keyboardType: keyboard,
  maxLines: lines,
  decoration: InputDecoration(labelText: label),
  validator: (value) =>
      (value ?? '').trim().isEmpty ? 'Enter ${label.toLowerCase()}' : null,
);

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      squareIcon(
        Icons.grid_view_rounded,
        color: Colors.white,
        background: copper,
        size: 38,
      ),
      const SizedBox(width: 9),
      strong('ONECARE', size: 19),
    ],
  );
}

class Frame extends StatelessWidget {
  const Frame({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    required this.children,
    this.refresh,
  });
  final String title;
  final String? subtitle;
  final Widget? action;
  final List<Widget> children;
  final Future<void> Function()? refresh;
  @override
  Widget build(BuildContext context) {
    final scroll = ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Row(children: [const Brand(), const Spacer(), ?action]),
        const SizedBox(height: 25),
        strong(title, size: 32),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(subtitle!, style: const TextStyle(color: muted)),
          ),
        const SizedBox(height: 19),
        ...children,
      ],
    );
    return refresh == null
        ? scroll
        : RefreshIndicator(onRefresh: refresh!, child: scroll);
  }
}

Widget stateCard(String text, {VoidCallback? retry}) => Tiles(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(text, style: const TextStyle(color: muted)),
      if (retry != null)
        TextButton(onPressed: retry, child: const Text('Try again')),
    ],
  ),
);

Future<void> action(BuildContext context, Future<void> Function() work) async {
  try {
    await work();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }
}

class RemotePage<T> extends StatefulWidget {
  const RemotePage({
    super.key,
    required this.load,
    required this.builder,
    required this.revision,
  });
  final Future<T> Function() load;
  final Widget Function(AsyncSnapshot<T>, VoidCallback) builder;
  final int revision;
  @override
  State<RemotePage<T>> createState() => _RemotePageState<T>();
}

class _RemotePageState<T> extends State<RemotePage<T>> {
  late Future<T> data = widget.load();
  void reload() => setState(() => data = widget.load());
  @override
  void didUpdateWidget(covariant RemotePage<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: data,
    builder: (_, snapshot) => widget.builder(snapshot, reload),
  );
}

List<Widget> remoteList<T>(
  AsyncSnapshot<T> snapshot,
  VoidCallback retry,
  List<Widget> Function(T) content,
) {
  if (snapshot.hasError) {
    return [stateCard(snapshot.error.toString(), retry: retry)];
  }
  if (!snapshot.hasData) return [const LinearProgressIndicator()];
  final widgets = content(snapshot.data as T);
  return widgets.isEmpty ? [stateCard('Nothing here yet.')] : widgets;
}
