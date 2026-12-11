import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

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

/// Play Core in-app update service for Wonder Junction (`com.alive.wonderjunction`),
/// mirroring ALIVE Main App: skips Play Core on sideloads and falls back to
/// Appwrite `app_meta/latest_release` when checking manually or outside Play.
class WjInAppUpdateService {
  static bool _isChecking = false;
  static String? _cachedInstaller;
  static bool _installerLookedUp = false;

  static const MethodChannel _nativeChannel =
      MethodChannel('com.alive.wonderjunction/native');
  static const String _distributionChannel =
      String.fromEnvironment('DISTRIBUTION_CHANNEL', defaultValue: '');

  static const String playStoreMarketUri =
      'market://details?id=com.alive.wonderjunction';
  static const String playStoreWebUri = AppwriteConfig.playStoreUrl;

  @visibleForTesting
  static bool isPlayStoreInstaller(String? installerPackage) =>
      installerPackage?.trim() == 'com.android.vending';

  @visibleForTesting
  static bool shouldUsePlayInAppUpdate({
    required String? installerPackage,
    required String distributionChannel,
  }) =>
      distributionChannel.trim().toLowerCase() != 'direct' &&
      isPlayStoreInstaller(installerPackage);

  static Future<String?> _getInstallSource() async {
    if (_installerLookedUp) return _cachedInstaller;
    _installerLookedUp = true;
    try {
      final source =
          await _nativeChannel.invokeMethod<String>('getInstallSource');
      _cachedInstaller = source?.trim();
    } catch (e) {
      debugPrint('[WJ Update] Install source lookup skipped: $e');
      _cachedInstaller = null;
    }
    return _cachedInstaller;
  }

  static Future<bool> openPlayStore() async {
    try {
      final market = Uri.parse(playStoreMarketUri);
      if (await canLaunchUrl(market)) {
        return await launchUrl(market, mode: LaunchMode.externalApplication);
      }
      return await launchUrl(
        Uri.parse(playStoreWebUri),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      try {
        return await launchUrl(
          Uri.parse(playStoreWebUri),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        return false;
      }
    }
  }

  static Future<void> checkForUpdates(
    BuildContext? context, {
    bool manual = false,
  }) async {
    if (kIsWeb || !Platform.isAndroid || _isChecking) return;
    _isChecking = true;
    try {
      final installer = await _getInstallSource();
      var playStoreUpToDate = false;
      if (shouldUsePlayInAppUpdate(
        installerPackage: installer,
        distributionChannel: _distributionChannel,
      )) {
        try {
          final info = await InAppUpdate.checkForUpdate();
          if (info.updateAvailability ==
              UpdateAvailability.updateNotAvailable) {
            playStoreUpToDate = true;
          }
          if (info.installStatus == InstallStatus.downloaded) {
            await InAppUpdate.completeFlexibleUpdate();
            return;
          }
          if (info.updateAvailability ==
              UpdateAvailability.developerTriggeredUpdateInProgress) {
            await InAppUpdate.performImmediateUpdate();
            return;
          }
          if (info.updateAvailability == UpdateAvailability.updateAvailable) {
            if (info.immediateUpdateAllowed == true) {
              await InAppUpdate.performImmediateUpdate();
              return;
            }
            if (info.flexibleUpdateAllowed == true) {
              final result = await InAppUpdate.startFlexibleUpdate();
              if (result == AppUpdateResult.success) {
                await InAppUpdate.completeFlexibleUpdate();
              }
              return;
            }
            if (context != null && context.mounted) {
              await _showUpdateDialog(
                context,
                latestVersion: null,
                currentVersion: null,
                storeUrl: playStoreWebUri,
                notes: null,
              );
              return;
            }
          }
        } catch (e) {
          debugPrint('[WJ Update] Play Core check skipped: $e');
        }
      }

      if (playStoreUpToDate && !manual) return;

      final pkg = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(pkg.buildNumber) ?? AppwriteConfig.currentAppBuild;
      final currentVersion =
          pkg.version.trim().isNotEmpty ? pkg.version.trim() : AppwriteConfig.currentAppVersion;
      final remote = await const AppwriteAppUpdateChecker().fetchLatestRelease();
      if (remote != null &&
          isUpdateNewer(
            remote: remote,
            currentBuild: currentBuild,
            currentVersion: currentVersion,
          )) {
        if (context != null && context.mounted) {
          await _showUpdateDialog(
            context,
            latestVersion: remote.latestVersion,
            currentVersion: currentVersion,
            storeUrl: remote.playStoreUrl,
            notes: remote.releaseNotes,
          );
        }
      } else if (manual && context != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'You are using the latest version of Wonder Junction (v$currentVersion).',
            ),
          ),
        );
      }
    } finally {
      _isChecking = false;
    }
  }

  static Future<void> _showUpdateDialog(
    BuildContext context, {
    required String? latestVersion,
    required String? currentVersion,
    required String storeUrl,
    required String? notes,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update Available'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              latestVersion != null && currentVersion != null
                  ? 'A newer version ($latestVersion) of Wonder Junction is available. You are currently on v$currentVersion.'
                  : 'A newer version of Wonder Junction is available on Google Play.',
            ),
            if (notes != null && notes.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(notes, style: const TextStyle(fontSize: 12.5)),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Later'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.of(ctx).pop();
              final uri = Uri.tryParse(storeUrl);
              if (uri != null &&
                  await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                return;
              }
              await openPlayStore();
            },
            icon: const Icon(Icons.shop_two_rounded, size: 17),
            label: const Text('Update on Play'),
          ),
        ],
      ),
    );
  }
}
