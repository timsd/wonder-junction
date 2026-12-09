import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/appwrite_config.dart';
import '../storage/app_prefs.dart';

@immutable
class AppUpdateInfo {
  const AppUpdateInfo({
    required this.latestVersion,
    required this.latestBuild,
    required this.playStoreUrl,
    this.releaseNotes,
  });

  final String latestVersion;
  final int latestBuild;
  final String playStoreUrl;
  final String? releaseNotes;
}

/// Checks Appwrite's public `app_meta/latest_release` row for a newer Play
/// Store production build without ever blocking offline gameplay.
abstract class AppUpdateChecker {
  Future<AppUpdateInfo?> fetchLatestRelease();
}

class AppwriteAppUpdateChecker implements AppUpdateChecker {
  const AppwriteAppUpdateChecker();

  @override
  Future<AppUpdateInfo?> fetchLatestRelease() async {
    if (!AppwriteConfig.isConfigured) return null;
    final uri = Uri.parse(
      '${AppwriteConfig.endpoint}/tablesdb/${Uri.encodeComponent(AppwriteConfig.databaseId)}'
      '/tables/${Uri.encodeComponent(AppwriteConfig.appMetaTableId)}'
      '/rows/${Uri.encodeComponent(AppwriteConfig.latestReleaseRowId)}',
    );
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.getUrl(uri);
      req.headers.set('X-Appwrite-Project', AppwriteConfig.projectId);
      req.headers.set('Accept', 'application/json');
      final resp = await req.close().timeout(const Duration(seconds: 6));
      if (resp.statusCode != 200) return null;
      final body = await resp.transform(utf8.decoder).join();
      final json = jsonDecode(body) as Map<String, dynamic>;
      final latestVersion = (json['latestVersion'] as String?)?.trim() ?? '';
      final latestBuild = (json['latestBuild'] as num?)?.toInt() ?? 0;
      final url = (json['playStoreUrl'] as String?)?.trim();
      final notes = (json['releaseNotes'] as String?)?.trim();
      if (latestVersion.isEmpty || latestBuild <= 0) return null;
      return AppUpdateInfo(
        latestVersion: latestVersion,
        latestBuild: latestBuild,
        playStoreUrl: (url != null && url.isNotEmpty)
            ? url
            : AppwriteConfig.playStoreUrl,
        releaseNotes: notes,
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// Pure helper comparing remote release against current build/version.
bool isUpdateNewer({
  required AppUpdateInfo remote,
  int currentBuild = AppwriteConfig.currentAppBuild,
  String currentVersion = AppwriteConfig.currentAppVersion,
}) {
  if (remote.latestBuild > currentBuild) return true;
  final remoteParts =
      remote.latestVersion.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final currentParts =
      currentVersion.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final len = remoteParts.length > currentParts.length
      ? remoteParts.length
      : currentParts.length;
  for (var i = 0; i < len; i++) {
    final r = i < remoteParts.length ? remoteParts[i] : 0;
    final c = i < currentParts.length ? currentParts[i] : 0;
    if (r != c) return r > c;
  }
  return false;
}

final appUpdateCheckerProvider = Provider<AppUpdateChecker>((ref) {
  return const AppwriteAppUpdateChecker();
});

class AppUpdateNotifier extends Notifier<AppUpdateInfo?> {
  static const String _dismissedBuildKey = 'wj.dismissed_update_build_v1';
  bool _checked = false;

  @override
  AppUpdateInfo? build() {
    if (!_checked) {
      _checked = true;
      Future.microtask(_checkNow);
    }
    return null;
  }

  Future<void> _checkNow() async {
    final remote = await ref.read(appUpdateCheckerProvider).fetchLatestRelease();
    if (remote == null) return;
    if (!isUpdateNewer(remote: remote)) return;

    final dismissedRaw = ref.read(appPrefsProvider).getString(_dismissedBuildKey);
    final dismissedBuild = int.tryParse(dismissedRaw ?? '') ?? 0;
    if (dismissedBuild >= remote.latestBuild) return;

    state = remote;
  }

  Future<void> dismissCurrentUpdate() async {
    final current = state;
    if (current == null) return;
    await ref
        .read(appPrefsProvider)
        .setString(_dismissedBuildKey, '${current.latestBuild}');
    state = null;
  }
}

final availableAppUpdateProvider =
    NotifierProvider<AppUpdateNotifier, AppUpdateInfo?>(
  AppUpdateNotifier.new,
);
