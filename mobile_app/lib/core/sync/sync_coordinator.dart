import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/connectivity_monitor.dart';
import '../network/network_client.dart';

class SyncQueueItem {
  const SyncQueueItem({
    required this.taskId,
    required this.queuedAt,
  });

  final String taskId;
  final DateTime queuedAt;

  Map<String, dynamic> toJson() => {
        'task_id': taskId,
        'queued_at': queuedAt.toIso8601String(),
      };

  static SyncQueueItem? tryFromJson(Map<String, dynamic> json) {
    try {
      final id = json['task_id'] as String?;
      final ts = json['queued_at'] as String?;
      if (id == null || id.isEmpty || ts == null) return null;
      return SyncQueueItem(taskId: id, queuedAt: DateTime.parse(ts));
    } catch (_) {
      return null;
    }
  }
}

/// Coordinates non-blocking online sync, retry with exponential backoff,
/// duplicate in-flight request deduplication, and offline pending queue recovery.
class SyncCoordinator extends ChangeNotifier {
  SyncCoordinator({
    required this.connectivityMonitor,
    this.maxAttempts = 3,
    Duration Function(int attempt)? backoffBuilder,
    DateTime Function()? clock,
  })  : _backoffBuilder = backoffBuilder ??
            ((attempt) => Duration(seconds: 1 << (attempt - 1))),
        _clock = clock ?? DateTime.now {
    connectivityMonitor.addReconnectListener(_onConnectivityRestored);
  }

  static const String lastSyncKey = 'agrivision_last_sync_v3';
  static const String queueKey = 'agrivision_sync_queue_v1';
  static const int maxQueuedTasks = 10;

  final ConnectivityMonitor connectivityMonitor;
  final int maxAttempts;
  final Duration Function(int attempt) _backoffBuilder;
  final DateTime Function() _clock;

  final Map<String, Future<dynamic>> _inFlight = {};
  final Map<String, Future<void> Function()> _registeredHandlers = {};

  DateTime? _lastSuccessfulSyncAt;
  bool _syncing = false;
  String? _lastError;

  DateTime? get lastSuccessfulSyncAt => _lastSuccessfulSyncAt;
  bool get isSyncing => _syncing;
  String? get lastError => _lastError;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(lastSyncKey);
    if (raw != null) {
      _lastSuccessfulSyncAt = DateTime.tryParse(raw);
    }
    notifyListeners();
  }

  void registerReconnectHandler(String taskId, Future<void> Function() fn) {
    _registeredHandlers[taskId] = fn;
  }

  /// Deduplicates concurrent calls sharing [operationKey] and retries transient errors.
  Future<T> runDeduplicated<T>(
    String operationKey,
    Future<T> Function(CancelToken cancelToken) task, {
    CancelToken? cancelToken,
  }) {
    final existing = _inFlight[operationKey];
    if (existing != null) {
      return existing as Future<T>;
    }

    final future = _executeWithBackoff<T>(
      task,
      cancelToken: cancelToken,
    ).whenComplete(() {
      _inFlight.remove(operationKey);
    });
    _inFlight[operationKey] = future;
    return future;
  }

  Future<T> _executeWithBackoff<T>(
    Future<T> Function(CancelToken cancelToken) task, {
    CancelToken? cancelToken,
  }) async {
    final token = cancelToken ?? CancelToken();
    _syncing = true;
    _lastError = null;
    notifyListeners();

    try {
      for (var attempt = 1; attempt <= maxAttempts; attempt++) {
        if (token.isCancelled) {
          throw NetworkException(
            NetworkErrorKind.cancelled,
            'Sync operation cancelled',
          );
        }
        try {
          final result = await task(token);
          await _markSyncSucceeded();
          return result;
        } on NetworkException catch (e) {
          if (!e.isRetryable || attempt == maxAttempts || token.isCancelled) {
            _lastError = e.message;
            rethrow;
          }
          await Future<void>.delayed(_backoffBuilder(attempt));
        }
      }
      throw NetworkException(NetworkErrorKind.timeout, 'Exhausted retries');
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  Future<void> _markSyncSucceeded() async {
    final now = _clock();
    _lastSuccessfulSyncAt = now;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(lastSyncKey, now.toIso8601String());
  }

  Future<void> enqueueOfflineSync(String taskId) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getQueuedTasks();
    if (current.any((q) => q.taskId == taskId)) return;
    final next = [
      ...current,
      SyncQueueItem(taskId: taskId, queuedAt: _clock()),
    ];
    final trimmed = next.length > maxQueuedTasks
        ? next.sublist(next.length - maxQueuedTasks)
        : next;
    await prefs.setString(
      queueKey,
      jsonEncode(trimmed.map((e) => e.toJson()).toList()),
    );
  }

  Future<List<SyncQueueItem>> getQueuedTasks() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(queueKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw);
      if (list is! List<dynamic>) return const [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(SyncQueueItem.tryFromJson)
          .whereType<SyncQueueItem>()
          .toList();
    } catch (_) {
      await prefs.remove(queueKey);
      return const [];
    }
  }

  Future<int> drainQueue() async {
    final queued = await getQueuedTasks();
    if (queued.isEmpty) return 0;

    final remaining = <SyncQueueItem>[];
    var drained = 0;
    for (final item in queued) {
      final handler = _registeredHandlers[item.taskId];
      if (handler == null) {
        drained++;
        continue;
      }
      try {
        await handler();
        drained++;
      } catch (_) {
        remaining.add(item);
      }
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      queueKey,
      jsonEncode(remaining.map((e) => e.toJson()).toList()),
    );
    return drained;
  }

  Future<void> _onConnectivityRestored() async {
    await drainQueue();
  }

  @override
  void dispose() {
    connectivityMonitor.removeReconnectListener(_onConnectivityRestored);
    super.dispose();
  }
}
