import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

typedef Data = Map<String, dynamic>;

const apiAddress = String.fromEnvironment(
  'ONECARE_API_URL',
  defaultValue: 'https://onecare-pavanxml-api.onrender.com',
);

enum Workspace {
  customer('customer', 'Customer'),
  partner('partner', 'Service Partner'),
  employee('employee', 'Employee'),
  admin('admin', 'Admin');

  const Workspace(this.role, this.label);
  final String role;
  final String label;
}

class ApiError implements Exception {
  const ApiError(this.message, this.status);

  final String message;
  final int status;

  @override
  String toString() => message;
}

class OnecareApi {
  OnecareApi({this.baseUrl = apiAddress, http.Client? client})
    : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  String? token;

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (token != null) 'Authorization': 'Bearer $token',
  };

  Uri _uri(String path) => Uri.parse('$baseUrl/v1$path');

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Data? body,
  }) async {
    final request = http.Request(method, _uri(path))..headers.addAll(_headers);
    if (body != null) request.body = jsonEncode(body);
    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 75));
      final data = response.body.isEmpty ? null : jsonDecode(response.body);
      if (response.statusCode >= 400) {
        final message = data is Map ? data['message'] : null;
        throw ApiError(
          message is List
              ? message.join('\n')
              : (message?.toString() ?? 'Request failed'),
          response.statusCode,
        );
      }
      return data;
    } on FormatException {
      throw const ApiError(
        'ONECARE is restarting. Please try again shortly.',
        0,
      );
    } on TimeoutException {
      throw const ApiError(
        'ONECARE is taking longer than expected. Try again.',
        0,
      );
    } on http.ClientException {
      throw const ApiError(
        'Could not connect to ONECARE. Check your connection and try again.',
        0,
      );
    }
  }

  Future<Data> login(String email, String password, Workspace workspace) =>
      loginWithCode(email, password, workspace, null);

  Future<Data> loginWithCode(
    String email,
    String password,
    Workspace workspace,
    String? code,
  ) async {
    final result =
        await request(
              '/auth/login',
              method: 'POST',
              body: {
                'email': email.trim(),
                'password': password,
                'expectedRole': workspace.role,
                'code': ?code?.trim(),
              },
            )
            as Data;
    if (result['requiresOtp'] == true) {
      throw const ApiError('Enter your authenticator or recovery code.', 428);
    }
    token = result['token'] as String;
    return result['user'] as Data;
  }

  Future<Data> register(Data input) async {
    final result =
        await request('/auth/register', method: 'POST', body: input) as Data;
    token = result['token'] as String;
    return result['user'] as Data;
  }

  Future<List<Data>> list(String path) async =>
      (await request(path) as List<dynamic>).cast<Data>();

  Future<Data> get(String path) async => await request(path) as Data;

  Future<List<Data>> bookings({int page = 1}) async =>
      ((await get('/bookings?page=$page'))['items'] as List).cast<Data>();

  Future<Data> transition(
    Data item,
    String status, {
    String? assigneeId,
  }) async =>
      await request(
            '/bookings/${item['id']}/status',
            method: 'PATCH',
            body: {
              'status': status,
              'version': item['version'],
              'assigneeId': ?assigneeId,
              if (status == 'in_progress' && item['pickup_name'] != null)
                'pickupConfirmed': true,
            },
          )
          as Data;

  Stream<Data> events() async* {
    final client = http.Client();
    var cursor = '0';
    final header = _headers;
    try {
      while (token != null &&
          header['Authorization'] == _headers['Authorization']) {
        try {
          final request = http.Request(
            'GET',
            _uri('/events/bookings?after=$cursor'),
          )..headers.addAll(header);
          final response = await client
              .send(request)
              .timeout(const Duration(seconds: 75));
          if (response.statusCode == 401) return;
          if (response.statusCode == 200) {
            await for (final line
                in response.stream
                    .transform(utf8.decoder)
                    .transform(const LineSplitter())
                    .timeout(const Duration(seconds: 45))) {
              if (line.startsWith('id: ')) cursor = line.substring(4);
              if (line.startsWith('data: ')) {
                yield jsonDecode(line.substring(6)) as Data;
              }
            }
          } else {
            await response.stream.drain<void>();
          }
        } on TimeoutException {
          // Reconnect with the last committed cursor.
        } on http.ClientException {
          // Reconnect after a network interruption.
        }
        await Future<void>.delayed(const Duration(seconds: 3));
      }
    } finally {
      client.close();
    }
  }

  void close() => _client.close();
}

String requestKey() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = bytes[6] & 15 | 64;
  bytes[8] = bytes[8] & 63 | 128;
  final value = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-${value.substring(12, 16)}-${value.substring(16, 20)}-${value.substring(20)}';
}
