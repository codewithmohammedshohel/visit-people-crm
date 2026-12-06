import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/location_service.dart';
import '../../../core/theme.dart';
import '../repositories/places_service.dart';
import 'widgets/common_widgets.dart';

class NearbyShopsScreen extends ConsumerStatefulWidget {
  const NearbyShopsScreen({super.key});

  @override
  ConsumerState<NearbyShopsScreen> createState() => _NearbyShopsScreenState();
}

class _NearbyShopsScreenState extends ConsumerState<NearbyShopsScreen> {
  bool _loading = false;
  bool _permanentlyDenied = false;
  String? _error;
  Position? _position;
  List<NearbyPlace> _places = [];
  int _radius = 1000;

  Future<void> _scan() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final locationService = LocationService();
      final serviceEnabled = await locationService.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _error = 'Location services are disabled. Enable GPS and try again.';
          _loading = false;
        });
        return;
      }
      // Request location permission at runtime before scanning.
      final granted = await locationService.requestLocationPermission();
      if (!granted) {
        final permanentlyDenied = await locationService.isLocationPermanentlyDenied();
        setState(() {
          _permanentlyDenied = permanentlyDenied;
          _error = permanentlyDenied
              ? 'Location permission is permanently denied. Open app settings to enable it.'
              : 'Location permission is required to find nearby shops.';
          _loading = false;
        });
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 20),
      );
      final places = await ref.read(placesServiceProvider).nearby(
            position.latitude,
            position.longitude,
            radius: _radius,
          );
      if (!mounted) return;
      setState(() {
        _position = position;
        _places = places;
        _loading = false;
        if (places.isEmpty) {
          _error = 'No businesses found within ${(_radius / 1000).toStringAsFixed(1)} km.';
        }
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not scan nearby shops: $e';
        _loading = false;
      });
    }
  }

  void _import(NearbyPlace place) {
    // The add-lead form accepts a prefill bundle through GoRouter extra.
    context.push('/leads/new', extra: <String, dynamic>{
      'name': place.name,
      'address': place.address,
      'phone': place.phone,
      'category': place.category,
      'lat': place.lat,
      'lng': place.lng,
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nearby shops')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
        children: [
          const Text(
            'Find restaurants, groceries and pharmacies around you, then import them '
            'into your pipeline with one tap.',
            style: TextStyle(color: AppTheme.muted, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.radar, color: AppTheme.brand, size: 28),
                      SizedBox(width: 10),
                      Text('Scan radius',
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<int>(
                    segments: const [
                      ButtonSegment(value: 500, label: Text('500 m')),
                      ButtonSegment(value: 1000, label: Text('1 km')),
                      ButtonSegment(value: 2000, label: Text('2 km')),
                    ],
                    selected: {_radius},
                    onSelectionChanged: (values) =>
                        setState(() => _radius = values.first),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 56,
                    child: FilledButton.icon(
                      onPressed: _loading ? null : _scan,
                      icon: _loading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white),
                            )
                          : const Icon(Icons.my_location),
                      label: Text(_loading ? 'Locating…' : 'Scan nearby shops'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_position != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.gps_fixed, size: 18, color: AppTheme.success),
                const SizedBox(width: 6),
                Text(
                  'Your position: ${_position!.latitude.toStringAsFixed(5)}, '
                  '${_position!.longitude.toStringAsFixed(5)}',
                  style: const TextStyle(fontSize: 13, color: AppTheme.muted),
                ),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.accent.withOpacity(0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(_error!, style: const TextStyle(color: AppTheme.accent)),
            ),
            if (_permanentlyDenied) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: () => LocationService().openAppSettings(),
                  icon: const Icon(Icons.settings),
                  label: const Text('Open app settings'),
                ),
              ),
            ],
          ],
          const SizedBox(height: 24),
          SectionHeader(title: 'Discovered businesses'),
          const SizedBox(height: 8),
          if (_places.isEmpty)
            const EmptyState(
              icon: Icons.storefront_outlined,
              title: 'No results yet',
              message: 'Tap “Scan nearby shops” to discover businesses around you.',
            )
          else
            ..._places.map(
              (place) => Card(
                child: ListTile(
                  leading: CategoryAvatar(category: place.category),
                  title: Text(place.name,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(place.address),
                  trailing: SizedBox(
                    width: 64,
                    child: TextButton.icon(
                      onPressed: () => _import(place),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Import'),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
