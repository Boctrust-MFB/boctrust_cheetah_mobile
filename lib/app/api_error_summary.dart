import 'dart:convert';

import 'error_reporting.dart';
import 'services.dart';

/// Server messages known to be static and free of customer data, keyed by
/// server code. Ships empty until the API owners confirm any entries, so
/// every server message is currently reported as `[redacted]`.
const Map<String, String> kSafeServerMessages = <String, String>{};

const _redacted = '[redacted]';
const _maxMessageLength = 120;
const _maxFields = 5;

final _codePattern = RegExp(r'^[A-Za-z0-9_.-]{2,48}$');
final _requestIdPattern = RegExp(r'^[A-Za-z0-9._:-]{1,64}$');
final _fieldPattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9_.]{0,40}$');

/// [candidate] when it is a well-formed opaque request ID, otherwise null.
String? validRequestId(Object? candidate) =>
    candidate is String && _requestIdPattern.hasMatch(candidate)
    ? candidate
    : null;

const _fieldKeys = ['field', 'path', 'param'];

/// Builds a payload-free summary of an error response.
///
/// The message is kept only when [safeMessages] has an entry for the response
/// code and the response message equals that entry exactly; it is then
/// truncated to 120 characters. Anything else becomes `[redacted]`. Request
/// ID precedence: `meta.requestId`, `meta.correlationId`, [headerRequestId];
/// an invalid candidate falls through to the next.
///
/// [body] is the raw reply body; it is attached only after [scrubResponseBody].
ApiErrorSummary summarizeApiError(
  ServiceResponse<Object?> response, {
  String? headerRequestId,
  Map<String, String> safeMessages = kSafeServerMessages,
  Object? body,
}) {
  final rawCode = response.errorCode;
  final code = rawCode != null && _codePattern.hasMatch(rawCode)
      ? rawCode
      : null;
  final message = response.message;

  var safe = _redacted;
  if (code != null && message != null && safeMessages[code] == message) {
    safe = message.length <= _maxMessageLength
        ? message
        : message.substring(0, _maxMessageLength);
  }

  String? requestId;
  for (final candidate in [
    response.meta?.requestId,
    response.meta?.correlationId,
    headerRequestId,
  ]) {
    if (candidate != null && _requestIdPattern.hasMatch(candidate)) {
      requestId = candidate;
      break;
    }
  }

  return ApiErrorSummary(
    code: code,
    message: safe,
    fields: _fieldNames(response.errors),
    requestId: requestId,
    body: scrubResponseBody(body),
  );
}

const _maxBodyLength = 1024;
const _maxBodyDepth = 8;

/// Words that mark a JSON key whose value is customer data. A key is split
/// into words (`accountNumber`, `account_number` -> account, number) and its
/// value is replaced when any word is listed here.
const _sensitiveKeyWords = {
  'name', 'first', 'last', 'surname', 'middle', 'username', //
  'phone', 'mobile', 'msisdn', 'email', 'address', 'dob', 'birth',
  'account', 'acct', 'iban', 'card', 'pan', 'cvv', 'balance',
  'bvn', 'nin', 'pin', 'otp', 'password', 'passcode', 'secret',
  'token', 'authorization', 'cookie', 'session', 'signature',
  'selfie', 'photo', 'image',
};

final _keyWordSplit = RegExp(r'[_\-\s.]+|(?<=[a-z0-9])(?=[A-Z])');
final _emailPattern = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
final _bearerPattern = RegExp(r'bearer\s+[\w.~+/=-]+', caseSensitive: false);
final _jwtPattern = RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]+');
// Six or more digits, optionally space separated: phone, account, BVN, NIN.
final _digitRunPattern = RegExp(r'\+?\d(?: ?\d){5,}');
final _htmlTagPattern = RegExp(r'<[^>]*>');
final _whitespacePattern = RegExp(r'\s+');

/// The reply body with customer data masked, as one line of at most 1 KB.
///
/// JSON values under keys naming customer data (see [_sensitiveKeyWords])
/// become `[redacted]`; in every remaining string, emails, bearer tokens,
/// JWTs and runs of six or more digits are masked, and integers of six or
/// more digits become `[digits]`. HTML tags are dropped. Free text such as a
/// name inside a message cannot be detected and passes through.
String? scrubResponseBody(Object? body) {
  if (body == null) return null;
  final String text;
  if (body is Map || body is List) {
    text = jsonEncode(_scrubJson(body, 0));
  } else {
    text = _scrubText(
      body.toString().replaceAll(_htmlTagPattern, ' '),
    ).replaceAll(_whitespacePattern, ' ').trim();
  }
  if (text.isEmpty) return null;
  return text.length <= _maxBodyLength
      ? text
      : '${text.substring(0, _maxBodyLength)}…';
}

Object? _scrubJson(Object? value, int depth) {
  if (depth > _maxBodyDepth) return '[truncated]';
  if (value is Map) {
    return {
      for (final MapEntry(:key, :value) in value.entries)
        '$key': _isSensitiveKey('$key')
            ? _redacted
            : _scrubJson(value, depth + 1),
    };
  }
  if (value is List) {
    return [for (final item in value) _scrubJson(item, depth + 1)];
  }
  if (value is String) return _scrubText(value);
  if (value is int && value.abs() >= 100000) return '[digits]';
  return value;
}

bool _isSensitiveKey(String key) => key
    .split(_keyWordSplit)
    .any((word) => _sensitiveKeyWords.contains(word.toLowerCase()));

String _scrubText(String text) => text
    .replaceAll(_jwtPattern, '[token]')
    .replaceAll(_bearerPattern, 'Bearer [redacted]')
    .replaceAll(_emailPattern, '[email]')
    .replaceAll(_digitRunPattern, '[digits]');

/// Field names come from `field`/`path`/`param` values; an entry without any
/// of those contributes its map keys. Values are never read otherwise.
List<String> _fieldNames(List<Object?> errors) {
  final names = <String>[];
  void add(Object? name) {
    if (names.length >= _maxFields) return;
    if (name is String &&
        _fieldPattern.hasMatch(name) &&
        !names.contains(name)) {
      names.add(name);
    }
  }

  for (final entry in errors) {
    if (entry is! Map) continue;
    if (_fieldKeys.any(entry.containsKey)) {
      for (final key in _fieldKeys) {
        add(entry[key]);
      }
    } else {
      entry.keys.forEach(add);
    }
  }
  return names;
}
