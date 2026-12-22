import 'package:flutter/material.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/service/settings/settings.dart';

/// A page's way into the message center for tests of the center itself:
/// the app's comes from the Me sheet ([NoticesCard]).
class NoticesButton extends StatelessWidget {
  const NoticesButton({super.key});
  @override
  Widget build(BuildContext context) => IconButton(
      key: const Key('notices-button'),
      tooltip: tr3('通知', 'Хабарламалар', 'Уведомления', 'Notifications',
          ky: 'Билдирмелер', uz: 'Bildirishnomalar'),
      onPressed: () async {
        if (await requireLogin(context) && context.mounted) {
          await pushPage<void>(context, (_) => const NoticesPage());
        }
      },
      icon: const UnreadBadge(Icon(YIcons.bell)));
}
