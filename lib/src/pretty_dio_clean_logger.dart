import 'dart:developer' as developer;
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

const _timeStampKey = '_pdl_timeStamp_';

/// A pretty clean logger for Dio
/// it will print request/response info with a pretty format
/// and also can filter the request/response by [RequestOptions]
///
/// Behavior:
/// - In DEBUG mode   → uses dart:developer log() via StringBuffer (grouped output)
/// - In RELEASE mode → uses debugPrint() directly (line by line)
///
/// Use [enableLogOnRelease] to control whether logs appear in release mode.
class PrettyDioCleanLogger extends Interceptor {
  /// Print request [Options]
  final bool request;

  /// Print request header [Options.headers]
  final bool requestHeader;

  /// Print request data [Options.data]
  final bool requestBody;

  /// Print [Response.data]
  final bool responseBody;

  /// Print [Response.headers]
  final bool responseHeader;

  /// Print error message
  final bool error;

  /// InitialTab count to logPrint json response
  static const int kInitialTab = 1;

  /// 1 tab length
  static const String tabStep = '    ';

  /// Print compact json response
  final bool compact;

  /// Width size per logPrint
  final int maxWidth;

  /// Size in which the Uint8List will be split
  static const int chunkSize = 20;

  /// Custom log printer; if provided, overrides the default logging behavior
  /// for both debug and release modes.
  /// In flutter, you'd better use debugPrint.
  /// you can also write log in a file.
  final void Function(Object object)? logPrint;

  /// Filter request/response by [RequestOptions]
  final bool Function(RequestOptions options, FilterArgs args)? filter;

  /// Enable logPrint
  final bool enabled;

  /// Controls whether logs are shown in RELEASE mode.
  /// - true  → logs will appear in release mode (using debugPrint)
  /// - false → logs will be completely silent in release mode
  ///
  /// In DEBUG mode, this parameter has no effect — logs always show.
  final bool enableLogOnRelease;

  /// Default constructor
  PrettyDioCleanLogger({
    this.request = true,
    this.requestHeader = false,
    this.requestBody = false,
    this.responseHeader = false,
    this.responseBody = true,
    this.error = true,
    this.maxWidth = 120,
    this.compact = true,
    this.logPrint,
    this.filter,
    this.enabled = true,
    this.enableLogOnRelease = true,
  });

  // StringBuffer used only in DEBUG mode for grouped output
  final _buffer = StringBuffer();

  /// Internal log method.
  /// - If [logPrint] is provided → always use it (custom behavior)
  /// - If DEBUG mode             → buffer the message (flushed later via dart:developer log)
  /// - If RELEASE mode           → print immediately with debugPrint
  void _log(Object object) {
    if (logPrint != null) {
      logPrint!(object);
      return;
    }

    if (kDebugMode) {
      // DEBUG: collect into buffer, flushed as one grouped log
      _buffer.writeln(object.toString());
    } else {
      // RELEASE: print directly with debugPrint (dart:developer won't work here)
      debugPrint(object.toString());
    }
  }

  /// Flushes the buffer using dart:developer log() — only called in DEBUG mode.
  /// dart:developer log() groups output nicely in the IDE console.
  void _flush() {
    if (!kDebugMode) return; // release mode doesn't use buffer
    if (_buffer.isEmpty) return;
    developer.log(_buffer.toString());
    _buffer.clear();
  }

  /// Master guard: checks both [enabled] and [enableLogOnRelease]
  bool get _shouldLog {
    if (!enabled) return false;
    if (!kDebugMode && !enableLogOnRelease) return false;
    return true;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final extra = Map.of(options.extra);
    options.extra[_timeStampKey] = DateTime.timestamp().millisecondsSinceEpoch;

    if (!_shouldLog ||
        (filter != null &&
            !filter!(options, FilterArgs(false, options.data)))) {
      handler.next(options);
      _flush();
      return;
    }

    if (request) {
      _printRequestHeader(options);
    }
    if (requestHeader) {
      _printMapAsTable(options.queryParameters, header: 'Query Parameters');
      final requestHeaders = <String, dynamic>{};
      requestHeaders.addAll(options.headers);
      if (options.contentType != null) {
        requestHeaders['contentType'] = options.contentType?.toString();
      }
      requestHeaders['responseType'] = options.responseType.toString();
      requestHeaders['followRedirects'] = options.followRedirects;
      if (options.connectTimeout != null) {
        requestHeaders['connectTimeout'] = options.connectTimeout?.toString();
      }
      if (options.receiveTimeout != null) {
        requestHeaders['receiveTimeout'] = options.receiveTimeout?.toString();
      }
      _printMapAsTable(requestHeaders, header: 'Headers');
      _printMapAsTable(extra, header: 'Extras');
    }
    if (requestBody && options.method != 'GET') {
      final dynamic data = options.data;
      if (data != null) {
        if (data is Map) _printMapAsTable(options.data as Map?, header: 'Body');
        if (data is FormData) {
          final formDataMap = <String, dynamic>{}
            ..addEntries(data.fields)
            ..addEntries(data.files);
          _printMapAsTable(formDataMap, header: 'Form data │ ${data.boundary}');
        } else {
          _printBlock(data.toString());
        }
      }
    }
    handler.next(options);
    _flush();
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (!_shouldLog ||
        (filter != null &&
            !filter!(
              err.requestOptions,
              FilterArgs(true, err.response?.data),
            ))) {
      handler.next(err);
      _flush();
      return;
    }

    final triggerTime = err.requestOptions.extra[_timeStampKey];

    if (error) {
      if (err.type == DioExceptionType.badResponse) {
        final uri = err.response?.requestOptions.uri;
        int diff = 0;
        if (triggerTime is int) {
          diff = DateTime.timestamp().millisecondsSinceEpoch - triggerTime;
        }
        _printBoxed(
          header:
          'DioError │ Status: ${err.response?.statusCode} ${err.response?.statusMessage} │ Time: $diff ms',
          text: uri.toString(),
        );
        if (err.response != null && err.response?.data != null) {
          _log('┌ ${err.type.toString()}');
          _printResponse(err.response!);
        }
        _printLine('└');
        _log('');
      } else {
        _printBoxed(header: 'DioError │ ${err.type}', text: err.message);
      }
    }
    handler.next(err);
    _flush();
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (!_shouldLog ||
        (filter != null &&
            !filter!(
              response.requestOptions,
              FilterArgs(true, response.data),
            ))) {
      handler.next(response);
      return;
    }

    final triggerTime = response.requestOptions.extra[_timeStampKey];

    int diff = 0;
    if (triggerTime is int) {
      diff = DateTime.timestamp().millisecondsSinceEpoch - triggerTime;
    }
    _printResponseHeader(response, diff);
    if (responseHeader) {
      final responseHeaders = <String, String>{};
      response.headers.forEach(
            (k, list) => responseHeaders[k] = list.toString(),
      );
      _printMapAsTable(responseHeaders, header: 'Headers');
    }

    if (responseBody) {
      _log('┌ Body');
      _log('│');
      _printResponse(response);
      _log('│');
      _printLine('└');
      _flush();
    }
    handler.next(response);
  }

  void _printBoxed({String? header, String? text}) {
    _log('');
    _log('┌┤ $header');
    _log('│  $text');
    _printLine('└');
  }

  void _printResponse(Response response) {
    if (response.data != null) {
      if (response.data is Map) {
        _printPrettyMap(response.data as Map);
      } else if (response.data is Uint8List) {
        _log('│${_indent()}[');
        _printUint8List(response.data as Uint8List);
        _log('│${_indent()}]');
      } else if (response.data is List) {
        _log('│${_indent()}[');
        _printList(response.data as List);
        _log('│${_indent()}]');
      } else {
        _printBlock(response.data.toString());
      }
    }
  }

  void _printResponseHeader(Response response, int responseTime) {
    final uri = response.requestOptions.uri;
    final method = response.requestOptions.method;
    _printBoxed(
      header:
      'Response │ $method │ Status: ${response.statusCode} ${response.statusMessage}  │ Time: $responseTime ms',
      text: uri.toString(),
    );
  }

  void _printRequestHeader(RequestOptions options) {
    final uri = options.uri;
    final method = options.method;
    _printBoxed(header: 'Request │ $method ', text: uri.toString());
  }

  void _printLine([String pre = '', String suf = '┘']) =>
      _log('$pre${'─' * maxWidth}$suf');

  void _printKV(String? key, Object? v) {
    final pre = '│ $key: ';
    final msg = v.toString();

    if (pre.length + msg.length > maxWidth) {
      _log(pre);
      _printBlock(msg);
    } else {
      _log('$pre$msg');
    }
  }

  void _printBlock(String msg) {
    final lines = (msg.length / maxWidth).ceil();
    for (var i = 0; i < lines; ++i) {
      _log(
        (i >= 0 ? '│ ' : '') +
            msg.substring(
              i * maxWidth,
              math.min<int>(i * maxWidth + maxWidth, msg.length),
            ),
      );
    }
  }

  String _indent([int tabCount = kInitialTab]) => tabStep * tabCount;

  void _printPrettyMap(
      Map data, {
        int initialTab = kInitialTab,
        bool isListItem = false,
        bool isLast = false,
      }) {
    var tabs = initialTab;
    final isRoot = tabs == kInitialTab;
    final initialIndent = _indent(tabs);
    tabs++;

    if (isRoot || isListItem) _log('│$initialIndent{');

    for (var index = 0; index < data.length; index++) {
      final isLast = index == data.length - 1;
      final key = '"${data.keys.elementAt(index)}"';
      dynamic value = data[data.keys.elementAt(index)];
      if (value is String) {
        value = '"${value.toString().replaceAll(RegExp(r'([\r\n])+'), " ")}"';
      }
      if (value is Map) {
        if (compact && _canFlattenMap(value)) {
          _log('│${_indent(tabs)} $key: $value${!isLast ? ',' : ''}');
        } else {
          _log('│${_indent(tabs)} $key: {');
          _printPrettyMap(value, initialTab: tabs);
        }
      } else if (value is List) {
        if (compact && _canFlattenList(value)) {
          _log('│${_indent(tabs)} $key: ${value.toString()}');
        } else {
          _log('│${_indent(tabs)} $key: [');
          _printList(value, tabs: tabs);
          _log('│${_indent(tabs)} ]${isLast ? '' : ','}');
        }
      } else {
        final msg = value.toString().replaceAll('\n', '');
        final indent = _indent(tabs);
        final linWidth = maxWidth - indent.length;
        if (msg.length + indent.length > linWidth) {
          final lines = (msg.length / linWidth).ceil();
          for (var i = 0; i < lines; ++i) {
            final multilineKey = i == 0 ? "$key:" : "";
            _log(
              '│${_indent(tabs)} $multilineKey ${msg.substring(i * linWidth, math.min<int>(i * linWidth + linWidth, msg.length))}',
            );
          }
        } else {
          _log('│${_indent(tabs)} $key: $msg${!isLast ? ',' : ''}');
        }
      }
    }

    _log('│$initialIndent}${isListItem && !isLast ? ',' : ''}');
  }

  void _printList(List list, {int tabs = kInitialTab}) {
    for (var i = 0; i < list.length; i++) {
      final element = list[i];
      final isLast = i == list.length - 1;
      if (element is Map) {
        if (compact && _canFlattenMap(element)) {
          _log('│${_indent(tabs)}  $element${!isLast ? ',' : ''}');
        } else {
          _printPrettyMap(
            element,
            initialTab: tabs + 1,
            isListItem: true,
            isLast: isLast,
          );
        }
      } else {
        _log('│${_indent(tabs + 2)} $element${isLast ? '' : ','}');
      }
    }
  }

  void _printUint8List(Uint8List list, {int tabs = kInitialTab}) {
    var chunks = [];
    for (var i = 0; i < list.length; i += chunkSize) {
      chunks.add(
        list.sublist(
          i,
          i + chunkSize > list.length ? list.length : i + chunkSize,
        ),
      );
    }
    for (var element in chunks) {
      _log('│${_indent(tabs)} ${element.join(", ")}');
    }
  }

  bool _canFlattenMap(Map map) {
    return map.values
        .where((dynamic val) => val is Map || val is List)
        .isEmpty &&
        map.toString().length < maxWidth;
  }

  bool _canFlattenList(List list) {
    return list.length < 10 && list.toString().length < maxWidth;
  }

  void _printMapAsTable(Map? map, {String? header}) {
    if (map == null || map.isEmpty) return;
    _log('┌ $header ');
    for (final entry in map.entries) {
      _printKV(entry.key.toString(), entry.value);
    }
    _printLine('└');
  }
}

/// Filter arguments
class FilterArgs {
  /// If the filter is for a request or response
  final bool isResponse;

  /// if the [isResponse] is false, the data is the [RequestOptions.data]
  /// if the [isResponse] is true, the data is the [Response.data]
  final dynamic data;

  /// Returns true if the data is a string
  bool get hasStringData => data is String;

  /// Returns true if the data is a map
  bool get hasMapData => data is Map;

  /// Returns true if the data is a list
  bool get hasListData => data is List;

  /// Returns true if the data is a Uint8List
  bool get hasUint8ListData => data is Uint8List;

  /// Returns true if the data is a json data
  bool get hasJsonData => hasMapData || hasListData;

  /// Default constructor
  const FilterArgs(this.isResponse, this.data);
}