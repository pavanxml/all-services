part of 'app.dart';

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
    final radius = (widget.city['radius_km'] as num).toDouble();
    final selected = chosen;
    final inside =
        selected != null &&
        const Distance().distance(centre, selected) <= radius * 1000;
    return Scaffold(
      appBar: AppBar(title: const Text('Pin service address')),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: map,
              options: MapOptions(
                initialCenter: selected ?? centre,
                initialZoom: radius > 45
                    ? 9
                    : radius > 15
                    ? 10
                    : 12,
                maxZoom: 19,
                onTap: (_, point) => setState(() => chosen = point),
              ),
              children: [
                TileLayer(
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
                      color: copper.withValues(alpha: 0.13),
                      borderColor: copper,
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
                if (selected != null)
                  MarkerLayer(
                    markers: [
                      Marker(
                        point: selected,
                        width: 42,
                        height: 42,
                        child: const Icon(
                          Icons.location_pin,
                          size: 39,
                          color: copper,
                        ),
                      ),
                    ],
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
                Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: FloatingActionButton.small(
                      heroTag: 'booking-location',
                      onPressed: locating ? null : locate,
                      tooltip: 'Use current location',
                      child: Icon(
                        locating
                            ? Icons.hourglass_top_rounded
                            : Icons.my_location_rounded,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        strong(
                          '${widget.city['name']} · ${radius.toStringAsFixed(radius % 1 == 0 ? 0 : 1)} km',
                          size: 16,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          selected == null
                              ? 'Tap the street map to place your pin.'
                              : inside
                              ? 'Pin selected in the service area.'
                              : 'Move your pin inside the service area.',
                          style: const TextStyle(color: muted, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: selected == null || !inside
                        ? null
                        : () => Navigator.pop(context, {
                            'latitude': selected.latitude,
                            'longitude': selected.longitude,
                          }),
                    child: const Text('Use this pin'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
