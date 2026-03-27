import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:mocktail/mocktail.dart';
import 'package:pretty_dio_clean_logger/pretty_dio_clean_logger.dart';

// --------------------
// Mock Classes
// --------------------

class MockRequestHandler extends Mock implements RequestInterceptorHandler {}
class MockResponseHandler extends Mock implements ResponseInterceptorHandler {}
class MockErrorHandler extends Mock implements ErrorInterceptorHandler {}

// --------------------
// Fake Classes for mocktail null-safety
// --------------------

class ResponseFake extends Fake implements Response<dynamic> {}
class DioExceptionFake extends Fake implements DioException {}

// --------------------
// Log Collector
// --------------------

List<String> logs = [];

void testLogger(Object object) {
  logs.add(object.toString());
}

// --------------------
// Test Entry Point
// --------------------

void main() {
  setUpAll(() {
    // Required for mocktail any() calls
    registerFallbackValue(RequestOptions(path: '/'));
    registerFallbackValue(ResponseFake());
    registerFallbackValue(DioExceptionFake());
  });

  setUp(() {
    logs.clear();
  });

  // =========================================================
  // onRequest Tests
  // =========================================================
  group('onRequest', () {
    late PrettyDioCleanLogger logger;
    late MockRequestHandler handler;

    setUp(() {
      handler = MockRequestHandler();

      logger = PrettyDioCleanLogger(
        logPrint: testLogger,
        request: true,
        requestHeader: true,
        requestBody: true,
      );

      when(() => handler.next(any())).thenReturn(null);
    });

    test('logs request info correctly', () {
      final options = RequestOptions(
        path: '/test',
        method: 'POST',
        data: {'name': 'Raihan'},
        queryParameters: {'page': 1},
        headers: {'Authorization': 'Bearer token'},
      );

      logger.onRequest(options, handler);

      final output = logs.join('\n');

      expect(output, contains('Request │ POST'));
      expect(output, contains('/test'));
      expect(output, contains('Raihan'));
      expect(output, contains('Authorization'));
      expect(output, contains('page'));
    });

    test('does not log when disabled', () {
      logger = PrettyDioCleanLogger(logPrint: testLogger, enabled: false);

      final options = RequestOptions(path: '/test');

      logger.onRequest(options, handler);

      expect(logs.isEmpty, true);
    });
  });

  // =========================================================
  // onResponse Tests
  // =========================================================
  group('onResponse', () {
    late PrettyDioCleanLogger logger;
    late MockResponseHandler handler;

    setUp(() {
      handler = MockResponseHandler();

      logger = PrettyDioCleanLogger(
        logPrint: testLogger,
        responseBody: true,
        responseHeader: true,
      );

      when(() => handler.next(any())).thenReturn(null);
    });

    test('logs response correctly', () {
      final response = Response(
        requestOptions: RequestOptions(path: '/response', method: 'GET'),
        data: {'success': true},
        statusCode: 200,
        statusMessage: 'OK',
      );

      logger.onResponse(response, handler);

      final output = logs.join('\n');

      expect(output, contains('Response │ GET'));
      expect(output, contains('200'));
      expect(output, contains('success'));
    });

    test('handles list response', () {
      final response = Response(
        requestOptions: RequestOptions(path: '/list'),
        data: [1, 2, 3],
        statusCode: 200,
      );

      logger.onResponse(response, handler);

      final output = logs.join('\n');

      expect(output, contains('['));
      expect(output, contains('1'));
      expect(output, contains('2'));
    });
  });

  // =========================================================
  // onError Tests
  // =========================================================
  group('onError', () {
    late PrettyDioCleanLogger logger;
    late MockErrorHandler handler;

    setUp(() {
      handler = MockErrorHandler();

      logger = PrettyDioCleanLogger(logPrint: testLogger, error: true);

      when(() => handler.next(any())).thenReturn(null);
    });

    test('logs DioException (badResponse)', () {
      final requestOptions = RequestOptions(path: '/error');

      final response = Response(
        requestOptions: requestOptions,
        statusCode: 400,
        statusMessage: 'Bad Request',
        data: {'message': 'Invalid'},
      );

      final error = DioException(
        requestOptions: requestOptions,
        response: response,
        type: DioExceptionType.badResponse,
      );

      logger.onError(error, handler);

      final output = logs.join('\n');

      expect(output, contains('DioError'));
      expect(output, contains('400'));
      expect(output, contains('Invalid'));
    });

    test('logs non-response error', () {
      final requestOptions = RequestOptions(path: '/timeout');

      final error = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.connectionTimeout,
        message: 'Connection timeout',
      );

      logger.onError(error, handler);

      final output = logs.join('\n');

      expect(output, contains('DioError'));
      expect(output, contains('connectionTimeout'));
    });
  });

  // =========================================================
  // Filter Tests
  // =========================================================
  group('filter', () {
    late PrettyDioCleanLogger logger;
    late MockRequestHandler handler;

    setUp(() {
      handler = MockRequestHandler();

      logger = PrettyDioCleanLogger(
        logPrint: testLogger,
        filter: (options, args) => false,
      );

      when(() => handler.next(any())).thenReturn(null);
    });

    test('blocks logging when filter returns false', () {
      final options = RequestOptions(path: '/blocked');

      logger.onRequest(options, handler);

      expect(logs.isEmpty, true);
    });
  });

  // =========================================================
  // Extra Coverage Tests
  // =========================================================
  group('extra cases', () {
    late PrettyDioCleanLogger logger;
    late MockResponseHandler handler;

    setUp(() {
      handler = MockResponseHandler();

      logger = PrettyDioCleanLogger(logPrint: testLogger, responseBody: true);

      when(() => handler.next(any())).thenReturn(null);
    });

    test('handles string response', () {
      final response = Response(
        requestOptions: RequestOptions(path: '/string'),
        data: 'Hello World',
        statusCode: 200,
      );

      logger.onResponse(response, handler);

      final output = logs.join('\n');

      expect(output, contains('Hello World'));
    });

    test('handles Uint8List response', () {
      final response = Response(
        requestOptions: RequestOptions(path: '/bytes'),
        data: Uint8List.fromList([1, 2, 3, 4, 5]),
        statusCode: 200,
      );

      logger.onResponse(response, handler);

      final output = logs.join('\n');

      expect(output, contains('1'));
      expect(output, contains('5'));
    });
  });
}