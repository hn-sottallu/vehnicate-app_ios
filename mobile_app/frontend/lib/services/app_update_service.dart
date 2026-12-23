import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vehnway/Widgets/brand/brand_sheet.dart';
import 'package:vehnway/utils/app_logger.dart';

/// Asks Google Play, or the App Store on iPhone, whether a newer version is
/// out and offers it.
///
/// Only works for a copy installed from the Play Store; on test and preview
/// builds Play says no, and nothing is shown.
class AppUpdateService {
  static bool _checked = false;

  /// Checks once per app start.
  static Future<void> checkOnce(BuildContext context) async {
    if (_checked) return;
    _checked = true;
    if (Platform.isIOS) return _checkAppStore(context);
    if (!Platform.isAndroid) return;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.installStatus == InstallStatus.downloaded) {
        if (context.mounted) await _offerRestart(context);
        return;
      }
      if (info.updateAvailability != UpdateAvailability.updateAvailable) {
        return;
      }

      // Priority 4 or 5 (set when releasing) means the old version must go.
      if (info.updatePriority >= 4 && info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
        return;
      }
      if (!info.flexibleUpdateAllowed || !context.mounted) return;

      final yes = await showBrandSheet(
        context,
        icon: Icons.system_update_rounded,
        title: 'New version available',
        message:
            'A newer vehnWay is on Google Play. It downloads while you keep '
            'using the app.',
        primaryLabel: 'Update',
        secondaryLabel: 'Later',
      );
      if (!yes) return;
      final result = await InAppUpdate.startFlexibleUpdate();
      if (result == AppUpdateResult.success && context.mounted) {
        await _offerRestart(context);
      }
    } catch (e) {
      // Not installed from Play, no Play services, or offline.
      AppLogger.info('Update check skipped: $e');
    }
  }

  /// iPhone apps can't update themselves, so this opens the App Store page.
  static Future<void> _checkAppStore(BuildContext context) async {
    try {
      final app = await PackageInfo.fromPlatform();
      final country = PlatformDispatcher.instance.locale.countryCode;
      final response = await http
          .get(
            Uri.https('itunes.apple.com', '/lookup', {
              'bundleId': app.packageName,
              if (country != null) 'country': country.toLowerCase(),
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return;
      final results = (jsonDecode(response.body) as Map)['results'] as List;
      if (results.isEmpty) return; // not on the App Store (yet)
      final listing = results.first as Map;
      final page = Uri.parse(listing['trackViewUrl'] as String);
      if (!isNewer(listing['version'] as String, app.version) ||
          !context.mounted) {
        return;
      }
      final yes = await showBrandSheet(
        context,
        icon: Icons.system_update_rounded,
        title: 'New version available',
        message: 'A newer vehnWay is on the App Store.',
        primaryLabel: 'Update',
        secondaryLabel: 'Later',
      );
      if (yes) await launchUrl(page, mode: LaunchMode.externalApplication);
    } catch (e) {
      AppLogger.info('Update check skipped: $e');
    }
  }

  /// Whether version [a] is newer than [b], number by number: 1.10 beats 1.9.
  static bool isNewer(String a, String b) {
    List<int> parts(String v) =>
        v.split('.').map((p) => int.tryParse(p) ?? 0).toList();
    final x = parts(a), y = parts(b);
    for (var i = 0; i < x.length || i < y.length; i++) {
      final m = i < x.length ? x[i] : 0, n = i < y.length ? y[i] : 0;
      if (m != n) return m > n;
    }
    return false;
  }

  static Future<void> _offerRestart(BuildContext context) async {
    final yes = await showBrandSheet(
      context,
      icon: Icons.restart_alt_rounded,
      title: 'Update ready',
      message: 'Restart vehnWay to finish updating. It takes a few seconds.',
      primaryLabel: 'Restart',
      secondaryLabel: 'Later',
    );
    if (yes) await InAppUpdate.completeFlexibleUpdate();
  }
}
