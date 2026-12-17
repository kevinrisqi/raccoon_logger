import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:raccoon/model/raccoon_form_data_field.dart';
import 'package:raccoon/model/raccoon_http_call.dart';
import 'package:raccoon/model/raccoon_http_error.dart';
import 'package:raccoon/model/raccoon_http_form_data_file.dart';
import 'package:raccoon/model/raccoon_http_request.dart';
import 'package:raccoon/model/raccoon_http_response.dart';
import 'package:raccoon/raccoon_adapter.dart';
import 'package:raccoon/utils/raccoon_parser.dart';

class RaccoonInterceptor extends InterceptorsWrapper with RaccoonAdapter {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    try {
      final call = RaccoonHttpCall(id: options.hashCode);
      var request = RaccoonHttpRequest();

      final uri = options.uri;

      var path = options.uri.path;

      if (path.isEmpty) {
        path = '/';
      }

      final dynamic data = options.data;

      if (data == null) {
        request = request.copyWith(size: 0, body: "");
      } else {
        if (data is FormData) {
          request = request.copyWith(body: "Form Data");

          if (data.fields.isNotEmpty == true) {
            final fields = <RaccoonFormDataField>[];
            for (var entry in data.fields) {
              fields.add(RaccoonFormDataField(entry.key, entry.value));
            }

            request = request.copyWith(formDataFields: fields);
          }

          if (data.files.isNotEmpty == true) {
            final files = <RaccoonHttpFormDataFile>[];
            for (var entry in data.files) {
              files.add(
                RaccoonHttpFormDataFile(
                  entry.value.filename,
                  entry.value.contentType.toString(),
                  entry.value.length,
                ),
              );
            }

            request = request.copyWith(formDataFiles: files);
          }
        } else {
          request = request.copyWith(
            size: utf8.encode(data.toString()).length,
            body: data,
          );
        }
      }

      request = request.copyWith(
        time: DateTime.now(),
        headers: RaccoonParser.parseHeaders(headers: options.headers),
        contentType: options.contentType.toString(),
        queryParameters: uri.queryParameters,
        curl: RaccoonParser.generateCurlCommand(options),
      );

      var seed = call.copyWith(
        method: options.method,
        endpoint: path,
        server: uri.host,
        client: "Dio",
        uri: options.uri.toString(),
        secure: uri.scheme == 'https',
        request: request,
      );

      service.addCall(seed);
    } catch (e) {
      debugPrint("ERROR ON REQUEST $e");
    }

    return handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    try {
      final extracted = _extractBodyAndSize(response.data);
      var httpResponse = RaccoonHttpResponse(
        body: extracted.body,
        size: extracted.size,
      );

      final headers = <String, String>{};

      response.headers.forEach((header, values) {
        headers[header] = values.toString();
      });

      httpResponse = httpResponse.copyWith(
        status: response.statusCode,
        time: DateTime.now(),
        headers: headers,
      );

      service.addResponse(httpResponse, response.requestOptions.hashCode);
    } catch (e) {
      debugPrint("ERROR ON RESPONSE $e");
      try {
        service.addResponse(
          RaccoonHttpResponse(
            status: response.statusCode ?? -1,
            body: "Failed to capture response: $e",
          ),
          response.requestOptions.hashCode,
        );
      } catch (_) {}
    }

    return handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    try {
      final requestId = err.requestOptions.hashCode;
      final httpError = RaccoonHttpError(
        error: err.toString(),
        stackTrace: err.stackTrace,
      );

      service.addError(httpError, requestId);

      var httpResponse = RaccoonHttpResponse(
        time: DateTime.now(),
      );

      final response = err.response;
      if (response == null) {
        httpResponse = httpResponse.copyWith(
          status: -1,
        );
        service.addResponse(httpResponse, requestId);
      } else {
        final extracted = _extractBodyAndSize(response.data);
        httpResponse = httpResponse.copyWith(
          status: response.statusCode,
          body: extracted.body,
          size: extracted.size,
        );

        final headers = <String, String>{};

        response.headers.forEach((header, values) {
          headers[header] = values.toString();
        });

        httpResponse = httpResponse.copyWith(
          headers: headers,
        );

        service.addResponse(
          httpResponse,
          requestId,
        );
      }
    } catch (e) {
      debugPrint("ERROR ON ERROR $e");
      try {
        service.addResponse(
          RaccoonHttpResponse(
            status: err.response?.statusCode ?? -1,
            body: "Failed to capture error: $e",
          ),
          err.requestOptions.hashCode,
        );
      } catch (_) {}
    }

    return handler.next(err);
  }

  static ({dynamic body, int size}) _extractBodyAndSize(dynamic data) {
    if (data == null) {
      return (body: "", size: 0);
    }
    if (data is List<int>) {
      return (body: "<binary ${data.length} bytes>", size: data.length);
    }
    return (body: data, size: utf8.encode(data.toString()).length);
  }
}
