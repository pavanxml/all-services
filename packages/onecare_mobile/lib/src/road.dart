part of 'app.dart';

// Directions use longitude, latitude in GeoJSON. Distances from the routing
// engine are for guidance only and never influence price or dispatch.
class RoadPath {
  RoadPath._(this.points, this.metres, this.seconds, this.lengths);
  final List<LatLng> points;
  final double metres, seconds;
  final List<double> lengths;

  factory RoadPath.parse(Data json) {
    final coords = (json['geometry'] as Data)['coordinates'] as List;
    if (coords.length < 2 || coords.length > 30000) {
      throw const FormatException('Bad route geometry');
    }
    final points = coords.map((p) {
      final lat = (p[1] as num).toDouble(), lon = (p[0] as num).toDouble();
      if (!lat.isFinite || !lon.isFinite || lat.abs() > 90 || lon.abs() > 180) {
        throw const FormatException('Bad coordinate');
      }
      return LatLng(lat, lon);
    }).toList();
    final lengths = <double>[0];
    for (int i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      lengths.add(
        lengths.last +
            distanceKm(a.latitude, a.longitude, b.latitude, b.longitude),
      );
    }
    final metres = (json['distance'] as num).toDouble(),
        seconds = (json['duration'] as num).toDouble();
    if (lengths.last == 0 ||
        metres <= 0 ||
        seconds <= 0 ||
        !seconds.isFinite ||
        !metres.isFinite) {
      throw const FormatException('Empty route');
    }
    return RoadPath._(points, metres, seconds, lengths);
  }

  (LatLng, List<LatLng>) remaining(double fraction) {
    final target = lengths.last * fraction.clamp(0.0, 1.0);
    int i = 1;
    while (i < lengths.length - 1 && lengths[i] < target) {
      i++;
    }
    final t =
        (target - lengths[i - 1]) /
        math.max(0.00000001, lengths[i] - lengths[i - 1]);
    final from = points[i - 1], to = points[i];
    final point = LatLng(
      from.latitude + (to.latitude - from.latitude) * t,
      from.longitude + (to.longitude - from.longitude) * t,
    );
    return (point, [point, ...points.skip(i)]);
  }

  double heading(double fraction) {
    final span = math.min(.04, .012 / lengths.last);
    final a = remaining(fraction - span).$1;
    final b = remaining(fraction + span).$1;
    return math.atan2(
      (b.longitude - a.longitude) * math.cos(a.latitude * math.pi / 180),
      b.latitude - a.latitude,
    );
  }

  // Project GPS onto the closest road segment. Hide the estimate after
  // significant deviation, instead of drawing a line through buildings.
  double? progress(LatLng position) {
    double closest = 0.15, scale = math.cos(position.latitude * math.pi / 180);
    double? progress;
    for (int i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final dx = (b.longitude - a.longitude) * scale,
          dy = b.latitude - a.latitude;
      final t =
          (((position.longitude - a.longitude) * scale * dx +
                      (position.latitude - a.latitude) * dy) /
                  math.max(1e-18, dx * dx + dy * dy))
              .clamp(0.0, 1.0);
      final delta = distanceKm(
        position.latitude,
        position.longitude,
        a.latitude + dy * t,
        a.longitude + (b.longitude - a.longitude) * t,
      );
      if (delta < closest) {
        closest = delta;
        progress =
            (lengths[i - 1] + (lengths[i] - lengths[i - 1]) * t) / lengths.last;
      }
    }
    return progress;
  }
}

Data roadRequest(LatLng start, LatLng destination) => {
  'locations': [
    for (final point in [start, destination])
      {'lat': point.latitude, 'lon': point.longitude},
  ],
  'costing': 'auto',
  'costing_options': {
    'auto': {'shortest': true},
  },
  'format': 'osrm',
  'shape_format': 'geojson',
  'units': 'kilometers',
};

DateTime? _lastRoute;
Future<RoadPath> requestRoad(LatLng start, LatLng destination) async {
  const base = String.fromEnvironment(
    'ONECARE_ROUTER',
    defaultValue: 'https://valhalla1.openstreetmap.de',
  );
  final now = DateTime.now();
  if (_lastRoute != null &&
      now.difference(_lastRoute!) < const Duration(seconds: 2)) {
    throw const ApiError('Try again in a moment.', 429);
  }
  _lastRoute = now;
  final url = Uri.parse('$base/route');
  if (url.scheme != 'https') {
    throw const ApiError('Routing requires HTTPS.', 400);
  }
  final reply = await http
      .post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'X-Client-Id': 'in.onecare.mobile',
          if (!kIsWeb)
            'User-Agent':
                'ONECARE-Pilot/1.0 (https://github.com/pavanxml/all-services)',
        },
        body: jsonEncode(roadRequest(start, destination)),
      )
      .timeout(const Duration(seconds: 13));
  if (reply.statusCode != 200) {
    throw const ApiError('Road directions unavailable.', 503);
  }
  final body = jsonDecode(reply.body) as Data;
  if (body['code'] != 'Ok') throw const ApiError('No road route found.', 404);
  return RoadPath.parse((body['routes'] as List).first as Data);
}

void showRoadPreview(BuildContext context, Workspace role) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => _RoadScreen(
        worker: role == Workspace.employee || role == Workspace.partner,
      ),
    ),
  );
}

class _RoadScreen extends StatefulWidget {
  const _RoadScreen({
    required this.worker,
    this.route,
    this.changes,
    this.destination,
    this.pickup,
    this.outlet,
    this.live,
    this.name,
  });
  final RoadPath? route;
  final ValueNotifier<RoadPath?>? changes;
  final LatLng? destination;
  final ValueNotifier<LatLng?>? pickup;
  final String? outlet;
  LatLng? get target => pickup?.value ?? destination;
  final ValueNotifier<LatLng?>? live;
  final String? name;
  final bool worker;
  @override
  State<_RoadScreen> createState() => _RoadScreenState();
}

class _RoadScreenState extends State<_RoadScreen> {
  final map = MapController();
  late bool worker = widget.worker;
  late RoadPath? route = widget.route;
  bool playing = true, failed = false, tilesFailed = false, loaded = false;
  int tileKey = 0;
  double fraction = 0;
  Timer? tick;
  bool get demo => widget.live == null;

  @override
  void initState() {
    super.initState();
    widget.pickup?.addListener(liveUpdate);
    widget.live?.addListener(liveUpdate);
    widget.changes?.addListener(routeUpdate);
    if (demo) unawaited(loadPreview());
  }

  Future<void> loadPreview() async {
    try {
      final json = await rootBundle.loadString(
        'packages/onecare_mobile/assets/route-preview.json',
      );
      if (!mounted) return;
      setState(() => route = RoadPath.parse(jsonDecode(json) as Data));
      tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted ||
            !playing ||
            !loaded ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
        setState(() {
          fraction = math.min(1.0, fraction + 1 / 320);
          if (fraction >= 1) playing = false;
        });
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void liveUpdate() {
    // The source may be closing while the booking page rebuilds.
    scheduleMicrotask(() {
      if (mounted) setState(() {});
    });
  }

  void routeUpdate() {
    final fresh = widget.changes?.value;
    if (mounted && fresh != null) {
      setState(() => route = fresh);
      if (loaded) {
        map.fitCamera(
          fit([...fresh.points, ?widget.target, ?widget.live?.value]),
        );
      }
    }
  }

  @override
  void dispose() {
    widget.pickup?.removeListener(liveUpdate);
    widget.live?.removeListener(liveUpdate);
    widget.changes?.removeListener(routeUpdate);
    tick?.cancel();
    map.dispose();
    super.dispose();
  }

  CameraFit fit(List<LatLng> points) => CameraFit.bounds(
    bounds: LatLngBounds.fromPoints(points),
    padding: const EdgeInsets.fromLTRB(49, 83, 49, 68),
    maxZoom: 17,
  );

  Marker pin(LatLng p, IconData icon, Color bg, String text) => Marker(
    point: p,
    width: 38,
    height: 38,
    child: Semantics(
      label: text,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: bg,
          boxShadow: const [
            BoxShadow(
              color: Color(0x49002730),
              blurRadius: 9,
              offset: Offset(0, 3),
            ),
          ],
          border: Border.all(color: Colors.white, width: 2.5),
        ),
        child: Icon(icon, color: Colors.white, size: 21),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final road = route;
    if (road == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: failed
              ? const Text('Preview could not load.')
              : const CircularProgressIndicator(),
        ),
      );
    }
    final home = widget.target ?? road.points.last;
    final delivery = widget.pickup != null;
    final collecting = widget.pickup?.value != null;
    final target = collecting
        ? widget.outlet ?? 'Pickup'
        : delivery
        ? 'Delivery address'
        : 'Service address';
    final actual = widget.live?.value;
    final progress = demo
        ? fraction
        : actual == null || widget.changes?.value == null
        ? null
        : road.progress(actual);
    final (projected, remaining) = road.remaining(progress ?? 0);
    final rider = demo ? projected : actual;
    final arrived = demo
        ? fraction >= 0.999
        : rider != null &&
              distanceKm(
                    home.latitude,
                    home.longitude,
                    rider.latitude,
                    rider.longitude,
                  ) <
                  0.04;
    final left = progress == null ? null : (1 - progress) * road.metres;
    final eta = progress == null
        ? null
        : math.max(1, ((1 - progress) * road.seconds / 60).ceil());
    final caption = arrived
        ? (collecting
              ? 'At the pickup point'
              : delivery
              ? 'At the delivery address'
              : 'At the service address')
        : rider == null
        ? 'Location sharing stopped'
        : progress == null
        ? 'Outside the route'
        : collecting
        ? 'Heading to pickup'
        : delivery && !worker
        ? 'Your order is on the way'
        : worker
        ? 'Heading to the customer'
        : 'Your professional is on the way';
    final points = [...road.points, home, ?rider];
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        centerTitle: false,
        title: Text(
          demo
              ? 'Visit preview'
              : delivery
              ? (collecting ? 'Pickup' : 'Delivery')
              : 'Live visit',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: demo ? const Color(0xffffefd6) : seafoam,
              ),
              child: Text(
                demo
                    ? 'SIMULATED'
                    : rider == null
                    ? 'PAUSED'
                    : 'LIVE GPS',
                style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w800,
                  color: demo ? const Color(0xff8f4c00) : teal,
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: map,
                    options: MapOptions(
                      initialCameraFit: fit(points),
                      onMapReady: () {
                        loaded = true;
                      },
                      minZoom: 3,
                      maxZoom: 19,
                      interactionOptions: const InteractionOptions(
                        flags:
                            InteractiveFlag.drag |
                            InteractiveFlag.pinchZoom |
                            InteractiveFlag.doubleTapZoom,
                      ),
                    ),
                    children: [
                      TileLayer(
                        key: ValueKey(tileKey),
                        urlTemplate: const String.fromEnvironment(
                          'ONECARE_MAP_TILES_URL',
                          defaultValue:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        ),
                        userAgentPackageName: 'in.onecare.mobile',
                        maxNativeZoom: 19,
                        errorTileCallback: (_, _, _) {
                          if (!tilesFailed) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && !tilesFailed) {
                                setState(() => tilesFailed = true);
                              }
                            });
                          }
                        },
                      ),
                      if (progress != null && !arrived)
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: road.points,
                              color: const Color(0xffa5babe),
                              strokeWidth: 3,
                              borderColor: Colors.white,
                              borderStrokeWidth: 1,
                            ),
                            Polyline(
                              points: remaining,
                              color: const Color(0xff007975),
                              strokeWidth: 3.8,
                              borderColor: Colors.white,
                              borderStrokeWidth: 1.25,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          pin(
                            home,
                            collecting
                                ? Icons.storefront_rounded
                                : Icons.home_rounded,
                            collecting ? const Color(0xffb35114) : teal,
                            target,
                          ),
                          if (rider != null && !arrived && progress != null)
                            _riderPin(
                              rider,
                              road,
                              progress,
                              'Service professional',
                            )
                          else if (rider != null && !arrived)
                            pin(
                              rider,
                              Icons.person_rounded,
                              night,
                              'Service professional',
                            ),
                        ],
                      ),
                    ],
                  ),
                  Positioned(
                    top: 14,
                    left: 14,
                    right: 14,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: night,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: softShadow,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.route_rounded,
                              color: gold,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                tilesFailed
                                    ? 'Street tiles unavailable'
                                    : demo
                                    ? 'Kothaguda to Gachibowli'
                                    : delivery
                                    ? (collecting
                                          ? '1 · $target'
                                          : '2 · Route to delivery address')
                                    : worker
                                    ? 'Your route to the visit'
                                    : 'Route to your service address',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 13,
                    bottom: 34,
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: teal,
                        elevation: 3,
                      ),
                      tooltip: tilesFailed ? 'Retry tiles' : 'Fit route',
                      onPressed: () {
                        if (tilesFailed) {
                          setState(() {
                            tilesFailed = false;
                            tileKey++;
                          });
                        }
                        map.fitCamera(fit(points));
                      },
                      icon: Icon(
                        tilesFailed ? Icons.refresh : Icons.center_focus_strong,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    bottom: 0,
                    child: Material(
                      color: Colors.white,
                      child: InkWell(
                        onTap: () => launchUrl(
                          Uri.parse('https://www.openstreetmap.org/fixthemap'),
                        ),
                        child: const Padding(
                          padding: EdgeInsets.all(5),
                          child: Text(
                            '© OpenStreetMap contributors · Valhalla · Fix the map',
                            style: TextStyle(fontSize: 10, color: ink),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .43,
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (demo) ...[
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.home_outlined, size: 18),
                            label: Text('Customer'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.badge_outlined, size: 18),
                            label: Text('Employee'),
                          ),
                        ],
                        selected: {worker},
                        onSelectionChanged: (s) =>
                            setState(() => worker = s.first),
                      ),
                      const SizedBox(height: 13),
                    ],
                    Row(
                      children: [
                        squareIcon(
                          worker ? Icons.home_rounded : Icons.route_rounded,
                          size: 46,
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              strong(caption, size: 17),
                              const SizedBox(height: 4),
                              Text(
                                rider == null
                                    ? 'Return to the booking for updates.'
                                    : progress == null
                                    ? 'Waiting for an updated route.'
                                    : delivery && worker
                                    ? target
                                    : worker
                                    ? 'Service address · ${demo ? 'Gachibowli' : 'customer pin'}'
                                    : widget.name ??
                                          'Example employee · ONECARE',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (left != null && !arrived) ...[
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              strong('~$eta min', size: 18, color: teal),
                              Text(
                                left < 1000
                                    ? '${left.round()} m'
                                    : km(left / 1000),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: muted,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                    if (demo)
                      Row(
                        children: [
                          IconButton.filled(
                            tooltip: arrived
                                ? 'Replay'
                                : playing
                                ? 'Pause'
                                : 'Resume',
                            onPressed: () => setState(() {
                              if (arrived) fraction = 0;
                              playing = !playing;
                            }),
                            icon: Icon(
                              arrived
                                  ? Icons.replay
                                  : playing
                                  ? Icons.pause
                                  : Icons.play_arrow,
                            ),
                          ),
                          Expanded(
                            child: Slider(
                              value: fraction,
                              onChanged: (v) => setState(() {
                                playing = false;
                                fraction = v;
                              }),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Restart route',
                            onPressed: () => setState(() {
                              playing = true;
                              fraction = 0;
                            }),
                            icon: const Icon(Icons.replay_rounded, color: teal),
                          ),
                        ],
                      )
                    else
                      const SizedBox(height: 10),
                    Text(
                      demo
                          ? 'Simulated drive · Shortest route · No GPS shared'
                          : 'Shortest drive · Estimated time without traffic',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: muted, fontSize: 12),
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
}
