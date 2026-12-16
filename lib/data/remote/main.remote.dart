import 'dart:convert';
import 'dart:io';

import 'package:bigpay/utils/app.util.dart';
import 'package:bigpay/utils/app_state.util.dart';
import 'package:encrypt/encrypt.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart';
import 'package:http/io_client.dart';

import 'package:bigpay/constants/response.const.dart';
import 'package:bigpay/data/models/response/response.md.dart';
import 'package:bigpay/env/env.dart';
import 'package:bigpay/logger.dart';
import 'package:bigpay/utils/encryption.util.dart';
import 'package:bigpay/utils/response.util.dart';

class MainRemote {
  /// One pinned client for the whole app.
  ///
  /// `HttpClient` owns the connection pool, so building and closing one per
  /// request costs a full TLS handshake on every call. Held as a Future so
  /// concurrent callers share a single build rather than racing to make one
  /// client each.
  static Future<IOClient>? _pinnedClientFuture;

  /// Hosts that have failed certificate pinning, used to tell a pinning
  /// rejection apart from an ordinary handshake failure. The client's callback
  /// is bound once at construction, so this can't be a per-request flag.
  static final Set<String> _pinningViolatedHosts = {};

  static Future<IOClient> get _pinnedClient async {
    final pending = _pinnedClientFuture;
    if (pending != null) return pending;

    final built = _createPinnedClient();
    _pinnedClientFuture = built;
    try {
      return await built;
    } catch (_) {
      // Never cache a failed build — doing so would serve the same error to
      // every later request for the life of the process.
      _pinnedClientFuture = null;
      rethrow;
    }
  }

  /// Builds the HTTPS client used for every API call.
  ///
  /// Trust is anchored at a single CA: `assets/cert/main.pem` holds only the
  /// Let's Encrypt `ISRG Root YR` certificate and system roots are switched
  /// off (`withTrustedRoots: false`), so a request can only succeed when the
  /// server's chain validates to that root. The asset previously bundled the
  /// server's 2026 leaf and its YR1 intermediate as well; both were removed —
  /// the leaf is expired, YR1 isn't in the current chain (the server now
  /// serves YR2), and only the root acts as the trust anchor.
  ///
  /// This is CA-scoped pinning, not leaf/public-key pinning: a certificate
  /// Let's Encrypt issues for this host under Root YR is accepted, so the
  /// ~60–90 day renewals don't break the app. Tightening to a leaf or SPKI
  /// pin means shipping an update on every renewal.
  static Future<IOClient> _createPinnedClient() async {
    final sslCert = await rootBundle.load(
      'assets/cert/main.pem',
    );
    SecurityContext securityContext = SecurityContext(
      withTrustedRoots: false,
    );
    securityContext.setTrustedCertificatesBytes(
      sslCert.buffer.asInt8List(),
    );

    HttpClient client = HttpClient(
      context: securityContext,
    );
    client.badCertificateCallback =
        (X509Certificate cert, String host, int port) {
          // if (kDebugMode) return true;
          _pinningViolatedHosts.add(host);
          return false;
        };
    return IOClient(client);
  }

  /// Keys whose values must never appear in a log line — card data, PINs,
  /// passwords and session/access tokens.
  static const _redactedKeys = {
    'cardnumber',
    'cvv',
    'cvv2',
    'pin',
    'password',
    'newpassword',
    'confirmpassword',
    'token',
    'accesstoken',
    'cardtoken',
    'refreshtoken',
    'sessionid',
    'secretanswer',
    'otp',
  };

  /// Masks sensitive fields in a request/response body before it is logged.
  /// Never throws — a body that isn't JSON is hidden entirely.
  static String _redactForLog(String body) {
    try {
      return json.encode(_redactValue(json.decode(body)));
    } catch (_) {
      return '***';
    }
  }

  static dynamic _redactValue(dynamic value) {
    if (value is Map) {
      return value.map((key, v) {
        final name = key.toString().toLowerCase();
        return MapEntry(
          key,
          _redactedKeys.contains(name) ? '***' : _redactValue(v),
        );
      });
    }
    if (value is List) return value.map(_redactValue).toList();
    return value;
  }

  Future<Map<String, dynamic>> _formatRequestPayload({
    required String path,
    required Map<String, dynamic>? body,
    required bool isAuthenticated,
    bool encrypt = true,
  }) async {
    final appInfo = AppUtil.info;
    Map<String, dynamic> data = {
      'meta': appInfo.toMap(),
    };
    data['meta']['locale'] = AppState.effectiveLocaleCode;

    if (body != null) {
      final finalBody = Map<String, dynamic>.from(body);
      finalBody.putIfAbsent('channel', () => appInfo.channel);
      finalBody.putIfAbsent('deviceId', () => appInfo.deviceId);
      data['payLoad'] = finalBody;
    }

    if (isAuthenticated && AppState.currentUser != null) {
      data['meta']['sessionId'] = AppState.currentUser!.sessionId;
    }

    if (encrypt) {
      final jsonText = json.encode(data);
      // Redact card/PIN/credential fields before logging — debug logs must
      // never carry a PAN, CVV, PIN, password or session token. Guarded by
      // kDebugMode so the redaction (a full parse+encode) doesn't run in
      // release, where logging is discarded anyway.
      if (kDebugMode) logger.i(_redactForLog(jsonText));
      final (String cipher, Key key, IV iv) = await EncryptionUtil.encrypt(
        jsonText,
      );

      final finalCipher = json.encode(cipher);
      return {
        'payload': finalCipher,
        'key': key,
        'iv': iv,
      };
    }

    return {'payload': json.encode(data)};
  }

  Future<Response<dynamic>> _decodeResponse({
    required String cipherText,
    Key? key,
    IV? iv,
    bool isEncrypted = true,
  }) async {
    final responseBody = isEncrypted
        ? await EncryptionUtil.decrypt(
            cipherText,
            key!,
            iv!,
          )
        : cipherText;

    if (kDebugMode) logger.i(_redactForLog(responseBody));

    var info = json.decode(responseBody);
    var result = Response<dynamic>(
      code: info['status'].toString(),
      status: ResponseUtil.convertFromStatusCode(
        info['status'] as int,
      ),
      message: info['message'].toString(),
      data: info['data'] is! List<dynamic>
          ? info['data']
          : {'list': info['data']},
      timeStamp: info['timeStamp']?.toString(),
      imageBaseUrl: info['imageBaseUrl']?.toString(),
      imageDirectory: info['imageDirectory']?.toString(),
    );

    if (result.data != null && result.data is! String) {
      if (info['timeStamp'] != null) {
        result.data['timeStamp'] = info['timeStamp'];
      }
      if (info['imageBaseUrl'] != null) {
        result.data['imageBaseUrl'] = info['imageBaseUrl'];
      }
      if (info['imageDirectory'] != null) {
        result.data['imageDirectory'] = info['imageDirectory'];
      }
      if (info['extra'] != null) {
        result.data['extra'] = info['extra'];
      }
    }

    return result;
  }

  Future<Response<dynamic>> post({
    required String path,
    Map<String, dynamic>? body,
    bool isAuthenticated = false,
    bool encrypt = true,
  }) async {
    Uri? url;
    try {
      if (kDebugMode) logger.i('url: $path');
      var request = await _formatRequestPayload(
        body: body,
        path: path,
        isAuthenticated: isAuthenticated,
        encrypt: encrypt,
      );
      if (kDebugMode) logger.i(_redactValue(body));

      final payload = request['payload'];
      final iv = request.containsKey('iv') ? (request['iv'] as IV) : null;
      final key = request.containsKey('key') ? (request['key'] as Key) : null;

      // SSL Pinned client for api calls
      final client = await _pinnedClient;
      url = Uri.https(
        Env.mainBaseUrl,
        "${Env.mainRootPath}/$path".replaceAll('//', '/'),
      );
      var rsaAv = await EncryptionUtil.encryptRSA(
        iv?.base64 ?? '',
      );
      var rsaKey = await EncryptionUtil.encryptRSA(
        key?.base64 ?? '',
      );
      var response = await client.post(
        url,
        headers: {
          "Content-Type": "application/json",
          "av": rsaAv,
          "key": rsaKey,
        },
        body: payload,
      );

      final result = await _decodeResponse(
        cipherText: response.body,
        isEncrypted: encrypt,
        iv: iv,
        key: key,
      );

      return result;
    } on SocketException catch (e) {
      logger.e(e);
      // SecurityUtil.deviceStatus = GeneralResponseConst.offline;
      return GeneralResponseConst.offline;
    } on HandshakeException catch (_) {
      final host = url?.host;
      if (host != null && _pinningViolatedHosts.contains(host)) {
        // SecurityUtil.deviceStatus = GeneralResponseConst.forceUpdate;
        return GeneralResponseConst.forceUpdate;
      }
      // SecurityUtil.deviceStatus = GeneralResponseConst.offline;
      return GeneralResponseConst.offline;
    } catch (e) {
      logger.e(e);
      // SecurityUtil.deviceStatus = GeneralResponseConst.unknown;
      return GeneralResponseConst.unknown;
    }
  }
}
