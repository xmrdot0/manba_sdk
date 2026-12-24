import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../core/log.dart';

/// What the phone knows about how the app was installed.
class InstallEvidence {
  const InstallEvidence({
    this.referrer,
    this.downloadBeganAt,
    this.appleToken,
    this.alreadyInstalled = false,
    this.unavailable = false,
  });

  factory InstallEvidence.fromMap(Map<String, Object?> map) {
    final began = map['downloadBeganAt'];
    final referrer = map['referrer'];
    final token = map['appleToken'];
    return InstallEvidence(
      referrer: referrer is String ? referrer : null,
      // 0 when the store does not know.
      downloadBeganAt: began is int && began > 0
          ? DateTime.fromMillisecondsSinceEpoch(began * 1000, isUtc: true)
          : null,
      appleToken: token is String && token.isNotEmpty ? token : null,
      alreadyInstalled: map['alreadyInstalled'] == true,
      unavailable: map['unavailable'] == true,
    );
  }

  /// Android: the text Google Play kept from the store link.
  final String? referrer;

  /// Android: when the download began, on Google's clock.
  final DateTime? downloadBeganAt;

  /// iOS: exchanged with Apple for the ad that brought the install.
  final String? appleToken;

  /// The app was on this phone before Manba was added to it.
  final bool alreadyInstalled;

  /// The store did not answer this time. Worth asking again.
  final bool unavailable;
}

/// The small native part of Manba.
class ManbaNative {
  const ManbaNative();

  static const _channel = MethodChannel('io.manba/sdk');

  /// A folder of the app that is never backed up.
  Future<String?> storageDirectory() =>
      _channel.invokeMethod<String>('storageDirectory');

  /// Never throws.
  Future<InstallEvidence> installEvidence() async {
    try {
      final map = await _channel
          .invokeMapMethod<String, Object?>('installEvidence')
          .timeout(const Duration(seconds: 10));
      return InstallEvidence.fromMap(map ?? const {});
    } catch (error) {
      manbaLog('The store could not be asked about this install: $error');
      return const InstallEvidence(unavailable: true);
    }
  }

  /// Apple's answer for [token]. Null when Apple has none yet (it says to ask
  /// again), or could not be reached. Never throws.
  Future<Map<String, Object?>?> appleAdsAnswer(String token) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(
        Uri.parse('https://api-adservices.apple.com/api/v1/'),
      );
      request.headers.contentType = ContentType.text;
      request.write(token);
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final body = await utf8.decodeStream(response);
      if (response.statusCode == 200) {
        return Map<String, Object?>.from(jsonDecode(body) as Map);
      }
      manbaDebug('Apple Ads answered ${response.statusCode}.');
      return null;
    } catch (error) {
      manbaLog('Apple Ads could not be asked: $error');
      return null;
    } finally {
      client.close(force: true);
    }
  }
}
