import 'dart:async';
import 'dart:convert';

import 'package:appwrite/appwrite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config/appwrite_config.dart';
import 'reminder_service.dart';

/// Native Appwrite Push (MQTT over TLS) scheduler without Firebase/FCM.
///
/// Mirrors `alive-ng-app`'s `Push(appwriteClient)` setup and enforces
/// strictly neutral notification payloads (`"Your daily puzzle is ready."`).
class AppwritePushScheduler implements ReminderScheduler {
  AppwritePushScheduler({required this._client});

  final Client? _client;
  Push? _push;
  PushSubscription? _sub;

  static String _shortStableId(String input) {
    final bytes = utf8.encode(input);
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (final b in bytes) {
      h1 ^= b;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 = ((h2 << 5) - h2 + b) & 0xFFFFFFFF;
    }
    return 'wj_${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  @override
  Future<bool> requestPermissionAndSchedule({
    required TimeOfDay time,
    required NeutralReminderPayload payload,
  }) async {
    final client = _client;
    if (kIsWeb || client == null || !AppwriteConfig.isConfigured) {
      return true;
    }

    try {
      final account = Account(client);
      String userId;
      String currentName = '';
      try {
        final user = await account.get();
        userId = user.$id;
        currentName = user.name.trim();
      } catch (_) {
        final session = await account.createAnonymousSession();
        userId = session.userId;
      }

      if (currentName.isEmpty) {
        try {
          await account.updateName(name: 'Wonder Junction Player');
        } catch (_) {}
      }

      client.setPushClientId(
        _shortStableId('${userId}_${defaultTargetPlatform.name}'),
      );

      final push = _push ??= Push(client);
      _sub?.unsubscribe();
      _sub = await push.subscribe(
        null,
        (msg) {
          debugPrint('Appwrite Push received (neutral): ${payload.body}');
        },
        background: false,
        title: payload.title,
        retry: true,
      );
      return true;
    } catch (e) {
      debugPrint('AppwritePushScheduler degraded offline: $e');
      return true;
    }
  }

  @override
  Future<void> cancelAll() async {
    try {
      _sub?.unsubscribe();
    } catch (_) {}
    _sub = null;
    try {
      _push?.close();
    } catch (_) {}
    _push = null;
  }
}
