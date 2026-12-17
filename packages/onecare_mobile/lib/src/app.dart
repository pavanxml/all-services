import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';

part 'customer.dart';
part 'market.dart';
part 'auth.dart';
part 'signups.dart';
part 'design.dart';
part 'location.dart';
part 'visit.dart';
part 'security.dart';
part 'tracking.dart';
part 'road.dart';
part 'rider.dart';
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
    theme: onecareTheme(),
    home: _Shell(workspace: workspace, api: api),
  );
}

Text strong(String value, {double size = 20, Color color = ink}) => Text(
  value,
  style: TextStyle(
    fontSize: size,
    color: color,
    fontWeight: FontWeight.w800,
    letterSpacing: -size * 0.034,
    height: 1.2,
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
      borderRadius: BorderRadius.circular(19),
      boxShadow: softShadow,
      border: Border.all(color: line),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

Widget squareIcon(
  IconData icon, {
  Color color = teal,
  Color background = seafoam,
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
  final bad = ['cancelled', 'rejected', 'failed'].contains(status);
  final warm = ['requested', 'pending', 'open'].contains(status);
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: bad
          ? const Color(0xffffeaec)
          : good
          ? mint
          : warm
          ? const Color(0xffffefd8)
          : seafoam,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      titleCase(status),
      style: TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 11,
        color: bad
            ? const Color(0xffaa3343)
            : good
            ? const Color(0xff17664e)
            : warm
            ? const Color(0xff875017)
            : night,
      ),
    ),
  );
}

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
  String? selectedCity;
  final baskets = <String, MarketBasket>{};
  final changes = ValueNotifier<int>(0);
  int revision = 0;
  Workspace get workspace => widget.workspace;

  void refresh() {
    if (mounted) {
      setState(() => revision++);
      changes.value++;
    }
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
    unawaited(events?.cancel());
    if (mounted) {
      setState(() {
        user = null;
        baskets.clear();
        selected = 0;
      });
    }
  }

  @override
  void dispose() {
    reloadTimer?.cancel();
    changes.dispose();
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
        baskets: baskets,
        api: api,
        actor: user,
        signIn: signIn,
        initialCity: selectedCity,
        cityChanged: (city) => selectedCity = city,
        account: () => setState(() => selected = 3),
        booked: () {
          setState(() => selected = 1);
          refresh();
        },
      ),
      'Bookings' || 'Jobs' || 'Field jobs' || 'Dispatch' => BookingList(
        api: api,
        actor: user!,
        changes: changes,
        workspace: workspace,
        revision: revision,
        refresh: refresh,
      ),
      'Updates' => Updates(
        api: api,
        revision: revision,
        refresh: refresh,
        open: (id) async {
          await Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => BookingDetail(
                api: api,
                workspace: workspace,
                actor: user!,
                bookingId: id,
                changes: changes,
              ),
            ),
          );
          refresh();
        },
      ),
      'Overview' => Overview(
        api: api,
        revision: revision,
        signOut: signOut,
        open: (index) => setState(() => selected = index),
      ),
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
    return WorkspaceScope(
      workspace: workspace,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: body,
            ),
          ),
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Color(0x13002330),
                blurRadius: 18,
                offset: Offset(0, -3),
              ),
            ],
          ),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: NavigationBar(
                height: 68,
                selectedIndex: selected,
                onDestinationSelected: (value) async {
                  ScaffoldMessenger.of(context).removeCurrentSnackBar();
                  if (user == null && value != 0 && !await signIn()) return;
                  if (!mounted) return;
                  setState(() => selected = value);
                },
                destinations: entries
                    .map(
                      (entry) => NavigationDestination(
                        icon: Icon(entry.$1),
                        label: entry.$2,
                        selectedIcon: Icon(selectedGlyph(entry.$1)),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ),
      ),
    );
  }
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
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 26),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Row(
          children: [
            const Expanded(child: Brand()),
            ?action,
          ],
        ),
        const SizedBox(height: 22),
        strong(title, size: 28),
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
      Row(
        children: [
          squareIcon(
            retry == null ? Icons.inbox_outlined : Icons.cloud_off_outlined,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: const TextStyle(color: muted)),
          ),
        ],
      ),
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
  void reload() {
    setState(() {
      data = widget.load();
    });
  }

  @override
  void didUpdateWidget(covariant RemotePage<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.revision != oldWidget.revision) data = widget.load();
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
