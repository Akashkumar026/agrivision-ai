import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum ConnectionStatus {
  online,
  offline,
  checking,
}

abstract class ConnectivityProbe {
  Future<bool> hasInternetAccess();
}

/// Non-blocking DNS probe against public forecast host.
class DnsConnectivityProbe implements ConnectivityProbe {
  const DnsConnectivityProbe({
    this.host = 'api.open-meteo.com',
  });

  final String host;

  @override
  Future<bool> hasInternetAccess() async {
    try {
      final result = await InternetAddress.lookup(host);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}

/// Tracks online/offline transitions without blocking UI startup or leaking timers.
class ConnectivityMonitor extends ChangeNotifier {
  ConnectivityMonitor({
    ConnectivityProbe? probe,
    ConnectionStatus initialStatus = ConnectionStatus.offline,
    this.probeTimeout = const Duration(seconds: 2),
  })  : _probe = probe ?? const DnsConnectivityProbe(),
        _status = initialStatus;

  final ConnectivityProbe _probe;
  final Duration probeTimeout;
  ConnectionStatus _status;
  Future<bool>? _inFlightCheck;
  Timer? _activeTimer;
  Completer<bool>? _activeCompleter;
  bool _disposed = false;

  ConnectionStatus get status => _status;
  bool get isOnline => _status == ConnectionStatus.online;

  final List<Future<void> Function()> _reconnectListeners = [];

  void addReconnectListener(Future<void> Function() listener) {
    _reconnectListeners.add(listener);
  }

  void removeReconnectListener(Future<void> Function() listener) {
    _reconnectListeners.remove(listener);
  }

  /// Checks connectivity once (deduplicating concurrent calls).
  Future<bool> checkConnectivity({bool silentChecking = true}) {
    if (_disposed) return Future<bool>.value(false);
    if (_inFlightCheck != null) return _inFlightCheck!;
    _inFlightCheck = _runCheck(silentChecking: silentChecking).whenComplete(() {
      _inFlightCheck = null;
    });
    return _inFlightCheck!;
  }

  Future<bool> _runWithCancelableTimeout() {
    final completer = Completer<bool>();
    _activeCompleter = completer;
    _activeTimer = Timer(probeTimeout, () {
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    });
    _probe.hasInternetAccess().then((reachable) {
      _activeTimer?.cancel();
      _activeTimer = null;
      if (!completer.isCompleted) {
        completer.complete(reachable);
      }
    }).catchError((_) {
      _activeTimer?.cancel();
      _activeTimer = null;
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    });
    return completer.future.whenComplete(() {
      _activeTimer?.cancel();
      _activeTimer = null;
      if (identical(_activeCompleter, completer)) {
        _activeCompleter = null;
      }
    });
  }

  Future<bool> _runCheck({required bool silentChecking}) async {
    if (_disposed) return false;
    final wasOnline = _status == ConnectionStatus.online;
    if (!silentChecking) {
      _status = ConnectionStatus.checking;
      notifyListeners();
    }

    final reachable = await _runWithCancelableTimeout();
    if (_disposed) return false;

    final next = reachable ? ConnectionStatus.online : ConnectionStatus.offline;
    final changed = next != _status;
    _status = next;
    if (changed || !silentChecking) {
      notifyListeners();
    }
    if (!wasOnline && reachable) {
      for (final listener in List<Future<void> Function()>.from(_reconnectListeners)) {
        if (_disposed) break;
        await listener();
      }
    }
    return reachable;
  }

  @override
  void dispose() {
    _disposed = true;
    _activeTimer?.cancel();
    _activeTimer = null;
    if (_activeCompleter != null && !_activeCompleter!.isCompleted) {
      _activeCompleter!.complete(false);
    }
    _activeCompleter = null;
    super.dispose();
  }
}
