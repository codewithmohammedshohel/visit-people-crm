import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:permission_handler/permission_handler.dart' show Permission;

class LocationService {
  /// Returns true if location services are enabled on the device.
  Future<bool> isLocationServiceEnabled() => Geolocator.isLocationServiceEnabled();

  /// Requests location permission, returning true if granted.
  Future<bool> requestLocationPermission() async {
    final status = await Permission.locationWhenInUse.request();
    return status.isGranted;
  }

  /// Checks current permission without prompting.
  Future<bool> hasLocationPermission() async {
    final status = await Permission.locationWhenInUse.status;
    return status.isGranted;
  }

  /// Returns true if permission was permanently denied.
  Future<bool> isLocationPermanentlyDenied() async {
    final status = await Permission.locationWhenInUse.status;
    return status.isPermanentlyDenied;
  }

  Future<bool> openAppSettings() => ph.openAppSettings();
}
