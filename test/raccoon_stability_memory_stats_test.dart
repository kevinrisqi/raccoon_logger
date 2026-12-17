import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raccoon/model/raccoon_http_call.dart';
import 'package:raccoon/model/raccoon_http_error.dart';
import 'package:raccoon/model/raccoon_http_request.dart';
import 'package:raccoon/model/raccoon_http_response.dart';
import 'package:raccoon/raccoon_interceptor.dart';
import 'package:raccoon/raccoon_service.dart';
import 'package:raccoon/utils/raccoon_parser.dart';
import 'package:raccoon/view/components/raccoon_headers_widget.dart';
import 'package:raccoon/view/components/raccoon_summary_header.dart';
import 'package:raccoon/view/raccoon_detail_view.dart';
import 'package:raccoon/view/raccoon_stats_view.dart';
import 'package:raccoon/view/raccoon_view.dart';

class _TrackingRequestHandler extends RequestInterceptorHandler {
  bool nextCalled = false;

  @override
  void next(RequestOptions requestOptions) {
    nextCalled = true;
  }
}

class _TrackingResponseHandler extends ResponseInterceptorHandler {
  bool nextCalled = false;

  @override
  void next(Response response) {
    nextCalled = true;
  }
}

class _TrackingErrorHandler extends ErrorInterceptorHandler {
  bool nextCalled = false;

  @override
  void next(DioException error) {
    nextCalled = true;
  }
}

class _ThrowingToString {
  @override
  String toString() => throw StateError('boom in toString');
}

void main() {
  setUp(() {
    RaccoonService().clearCalls();
  });

  tearDown(() {
    RaccoonService().clearCalls();
  });

  group('RaccoonParser.generateCurlCommand', () {
    test('handles non-JSON-encodable objects in Map without throwing', () {
      final options = RequestOptions(
        path: 'https://example.com/test',
        method: 'POST',
        data: {'createdAt': DateTime(2026, 1, 1), 'name': 'raccoon'},
      );

      final curl = RaccoonParser.generateCurlCommand(options);

      expect(curl, contains('curl -X POST'));
      expect(curl, contains('https://example.com/test'));
      expect(curl, contains('raccoon'));
    });
  });

  group('RaccoonService', () {
    test('addResponse sets loading to false', () async {
      final service = RaccoonService();
      service.addCall(RaccoonHttpCall(id: 101, loading: true));

      await service.addResponse(
        RaccoonHttpResponse(status: 200, body: 'ok'),
        101,
      );

      expect(service.calls.single.loading, isFalse);
      expect(service.calls.single.response?.status, 200);
    });

    test('addError sets loading to false', () async {
      final service = RaccoonService();
      service.addCall(RaccoonHttpCall(id: 102, loading: true));

      await service.addError(
        RaccoonHttpError(error: 'network failure'),
        102,
      );

      expect(service.calls.single.loading, isFalse);
      expect(service.calls.single.error?.error, 'network failure');
    });

    test('addCall caps stored calls at maxCalls and drops oldest first', () {
      final service = RaccoonService();
      for (var i = 0; i < RaccoonService.maxCalls + 10; i++) {
        service.addCall(RaccoonHttpCall(id: i));
      }

      expect(service.calls.length, RaccoonService.maxCalls);
      expect(service.calls.first.id, 10);
      expect(service.calls.last.id, RaccoonService.maxCalls + 9);
    });
  });

  group('RaccoonInterceptor', () {
    test('onRequest adds call even when Map body is not JSON-encodable', () {
      final interceptor = RaccoonInterceptor();
      final options = RequestOptions(
        path: 'https://example.com/items',
        method: 'POST',
        data: {'when': DateTime(2026, 5, 1)},
      );
      final handler = _TrackingRequestHandler();

      interceptor.onRequest(options, handler);

      expect(handler.nextCalled, isTrue);
      expect(RaccoonService().calls, hasLength(1));
      expect(RaccoonService().calls.single.id, options.hashCode);
    });

    test('onResponse fallback updates call when response capture throws', () {
      final interceptor = RaccoonInterceptor();
      final options = RequestOptions(path: 'https://example.com/bad-body');
      RaccoonService().addCall(RaccoonHttpCall(id: options.hashCode));

      final response = Response(
        requestOptions: options,
        statusCode: 200,
        data: _ThrowingToString(),
      );
      final handler = _TrackingResponseHandler();

      interceptor.onResponse(response, handler);

      expect(handler.nextCalled, isTrue);
      final call = RaccoonService().calls.single;
      expect(call.loading, isFalse);
      expect(call.response?.status, 200);
      expect(
        call.response?.body.toString(),
        contains('Failed to capture response:'),
      );
    });

    test('onError records stackTrace, sets status -1, and calls handler.next',
        () {
      final interceptor = RaccoonInterceptor();
      final options = RequestOptions(path: 'https://example.com/fail');
      RaccoonService().addCall(RaccoonHttpCall(id: options.hashCode));

      final trace = StackTrace.current;
      final err = DioException(
        requestOptions: options,
        type: DioExceptionType.connectionTimeout,
        stackTrace: trace,
      );
      final handler = _TrackingErrorHandler();

      interceptor.onError(err, handler);

      expect(handler.nextCalled, isTrue);
      final call = RaccoonService().calls.single;
      expect(call.loading, isFalse);
      expect(call.error?.stackTrace, trace);
      expect(call.response?.status, -1);
    });

    test(
        'onError uses err.requestOptions.hashCode even if response has different RequestOptions',
        () {
      final interceptor = RaccoonInterceptor();
      final errOptions = RequestOptions(path: 'https://example.com/original');
      final responseOptions = RequestOptions(path: 'https://example.com/other');
      RaccoonService().addCall(RaccoonHttpCall(id: errOptions.hashCode));

      final err = DioException(
        requestOptions: errOptions,
        response: Response(
          requestOptions: responseOptions,
          statusCode: 502,
          data: 'Bad Gateway',
        ),
      );
      final handler = _TrackingErrorHandler();

      interceptor.onError(err, handler);

      expect(handler.nextCalled, isTrue);
      final call = RaccoonService().calls.single;
      expect(call.loading, isFalse);
      expect(call.response?.status, 502);
      expect(call.error, isNotNull);
    });

    test('onError always calls handler.next even when response body throws',
        () {
      final interceptor = RaccoonInterceptor();
      final options = RequestOptions(path: 'https://example.com/throw-err');
      RaccoonService().addCall(RaccoonHttpCall(id: options.hashCode));

      final err = DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 500,
          data: _ThrowingToString(),
        ),
      );
      final handler = _TrackingErrorHandler();

      interceptor.onError(err, handler);

      expect(handler.nextCalled, isTrue);
      expect(RaccoonService().calls.single.loading, isFalse);
    });
  });

  group('RaccoonStatsView', () {
    testWidgets('counts each error call once without double-counting',
        (tester) async {
      final service = RaccoonService();
      service.addCall(
        RaccoonHttpCall(
          id: 1,
          method: 'GET',
          endpoint: '/err-with-500',
          response: RaccoonHttpResponse(status: 500),
          error: RaccoonHttpError(error: '500 Internal Server Error'),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: RaccoonStatsView(service: service)),
      );

      expect(find.text('100.0%'), findsOneWidget);
      expect(find.text('0.0%'), findsOneWidget);
    });

    testWidgets('calculates mixed success and error rates accurately',
        (tester) async {
      final service = RaccoonService();
      service.addCall(
        RaccoonHttpCall(
          id: 1,
          method: 'GET',
          endpoint: '/ok',
          response: RaccoonHttpResponse(status: 200),
        ),
      );
      service.addCall(
        RaccoonHttpCall(
          id: 2,
          method: 'POST',
          endpoint: '/server-err',
          response: RaccoonHttpResponse(status: 500),
          error: RaccoonHttpError(error: '500'),
        ),
      );
      service.addCall(
        RaccoonHttpCall(
          id: 3,
          method: 'GET',
          endpoint: '/network-err',
          response: RaccoonHttpResponse(status: -1),
          error: RaccoonHttpError(error: 'timeout'),
        ),
      );
      service.addCall(
        RaccoonHttpCall(
          id: 4,
          method: 'DELETE',
          endpoint: '/not-found',
          response: RaccoonHttpResponse(status: 404),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: RaccoonStatsView(service: service)),
      );

      expect(find.text('25.0%'), findsOneWidget);
      expect(find.text('75.0%'), findsOneWidget);
    });
  });

  group('UI null safety, controller lifecycle, and loading tap', () {
    testWidgets(
        'RaccoonHeadersWidget renders with null request/response and disposes cleanly',
        (tester) async {
      final call = RaccoonHttpCall(
        id: 1,
        method: 'GET',
        endpoint: '/pending',
        uri: 'https://example.com/pending',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RaccoonHeadersWidget(call: call),
          ),
        ),
      );

      expect(find.text('https://example.com/pending'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);

      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    });

    testWidgets(
        'RaccoonDetailView renders with null request/response and copy FAB does not crash',
        (tester) async {
      final call = RaccoonHttpCall(
        id: 2,
        method: 'GET',
        endpoint: '/loading',
        uri: 'https://example.com/loading',
      );

      await tester.pumpWidget(
        MaterialApp(home: RaccoonDetailView(call: call)),
      );

      expect(find.text('HTTP Call Detail'), findsOneWidget);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pump();
    });

    testWidgets('RaccoonView allows tapping a loading call to open detail',
        (tester) async {
      final service = RaccoonService();
      service.addCall(
        RaccoonHttpCall(
          id: 3,
          method: 'GET',
          endpoint: '/in-flight',
          server: 'example.com',
          uri: 'https://example.com/in-flight',
          request: RaccoonHttpRequest(curl: 'curl -X GET "https://example.com/in-flight"'),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(home: RaccoonView(service: service)),
      );

      await tester.tap(find.text('GET /in-flight'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('HTTP Call Detail'), findsOneWidget);
    });

    test('onResponse records binary Uint8List summary without calling toString',
        () {
      final service = RaccoonService();
      final interceptor = RaccoonInterceptor();
      final options = RequestOptions(path: 'https://example.com/file.pdf');
      final reqHandler = _TrackingRequestHandler();
      final resHandler = _TrackingResponseHandler();

      interceptor.onRequest(options, reqHandler);
      final bytes = Uint8List.fromList([1, 2, 3, 4, 5]);
      interceptor.onResponse(
        Response(requestOptions: options, statusCode: 200, data: bytes),
        resHandler,
      );

      expect(resHandler.nextCalled, isTrue);
      final call = service.calls.single;
      expect(call.response?.status, 200);
      expect(call.response?.size, 5);
      expect(call.response?.body, '<binary 5 bytes>');
    });

    testWidgets(
        'RaccoonSummaryHeader displays LOADING instead of ERROR when call is in-flight',
        (tester) async {
      final call = RaccoonHttpCall(
        id: 4,
        method: 'POST',
        endpoint: '/pending',
        uri: 'https://example.com/pending',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RaccoonSummaryHeader(call: call),
          ),
        ),
      );

      expect(find.text('LOADING • POST'), findsOneWidget);
      expect(find.text('ERROR • POST'), findsNothing);
    });
  });
}
