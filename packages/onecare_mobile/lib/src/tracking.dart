part of 'app.dart';

class _VisitMap extends StatefulWidget {
  const _VisitMap({
    super.key,
    required this.item,
    required this.api,
    required this.worker,
    required this.owner,
    this.takeShareIntent,
  });
  final bool Function()? takeShareIntent;
  final Data item;
  final OnecareApi api;
  final bool worker, owner;
  @override
  State<_VisitMap> createState() => _VisitMapState();
}

class _VisitMapState extends State<_VisitMap>
    with WidgetsBindingObserver, AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final controller = MapController();
  MaterialPageRoute<void>? expanded;

  void closeExpandedMap() {
    final page = expanded;
    expanded = null;
    if (page == null) return;
    // A booking event can dispose this map during Flutter's tree finalization.
    // Dismiss just its expanded page, after the navigator is unlocked.
    scheduleMicrotask(() {
      if (page.isActive) page.navigator?.removeRoute(page);
    });
  }

  Timer? ticker, expiry;
  final live = ValueNotifier<LatLng?>(null);
  LatLng? get person => live.value;
  set person(LatLng? value) {
    live.value = value;
  }

  final geometry = ValueNotifier<RoadPath?>(null);
  RoadPath? get road => geometry.value;
  set road(RoadPath? value) => geometry.value = value;
  bool routing = false, routeError = false;
  DateTime? lastLookup;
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
  bool get delivery => widget.item['order_lines'] != null;
  bool get collecting =>
      widget.item['pickup_latitude'] != null &&
      ['assigned', 'accepted'].contains(widget.item['status']);
  LatLng get destination => collecting
      ? LatLng(
          (widget.item['pickup_latitude'] as num).toDouble(),
          (widget.item['pickup_longitude'] as num).toDouble(),
        )
      : pin(widget.item);
  String get target => collecting
      ? widget.item['pickup_name'] as String
      : delivery
      ? 'Delivery address'
      : 'Service address';
  IconData get targetIcon =>
      collecting ? Icons.storefront_rounded : Icons.home_rounded;
  late final pickup = ValueNotifier<LatLng?>(collecting ? destination : null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.worker && active && widget.takeShareIntent?.call() == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            foreground &&
            active &&
            ModalRoute.of(context)?.isCurrent == true) {
          startSharing();
        }
      });
    }
    schedule();
  }

  void startSharing() {
    if (!widget.worker || !active || !foreground || busy || sharing) return;
    setState(() {
      sharing = true;
      notice = null;
    });
    unawaited(refresh());
  }

  @override
  void didUpdateWidget(covariant _VisitMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item['status'] != widget.item['status']) {
      if (!active) {
        closeExpandedMap();
        stop();
      }
      final changedLeg =
          oldWidget.item['status'] == 'accepted' &&
          oldWidget.item['pickup_name'] != null &&
          widget.item['status'] == 'in_progress';
      if (changedLeg) {
        // Keep consent, but never project a delivery position on the pickup road.
        ticker?.cancel();
        turn++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(clearRoute);
          pickup.value = null;
          fit();
          schedule();
          if (widget.worker && sharing && foreground) unawaited(refresh());
        });
      } else {
        schedule();
      }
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

  void clearRoute() {
    turn++;
    expiry?.cancel();
    person = null;
    road = null;
    routeError = routing = false;
    lastLookup = null;
    updated = null;
  }

  void stop() {
    if (sharing) unawaited(remove(widget.api, path));
    clearRoute();
    sharing = false;
    notice = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker?.cancel();
    closeExpandedMap();
    stop();
    pickup.dispose();
    live.dispose();
    geometry.dispose();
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
            if (road?.progress(person!) case final double fraction)
              ...road!.remaining(fraction).$2,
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
        if (person == null) clearRoute();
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
            setState(clearRoute);
          }
        });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) fit();
        });
        unawaited(ensureRoad());
      }
    } catch (e) {
      if (!mounted || generation != turn) return;
      if (e is ApiError && e.status == 404) closeExpandedMap();
      setState(() {
        stop();
        notice = e is ApiError && e.status == 404
            ? 'Tracking has ended.'
            : e is ApiError
            ? e.message
            : 'Location unavailable. Check GPS and permissions.';
      });
    } finally {
      busy = false;
      if (mounted && widget.worker) setState(() {});
    }
  }

  // One lookup for the shared trip. Reuse geometry on each GPS refresh.
  // An off-route location can trigger a fresh route after the cooldown.
  Future<void> ensureRoad({bool retry = false}) async {
    final start = person;
    if (!mounted ||
        !foreground ||
        !active ||
        start == null ||
        !(widget.owner || (widget.worker && sharing)) ||
        routing ||
        road?.progress(start) != null) {
      return;
    }
    final now = DateTime.now();
    if (!retry &&
        lastLookup != null &&
        now.difference(lastLookup!) < const Duration(minutes: 1)) {
      return;
    }
    final generation = turn;
    lastLookup = now;
    setState(() {
      routing = true;
      routeError = false;
    });
    try {
      final result = await requestRoad(start, destination);
      if (!mounted || generation != turn || person == null || !foreground) {
        return;
      }
      setState(() {
        road = result;
        routeError = result.progress(person!) == null;
      });
      fit();
    } catch (_) {
      if (mounted && generation == turn) setState(() => routeError = true);
    } finally {
      if (mounted && generation == turn) setState(() => routing = false);
    }
  }

  Future<void> openRoad() async {
    if (person == null || road == null || expanded != null) return;
    final page = MaterialPageRoute<void>(
      builder: (_) => _RoadScreen(
        worker: widget.worker,
        route: road,
        changes: geometry,
        destination: pin(widget.item),
        pickup: delivery ? pickup : null,
        outlet: widget.item['pickup_name'] as String?,
        live: live,
        name: widget.item['assigned_name'] as String?,
      ),
    );
    expanded = page;
    await Navigator.push<void>(context, page);
    if (expanded == page) expanded = null;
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
    super.build(context);
    final point = destination;
    final progress = person == null ? null : road?.progress(person!);
    final remaining = progress == null ? null : (1 - progress) * road!.metres;
    final minutes = progress == null
        ? null
        : math.max(1, ((1 - progress) * road!.seconds / 60).ceil());
    final showLive = active && (widget.owner || widget.worker);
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
        if (showLive) ...[
          Row(
            children: [
              squareIcon(Icons.route_rounded, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    strong(
                      delivery
                          ? (collecting ? '1 · Pickup' : '2 · Delivery')
                          : widget.worker
                          ? 'Your route'
                          : workerName,
                      size: 16,
                    ),
                    Text(
                      delivery
                          ? (widget.worker
                                ? (collecting
                                      ? target
                                      : widget.item['address'] as String)
                                : "$workerName · ${widget.item['reference']}")
                          : widget.worker
                          ? widget.item['address'] as String
                          : '${widget.item['service_name']} · ${widget.item['reference']}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: muted),
                    ),
                  ],
                ),
              ),
              if (remaining != null) ...[
                const SizedBox(width: 7),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    strong(
                      distance! < .04 ? 'Nearby' : '~$minutes min',
                      color: teal,
                      size: 17,
                    ),
                    Text(
                      remaining < 1000
                          ? '${remaining.round()} m'
                          : km(remaining / 1000),
                      style: const TextStyle(
                        fontSize: 13,
                        color: muted,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: SizedBox(
            height: showLive ? 275 : 216,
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
                              strokeWidth: 3.5,
                              borderColor: Colors.white,
                              borderStrokeWidth: 1.15,
                              color: teal,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          marker(
                            point,
                            targetIcon,
                            collecting ? const Color(0xffb35114) : teal,
                            target,
                          ),
                          if (progress != null && distance! >= .04)
                            _riderPin(
                              person!,
                              road!,
                              progress,
                              workerName,
                              size: 54,
                            )
                          else if (progress == null && person != null)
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
                          '© OpenStreetMap contributors · Valhalla',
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
            Icon(targetIcon, color: teal, size: 18),
            const SizedBox(width: 6),
            Expanded(child: strong(target, size: 14)),
            IconButton(
              tooltip: 'Recenter visit map',
              onPressed: fit,
              color: teal,
              icon: const Icon(Icons.center_focus_strong_rounded),
            ),
            if (progress != null)
              IconButton.filledTonal(
                tooltip: 'Expand route map',
                onPressed: openRoad,
                icon: const Icon(Icons.fullscreen_rounded),
              ),
            if (distance != null && progress == null && !routing)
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
        if (showLive) ...[
          const SizedBox(height: 7),
          Text(
            notice ??
                (routing
                    ? 'Finding shortest drive…'
                    : progress != null
                    ? 'Updated at $updated IST · No traffic data'
                    : person != null
                    ? 'Updated at $updated IST · Straight-line distance'
                    : widget.owner
                    ? (delivery
                          ? 'Waiting for the courier to share their location.'
                          : 'Your professional will appear here when they share their location.')
                    : sharing
                    ? 'Finding your location…'
                    : 'Share with this customer while this visit is open. Valhalla (FOSSGIS) receives both map points and logs requests. Sharing stops when you leave or switch apps.'),
            style: const TextStyle(fontSize: 13, height: 1.45, color: muted),
          ),
          if (person != null && routeError && progress == null && !routing)
            TextButton.icon(
              onPressed: () => ensureRoad(retry: true),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Route unavailable · Retry'),
            ),
          if (widget.worker) ...[
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: sharing
                  ? () => setState(stop)
                  : busy
                  ? null
                  : startSharing,
              icon: Icon(
                sharing
                    ? Icons.location_off_outlined
                    : Icons.share_location_rounded,
              ),
              label: Text(sharing ? 'Stop sharing' : 'Share live location'),
            ),
          ],
        ],
        if (!showLive || widget.worker) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => action(context, directions),
            icon: const Icon(Icons.directions_outlined),
            label: const Text('Open directions'),
          ),
          const Text(
            'Opens OpenStreetMap with the selected stop and your location if allowed.',
            style: TextStyle(color: muted, fontSize: 11, height: 1.4),
          ),
        ],
      ],
    );
  }
}
