import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import '../../../core/utils/phone_utils.dart';
// Note: Requires Google Places API integration logic

class NearbyShopsScreen extends ConsumerStatefulWidget {
  const NearbyShopsScreen({super.key});

  @override
  ConsumerState<NearbyShopsScreen> createState() => _NearbyShopsScreenState();
}

class _NearbyShopsScreenState extends ConsumerState<NearbyShopsScreen> {
  bool _isLoading = false;

  Future<void> _scanNearby() async {
    setState(() => _isLoading = true);
    
    // 1. Check Permissions
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
      // 2. Get Position
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high
      );
      
      // 3. Call Google Places Nearby Search API
      // In a production app, pass position.latitude, position.longitude to your backend
      // or use a secure client-side API call.
      debugPrint("Searching near: ${position.latitude}, ${position.longitude}");
    }
    
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Scan Nearby Shops")),
      body: Center(
        child: _isLoading 
            ? const CircularProgressIndicator() 
            : ElevatedButton.icon(
                onPressed: _scanNearby,
                icon: const Icon(Icons.radar),
                label: const Text("Scan 500m Radius"),
              ),
      ),
    );
  }
}
