import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Lightweight connectivity probe that works fully offline-first (no extra plugin).
class ConnectivityService {
  Timer? _timer;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();
  bool _last = true;

  Stream<bool> get stream => _controller.stream;

  ConnectivityService() {
    _check();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _check());
  }

  Future<void> _check() async {
    bool online;
    try {
      final result = await InternetAddress.lookup('google.com').timeout(const Duration(seconds: 3));
      online = result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on Exception {
      online = false;
    }
    if (online != _last) {
      _last = online;
      if (!_controller.isClosed) _controller.add(online);
    }
  }

  bool get isOnline => _last;

  void dispose() {
    _timer?.cancel();
    _controller.close();
  }
}

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = ConnectivityService();
  ref.onDispose(service.dispose);
  return service;
});

final isOnlineProvider = StreamProvider<bool>((ref) {
  return ref.watch(connectivityServiceProvider).stream;
});
