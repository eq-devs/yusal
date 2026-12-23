import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/service/firebase_setup.dart';

/// The next step each house was asked to leave for later, kept on this
/// phone. It is asked again after [rest]; another step shows at once.
class NextStepLater {
  static const _key = 'next-step-later';
  static const rest = Duration(days: 7);

  /// By house: the step left, and when it may be asked again.
  static Future<Map<String, ({String step, DateTime until})>> read() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_key);
      if (saved == null) return {};
      return {
        for (final MapEntry(:key, :value)
            in (jsonDecode(saved) as Map<String, dynamic>).entries)
          key: (
            step: (value as List)[0] as String,
            until: DateTime.fromMillisecondsSinceEpoch(value[1] as int)
          )
      };
    } catch (e, s) {
      // The step is only asked again.
      FirebaseSetup.report(e, s, where: 'next_step_later.read');
      return {};
    }
  }

  static Future<void> write(
      Map<String, ({String step, DateTime until})> later) async {
    try {
      final now = DateTime.now();
      await (await SharedPreferences.getInstance()).setString(
          _key,
          jsonEncode({
            for (final MapEntry(:key, :value) in later.entries)
              if (value.until.isAfter(now))
                key: [value.step, value.until.millisecondsSinceEpoch]
          }));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'next_step_later.write');
    }
  }
}
