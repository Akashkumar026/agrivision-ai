import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Cooperative cancellation token for outbound network calls.
class CancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final cb in List<void Function()>.from(_listeners)) {
      cb();
    }
    _listeners.clear();
  }

  void addListener(void Function() cb) {
    if (_cancelled) {
      cb();
      return;
    }
    _listeners.add(cb);
  }
}

enum NetworkErrorKind {
  offline,
  timeout,
  cancelled,
  insecureProtocol,
  httpError,
  malformedPayload,
}

class NetworkException implements Exception {
  NetworkException(
    this.kind,
    this.message, {
    this.statusCode,
  });

  final NetworkErrorKind kind;
  final String message;
  final int? statusCode;

  bool get isRetryable =>
      kind == NetworkErrorKind.timeout ||
      (kind == NetworkErrorKind.httpError &&
          statusCode != null &&
          statusCode! >= 500);

  @override
  String toString() => 'NetworkException($kind, $statusCode): $message';
}

class HttpJsonResponse {
  const HttpJsonResponse({
    required this.statusCode,
    required this.jsonBody,
    required this.rawLength,
  });

  final int statusCode;
  final Map<String, dynamic> jsonBody;
  final int rawLength;
}

abstract class HttpTransport {
  Future<HttpJsonResponse> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 10),
    CancelToken? cancelToken,
  });
}

/// HTTPS-enforcing HTTP client built on `dart:io` HttpClient with cancellation and timeouts.
class DartIoHttpTransport implements HttpTransport {
  DartIoHttpTransport({this.allowInsecureLocalhost = true});

  final bool allowInsecureLocalhost;

  @override
  Future<HttpJsonResponse> getJson(
    Uri uri, {
    Duration timeout = const Duration(seconds: 10),
    CancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw NetworkException(NetworkErrorKind.cancelled, 'Request cancelled');
    }

    final isLocalHttp = uri.scheme == 'http' &&
        allowInsecureLocalhost &&
        (uri.host == 'localhost' ||
            uri.host == '127.0.0.1' ||
            uri.host == '10.0.2.2');
    if (uri.scheme != 'https' && !isLocalHttp) {
      throw NetworkException(
        NetworkErrorKind.insecureProtocol,
        'Only HTTPS URLs are permitted for online requests.',
      );
    }

    final client = HttpClient()..connectionTimeout = timeout;
    HttpClientRequest? activeReq;
    cancelToken?.addListener(() {
      try {
        activeReq?.abort();
      } catch (_) {}
      client.close(force: true);
    });

    try {
      activeReq = await client.getUrl(uri).timeout(timeout);
      activeReq.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await activeReq.close().timeout(timeout);
      final rawString =
          await response.transform(utf8.decoder).join().timeout(timeout);

      if (cancelToken?.isCancelled ?? false) {
        throw NetworkException(NetworkErrorKind.cancelled, 'Request cancelled');
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw NetworkException(
          NetworkErrorKind.httpError,
          'HTTP ${response.statusCode}',
          statusCode: response.statusCode,
        );
      }

      final decoded = jsonDecode(rawString);
      if (decoded is! Map<String, dynamic>) {
        throw NetworkException(
          NetworkErrorKind.malformedPayload,
          'Expected JSON object from server.',
        );
      }
      return HttpJsonResponse(
        statusCode: response.statusCode,
        jsonBody: decoded,
        rawLength: rawString.length,
      );
    } on NetworkException {
      rethrow;
    } on TimeoutException {
      throw NetworkException(NetworkErrorKind.timeout, 'Request timed out');
    } on SocketException catch (e) {
      if (cancelToken?.isCancelled ?? false) {
        throw NetworkException(NetworkErrorKind.cancelled, 'Request cancelled');
      }
      throw NetworkException(
        NetworkErrorKind.offline,
        'Network unreachable: ${e.message}',
      );
    } on FormatException catch (e) {
      throw NetworkException(
        NetworkErrorKind.malformedPayload,
        'Invalid JSON payload: ${e.message}',
      );
    } on HttpException catch (e) {
      if (cancelToken?.isCancelled ?? false) {
        throw NetworkException(NetworkErrorKind.cancelled, 'Request cancelled');
      }
      throw NetworkException(NetworkErrorKind.httpError, e.message);
    } finally {
      client.close(force: true);
    }
  }
}
