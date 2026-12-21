import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:upgrader/upgrader.dart';
import 'package:url_launcher/url_launcher.dart';

/// A store version newer than the one installed.
@immutable
final class StoreRelease {
  const StoreRelease(
      {required this.version, this.notes, this.required = false});

  /// As the store lists it, e.g. `0.5.0`.
  final String version;

  /// The store's "what's new", if it has any.
  final String? notes;

  /// The installed version is below the minimum (`[:mav: x.y.z]` in the
  /// store description) or the release is marked critical: the app asks
  /// until it is updated.
  final bool required;
}

/// Newer versions in the App Store / Google Play. Shorebird patches
/// (`CodePush`) cover Dart changes; this covers new native builds.
abstract interface class StoreUpdates {
  /// A release worth asking about: after [start], and again whenever the app
  /// comes back to the foreground. An optional one is offered at most once
  /// every few days, and not again once [shown] for that version.
  Stream<StoreRelease> get releases;

  /// Reads the installed version and asks the store. Never throws.
  Future<void> start();

  /// The prompt for the current release is on screen.
  Future<void> shown();

  /// Opens this app's store page.
  Future<void> openStore();
}

/// [StoreUpdates] over `package:upgrader`: the App Store lookup on iOS, the
/// Google Play page on Android. Only its version logic is used; the prompt
/// is the app's own sheet.
final class UpgraderStoreUpdates implements StoreUpdates {
  UpgraderStoreUpdates([Upgrader? upgrader])
      : _upgrader = upgrader ??
            Upgrader(
                // The store the app is published in; the device's language
                // carries no country, which upgrader would read as the US.
                // An optional update is asked about again after upgrader's
                // default of three days.
                countryCode: 'KZ');

  final Upgrader _upgrader;

  @override
  Stream<StoreRelease> get releases => _upgrader.stateStream
      .where((s) => s.versionInfo != null && _upgrader.shouldDisplayUpgrade())
      .map((s) => StoreRelease(
          version: s.versionInfo!.appStoreVersion?.toString() ?? '',
          notes: _notes(s.versionInfo!.releaseNotes),
          required: _upgrader.blocked()));

  @override
  Future<void> start() async {
    try {
      await _upgrader.initialize();
    } catch (e) {
      // Offline or the store page changed: the next resume asks again.
      debugPrint('store update: check failed ($e)');
    }
  }

  @override
  Future<void> shown() => _upgrader.saveLastAlerted();

  @override
  Future<void> openStore() async {
    final url = _upgrader.currentAppStoreListingURL;
    if (url == null || url.isEmpty) return;
    try {
      // Straight to the store app; upgrader's own canLaunchUrl check needs
      // an Android <queries> entry the app does not declare.
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('store update: could not open the store ($e)');
    }
  }
}

/// The store's notes, at most four lines; null when there are none.
String? _notes(String? raw) {
  final lines = (raw ?? '')
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .take(4)
      .toList();
  return lines.isEmpty ? null : lines.join('\n');
}
