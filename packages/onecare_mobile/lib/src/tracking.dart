part of 'app.dart';

class _VisitMap extends StatefulWidget {
  const _VisitMap({
    super.key,
    required this.item,
    required this.api,
    required this.worker,
    required this.owner,
  });
  final Data item;
  final OnecareApi api;
  final bool worker, owner;
  @override
  State<_VisitMap> createState() => _VisitMapState();
}

class _VisitMapState extends State<_VisitMap> with WidgetsBindingObserver {
  final controller = MapController();
  Timer? ticker, expiry;
  final live = ValueNotifier<LatLng?>(null);
  LatLng? get person => live.value;
  set person(LatLng? value) {
    live.value = value;
  }

  RoadPath? road;
  bool routing = false;
  String? notice, updated;
  bool sharing = false, busy = false, foreground = true, tileError = false;
  int turn = 0, tileRevision = 0;
  String get path => '/bookings/${widget.item['id']}/tracking';
  bool get active =>
      ['accepted', 'in_progress'].contains(widget.item['status']);
  LatLng pin(Data p) => LatLng(
    (p['latitude'] as num).toDouble(),
    (p['longitude'] as num).toDouble(),
  );
  LatLng get destination => pin(widget.item);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    schedule();
  }

  @override
  void didUpdateWidget(covariant _VisitMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item['status'] != widget.item['status']) {
      if (!active) {
        stop();
      }
      schedule();
    }
  }

  void schedule() {
    ticker?.cancel();
    if (!active || !foreground) return;
    if (widget.owner) unawaited(refresh());
    ticker = Timer.periodic(Duration(seconds: widget.owner ? 10 : 15), (_) {
      if (widget.owner || sharing) unawaited(refresh());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      foreground = true;
      schedule();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      foreground = false;
      ticker?.cancel();
      setState(stop);
    }
  }

  Future<void> remove(OnecareApi api, String url) async {
    try {
      await api.request(url, method: 'DELETE');
    } catch (_) {
      /* The server also expires positions after 60 seconds. */
    }
  }

  void stop() {
    turn++;
    expiry?.cancel();
    if (sharing) unawaited(remove(widget.api, path));
    road = null;
    sharing = false;
    person = null;
    updated = null;
    notice = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    stop();
    live.dispose();
    controller.dispose();
    super.dispose();
  }

  void fit() {
    if (person == null ||
        distanceKm(
              destination.latitude,
              destination.longitude,
              person!.latitude,
              person!.longitude,
            ) <
            0.05) {
      controller.move(destination, 16);
    } else {
      controller.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds.fromPoints([
            destination,
            person!,
            ...?road?.points,
          ]),
          padding: const EdgeInsets.all(45),
          maxZoom: 16,
        ),
      );
    }
  }

  Future<void> refresh() async {
    if (!mounted || busy || !foreground || !active) return;
    final generation = turn;
    final api = widget.api;
    final url = path;
    busy = true;
    try {
      Data? position;
      if (widget.worker) {
        if (!sharing) return;
        position = await currentLocation();
        if (!mounted || generation != turn || !foreground) return;
      }
      final clock = Stopwatch()..start();
      final result =
          await api.request(
                url,
                method: widget.worker ? 'POST' : 'GET',
                body: position,
              )
              as Data;
      if (!mounted || generation != turn) {
        if (position != null) await remove(api, url);
        return;
      }
      final location = result['location'] as Data?;
      final seconds =
          60 -
          (location?['age_seconds'] as int? ?? 0) -
          clock.elapsed.inSeconds;
      expiry?.cancel();
      setState(() {
        notice = null;
        person = location == null || seconds <= 0 ? null : pin(location);
        if (person == null) road = null;
        updated = person == null
            ? null
            : DateFormat('HH:mm:ss').format(
                DateTime.parse(
                  location!['updated_at'] as String,
                ).toUtc().add(const Duration(minutes: 330)),
              );
      });
      if (person != null) {
        expiry = Timer(Duration(seconds: seconds), () {
          if (mounted) {
            setState(() {
              road = null;
              person = null;
              updated = null;
            });
          }
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) fit();
        });
      }
    } catch (e) {
      if (!mounted || generation != turn) return;
      setState(() {
        stop();
        notice = e is ApiError
            ? e.message
            : 'Location unavailable. Check GPS and permissions.';
      });
    } finally {
      busy = false;
      if (mounted && widget.worker) setState(() {});
    }
  }

  Future<void> openRoad() async {
    final start = person;
    if (routing || start == null) return;
    RoadPath? path = road;
    if (path == null || path.progress(start) == null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Show the shortest drive?'),
          content: const Text(
            'The worker and visit pins will be sent to the Valhalla routing service (FOSSGIS). It logs route requests. The time estimate excludes traffic.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep pins only'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Show route'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true || person == null) return;
      final generation = turn;
      setState(() => routing = true);
      try {
        path = await requestRoad(person!, destination);
        if (!mounted || generation != turn || person == null) return;
        setState(() => road = path);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Road route unavailable. The live pins are still shown.',
              ),
            ),
          );
        }
        return;
      } finally {
        if (mounted) setState(() => routing = false);
      }
    }
    if (!mounted || person == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _RoadScreen(
          worker: widget.worker,
          route: path,
          destination: destination,
          live: live,
          name: widget.item['assigned_name'] as String?,
        ),
      ),
    );
    if (mounted) fit();
  }

  Future<void> directions() async {
    final point = destination;
    LatLng? origin = person;
    if (origin == null) {
      try {
        origin = pin(await currentLocation());
      } catch (_) {
        /* Keep destination navigation usable without GPS. */
      }
    }
    final link = origin == null
        ? Uri.parse(
            'https://www.openstreetmap.org/?mlat=${point.latitude}&mlon=${point.longitude}#map=17/${point.latitude}/${point.longitude}',
          )
        : Uri.https('www.openstreetmap.org', '/directions', {
            'engine': 'fossgis_osrm_car',
            'route':
                '${origin.latitude},${origin.longitude};${point.latitude},${point.longitude}',
          });
    if (!await launchUrl(link, mode: LaunchMode.externalApplication)) {
      throw const ApiError('Could not open OpenStreetMap.', 0);
    }
  }

  Marker marker(LatLng point, IconData icon, Color color, String name) =>
      Marker(
        point: point,
        width: 40,
        height: 40,
        child: Semantics(
          label: name,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(width: 3, color: Colors.white),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 21),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final point = destination;
    final progress = person == null ? null : road?.progress(person!);
    final workerName = widget.worker
        ? 'You'
        : (widget.item['assigned_name'] as String? ?? 'Service professional');
    final distance = person == null
        ? null
        : distanceKm(
            point.latitude,
            point.longitude,
            person!.latitude,
            person!.longitude,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: SizedBox(
            height: 216,
            child: Stack(
              children: [
                ExcludeSemantics(
                  child: FlutterMap(
                    mapController: controller,
                    options: MapOptions(
                      initialCenter: point,
                      initialZoom: 15,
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
                        key: ValueKey(tileRevision),
                        urlTemplate: const String.fromEnvironment(
                          'ONECARE_MAP_TILES_URL',
                          defaultValue:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        ),
                        userAgentPackageName: 'in.onecare.mobile',
                        maxNativeZoom: 19,
                        errorTileCallback: (_, _, _) {
                          if (!tileError) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && !tileError) {
                                setState(() => tileError = true);
                              }
                            });
                          }
                        },
                      ),
                      if (progress != null)
                        PolylineLayer(
                          polylines: [
                            Polyline(
                              points: road!.remaining(progress).$2,
                              strokeWidth: 5,
                              borderColor: Colors.white,
                              borderStrokeWidth: 2,
                              color: teal,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          marker(
                            point,
                            Icons.home_rounded,
                            teal,
                            'Service address',
                          ),
                          if (person != null)
                            marker(
                              person!,
                              Icons.person_rounded,
                              night,
                              workerName,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 9,
                  top: 9,
                  child: IconButton.filledTonal(
                    tooltip: 'Recenter visit map',
                    onPressed: fit,
                    icon: const Icon(Icons.center_focus_strong_rounded),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Material(
                    color: Colors.white,
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                      ),
                      child: const Padding(
                        padding: EdgeInsets.all(5),
                        child: Text(
                          '© OpenStreetMap contributors',
                          style: TextStyle(fontSize: 10, color: ink),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (tileError)
          TextButton.icon(
            onPressed: () => setState(() {
              tileError = false;
              tileRevision++;
            }),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry map tiles'),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            const Icon(Icons.home_rounded, color: teal, size: 18),
            const SizedBox(width: 6),
            Expanded(child: strong('Service address', size: 14)),
            if (distance != null)
              Text(
                distance < 0.1
                    ? '${(distance * 1000).round()} m away'
                    : '${km(distance)} away',
                style: const TextStyle(
                  color: teal,
                  fontWeight: FontWeight.w800,
                ),
              ),
          ],
        ),
        if (active && (widget.owner || widget.worker)) ...[
          const SizedBox(height: 7),
          if (person != null)
            Row(
              children: [
                const Icon(Icons.person_rounded, color: night, size: 18),
                const SizedBox(width: 6),
                Expanded(child: strong(workerName, size: 14)),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            notice ??
                (person != null
                    ? 'Updated at $updated IST · Straight-line distance'
                    : widget.owner
                    ? 'Your professional will appear here when they share their location.'
                    : sharing
                    ? 'Finding your location…'
                    : 'Share your position with this customer while this visit is open. Sharing stops when you leave the screen or background the app.'),
            style: const TextStyle(fontSize: 13, height: 1.45, color: muted),
          ),
          if (person != null) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: routing ? null : openRoad,
              icon: const Icon(Icons.route_rounded),
              label: Text(
                routing
                    ? 'Finding route…'
                    : widget.worker
                    ? 'View shortest route'
                    : 'Track on road map',
              ),
            ),
          ],
          if (widget.worker) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: sharing
                  ? () => setState(stop)
                  : busy
                  ? null
                  : () {
                      setState(() {
                        sharing = true;
                        notice = null;
                      });
                      unawaited(refresh());
                    },
              icon: Icon(
                sharing
                    ? Icons.location_off_outlined
                    : Icons.share_location_rounded,
              ),
              label: Text(sharing ? 'Stop sharing' : 'Share live location'),
            ),
          ],
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => action(context, directions),
          icon: const Icon(Icons.directions_outlined),
          label: const Text('Open directions'),
        ),
        const Text(
          'Opens OpenStreetMap with the visit pin and your location if allowed.',
          style: TextStyle(color: muted, fontSize: 11, height: 1.4),
        ),
      ],
    );
  }
}
