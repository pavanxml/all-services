part of 'app.dart';

// Use the same sphere as distance_km in migration 004 for boundary decisions.
double distanceKm(double lat1, double lon1, double lat2, double lon2) {
  const toRad = math.pi / 180;
  final a =
      math.pow(math.sin((lat2 - lat1) * toRad / 2), 2) +
      math.cos(lat1 * toRad) *
          math.cos(lat2 * toRad) *
          math.pow(math.sin((lon2 - lon1) * toRad / 2), 2);
  return 12742 * math.asin(math.sqrt(a.clamp(0, 1)));
}

double pinDistance(Data city, Data pin) => distanceKm(
  (city['center_lat'] as num).toDouble(),
  (city['center_lng'] as num).toDouble(),
  (pin['latitude'] as num).toDouble(),
  (pin['longitude'] as num).toDouble(),
);

String km(num value) => '${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)} km';

class LocationPicker extends StatefulWidget {
  const LocationPicker({super.key, required this.city, this.location});

  final Data city;
  final Data? location;

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  final map = MapController();
  late final LatLng centre = LatLng(
    (widget.city['center_lat'] as num).toDouble(),
    (widget.city['center_lng'] as num).toDouble(),
  );
  late LatLng? chosen = widget.location == null
      ? null
      : LatLng(
          (widget.location!['latitude'] as num).toDouble(),
          (widget.location!['longitude'] as num).toDouble(),
        );
  bool locating = false;
  bool tileError = false;
  int tileRevision = 0;
  double get radius => (widget.city['radius_km'] as num).toDouble();
  CameraFit get coverage {
    final dy = radius * 180 / (6371 * math.pi);
    final dx = dy / math.cos(centre.latitude * math.pi / 180);
    return CameraFit.bounds(
      bounds: LatLngBounds(
        LatLng(centre.latitude - dy, centre.longitude - dx),
        LatLng(centre.latitude + dy, centre.longitude + dx),
      ),
      padding: const EdgeInsets.all(30),
    );
  }

  void zoom(double delta) =>
      map.move(map.camera.center, (map.camera.zoom + delta).clamp(3.0, 19.0));

  @override
  void dispose() {
    map.dispose();
    super.dispose();
  }

  Future<void> locate() async {
    setState(() => locating = true);
    await action(context, () async {
      final position = await currentLocation();
      if (!mounted) return;
      final coordinate = LatLng(
        position['latitude'] as double,
        position['longitude'] as double,
      );
      setState(() => chosen = coordinate);
      map.move(coordinate, 15);
    });
    if (mounted) setState(() => locating = false);
  }

  @override
  Widget build(BuildContext context) {
    final selected = chosen;
    final distance = selected == null
        ? null
        : distanceKm(
            centre.latitude,
            centre.longitude,
            selected.latitude,
            selected.longitude,
          );
    final inside = distance != null && distance <= radius;
    const red = Color(0xffb9304d);
    final compact = MediaQuery.sizeOf(context).height < 510;
    return Scaffold(
      appBar: AppBar(title: const Text('Pin service address')),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // The map's synthetic accessibility tap targets its centre. Keep
                // actual pointer coordinates on the canvas and expose the controls
                // as separate accessible siblings.
                ExcludeSemantics(
                  child: FlutterMap(
                    mapController: map,
                    options: MapOptions(
                      initialCenter: selected ?? centre,
                      initialCameraFit: selected == null ? coverage : null,
                      initialZoom: 15,
                      minZoom: 3,
                      maxZoom: 19,
                      onTap: (_, point) => setState(() => chosen = point),
                    ),
                    children: [
                      TileLayer(
                        key: ValueKey(tileRevision),
                        errorTileCallback: (_, _, _) {
                          if (mounted && !tileError) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted && !tileError) {
                                setState(() => tileError = true);
                              }
                            });
                          }
                        },
                        urlTemplate: const String.fromEnvironment(
                          'ONECARE_MAP_TILES_URL',
                          defaultValue:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        ),
                        userAgentPackageName: 'in.onecare.mobile',
                        maxNativeZoom: 19,
                      ),
                      CircleLayer(
                        circles: [
                          CircleMarker(
                            point: centre,
                            radius: radius * 1000,
                            useRadiusInMeter: true,
                            color: teal.withValues(alpha: 0.09),
                            borderColor: teal,
                            borderStrokeWidth: 2,
                          ),
                        ],
                      ),
                      if (selected != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: selected,
                              width: 44,
                              height: 44,
                              alignment: Alignment.topCenter,
                              child: IgnorePointer(
                                child: Icon(
                                  Icons.location_on_rounded,
                                  size: 44,
                                  color: inside ? teal : red,
                                  shadows: const [
                                    Shadow(color: Colors.white, blurRadius: 5),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Align(
                  alignment: Alignment.bottomRight,
                  child: Material(
                    color: Colors.white,
                    child: InkWell(
                      onTap: () => launchUrl(
                        Uri.parse('https://www.openstreetmap.org/copyright'),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 3,
                        ),
                        child: Text(
                          '© OpenStreetMap contributors',
                          style: TextStyle(fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  child: Material(
                    color: night,
                    borderRadius: BorderRadius.circular(22),
                    elevation: 3,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 14,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.radar_rounded,
                            color: gold,
                            size: 17,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${km(radius)} radius',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  bottom: 26,
                  child: SingleChildScrollView(
                    child: Material(
                      color: Colors.white,
                      elevation: 4,
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Use current location',
                            onPressed: locating ? null : locate,
                            icon: Icon(
                              locating
                                  ? Icons.hourglass_top_rounded
                                  : Icons.my_location_rounded,
                              color: teal,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Show service area',
                            onPressed: () => map.fitCamera(coverage),
                            icon: const Icon(Icons.radar_rounded),
                          ),
                          IconButton(
                            tooltip: 'Zoom in',
                            onPressed: () => zoom(1),
                            icon: const Icon(Icons.add_rounded),
                          ),
                          IconButton(
                            tooltip: 'Zoom out',
                            onPressed: () => zoom(-1),
                            icon: const Icon(Icons.remove_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (tileError)
                  Positioned(
                    bottom: 24,
                    left: 12,
                    right: 72,
                    child: Material(
                      color: Colors.white,
                      elevation: 3,
                      borderRadius: BorderRadius.circular(14),
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          tileRevision++;
                          tileError = false;
                        }),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Reload missing tiles'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Material(
            color: Colors.white,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  compact ? 5 : 16,
                  18,
                  compact ? 4 : 12,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (!compact) ...[
                          squareIcon(
                            selected == null
                                ? Icons.add_location_alt_outlined
                                : inside
                                ? Icons.check_circle_outline
                                : Icons.location_off_outlined,
                            background: selected != null && !inside
                                ? const Color(0xffffeaec)
                                : seafoam,
                            color: selected != null && !inside ? red : teal,
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: Semantics(
                            liveRegion: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                strong(
                                  selected == null
                                      ? "Pin a spot in ${widget.city['name']}"
                                      : inside
                                      ? 'Within the service area'
                                      : 'Outside the service area',
                                  size: 17,
                                  color: selected != null && !inside
                                      ? red
                                      : ink,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  distance == null
                                      ? 'Tap the map inside the circle. Zoom in for a precise address.'
                                      : "${km(distance)} from ${widget.city['name']} centre${inside ? '' : ' · Move the pin inside the circle.'}",
                                  style: const TextStyle(
                                    color: muted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 4 : 14),
                    FilledButton.icon(
                      key: const Key('use-map-pin'),
                      onPressed: selected == null || !inside
                          ? null
                          : () => Navigator.pop(context, {
                              'latitude': selected.latitude,
                              'longitude': selected.longitude,
                            }),
                      icon: const Icon(Icons.location_on_outlined, size: 20),
                      label: const Text('Use this pin'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
