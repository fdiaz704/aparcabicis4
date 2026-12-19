// test/support/api_doubles.dart

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import 'package:aparcabicis4/services/api_client.dart';
import 'package:aparcabicis4/services/token_store.dart';

/// Tokens en memoria: los tests no tienen Keychain ni Keystore.
class InMemoryTokenStore implements TokenStore {
  InMemoryTokenStore({this.accessToken, this.refreshToken});

  String? accessToken;
  String? refreshToken;

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<void> clear() async {
    accessToken = null;
    refreshToken = null;
  }
}

/// Una petición tal y como salió hacia el servidor.
class RecordedRequest {
  RecordedRequest(RequestOptions options)
      : method = options.method,
        path = options.uri.path,
        query = options.uri.queryParameters,
        body = options.data,
        authorization = options.headers['Authorization'] as String?;

  final String method;
  final String path;
  final Map<String, String> query;
  final Object? body;
  final String? authorization;

  @override
  String toString() => '$method $path';
}

/// Respuesta que da el servidor de mentira a una petición.
class StubResponse {
  const StubResponse(this.status, [this.body, this.headers = const {}]);

  /// Error con la forma del contrato: `{"error": {"code", "message"}}`.
  StubResponse.error(this.status, String code, [String message = 'mensaje'])
      : body = {
          'error': {'code': code, 'message': message},
        },
        headers = const {};

  final int status;
  final Object? body;
  final Map<String, String> headers;
}

typedef StubHandler = FutureOr<StubResponse> Function(RecordedRequest request);

/// Servidor de mentira enchufado a Dio: apunta cada petición y contesta lo que
/// diga el test. Lanzar [DioException] desde el handler simula un fallo de red.
class StubAdapter implements HttpClientAdapter {
  StubAdapter(this.handler);

  StubHandler handler;

  final List<RecordedRequest> requests = [];

  /// Peticiones a una ruta concreta, en orden.
  List<RecordedRequest> to(String path) =>
      requests.where((r) => r.path == path).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = RecordedRequest(options);
    requests.add(request);

    final response = await handler(request);
    final hasBody = response.body != null;

    return ResponseBody.fromString(
      hasBody ? jsonEncode(response.body) : '',
      response.status,
      headers: {
        if (hasBody) Headers.contentTypeHeader: [Headers.jsonContentType],
        for (final entry in response.headers.entries) entry.key: [entry.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// URL base de los tests, con prefijo de ruta como en producción (/api/v1).
const String kTestBaseUrl = 'https://api.test/api/v1';

/// Cliente de la API contra un [StubAdapter].
ApiClient stubbedClient(StubAdapter adapter, InMemoryTokenStore tokens) {
  final dio = Dio()..httpClientAdapter = adapter;
  return ApiClient(baseUrl: kTestBaseUrl, tokens: tokens, dio: dio);
}

/// Fallo de transporte: la petición no llega a tener respuesta.
DioException networkFailure(
  RecordedRequest request, {
  DioExceptionType type = DioExceptionType.connectionError,
}) {
  return DioException(
    requestOptions: RequestOptions(path: request.path),
    type: type,
  );
}
