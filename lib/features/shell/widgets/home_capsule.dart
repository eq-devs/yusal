import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/notices/page.dart';
import 'package:yusal/features/notices/state/notices.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shell/widgets/glass_pill.dart';
import 'package:yusal/service/settings/settings.dart';

/// My profile, floating at the home page's top left: my picture, or a
/// person when nobody is signed in.
class HomeProfile extends StatelessWidget {
  const HomeProfile({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final t = YTokens.of(context);
    final label =
        tr3('我的', 'Менің', 'Профиль', 'Profile', ky: 'Профиль', uz: 'Profil');
    return OnChange(builder: (context) {
      final me = context.session.currentAccount;
      return GlassPill(
          child: Padding(
              padding: const EdgeInsets.all(2),
              child: Tooltip(
                  message: label,
                  excludeFromSemantics: true,
                  child: Semantics(
                      button: true,
                      label: label,
                      excludeSemantics: true,
                      child: InkResponse(
                          key: const Key('shell-me'),
                          radius: 24,
                          onTap: onTap,
                          child: SizedBox.square(
                              dimension: yTouch,
                              child: Center(
                                  child: me == null
                                      ? Icon(YIcons.profile, color: t.ink)
                                      : Avatar(me.displayName,
                                          size: 36))))))));
    });
  }
}

/// Notices, floating at the home page's top right in a glass capsule.
/// When the app opens with notices not yet read, the capsule grows into a
/// short preview of them and folds back after a few seconds, or at once
/// on a tap anywhere else.
class HomeCapsule extends StatefulWidget {
  const HomeCapsule({super.key});

  /// How long the preview stays open.
  static const stay = Duration(seconds: 4);

  /// The account whose unread notices this run of the app has already
  /// previewed: the same ones are not shown twice.
  static String? previewed;

  @override
  State<HomeCapsule> createState() => _HomeCapsuleState();
}

class _HomeCapsuleState extends State<HomeCapsule> {
  bool _open = false;
  Timer? _fold;

  @override
  void dispose() {
    _fold?.cancel();
    super.dispose();
  }

  void _close() {
    _fold?.cancel();
    if (_open && mounted) setState(() => _open = false);
  }

  /// Opens the preview once for [account]'s unread notices.
  void _offer(String account, List<AppNotification> unread) {
    if (unread.isEmpty || HomeCapsule.previewed == account) return;
    HomeCapsule.previewed = account;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _open = true);
      _fold?.cancel();
      _fold = Timer(HomeCapsule.stay, _close);
    });
  }

  Future<void> _notices() async {
    _close();
    if (await requireLogin(context) && mounted) {
      await pushPage<void>(context, (_) => const NoticesPage());
    }
  }

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    return OnChange(builder: (context) {
      final me = context.session.currentAccount;
      if (me == null) return _capsule(context, null, const []);
      return Live<List<AppNotification>>(
          provider: noticesProvider,
          loading: _capsule(context, me, const []),
          error: (_, __) => _capsule(context, me, const []),
          builder: (context, all) {
            final unread = [
              for (final n in all)
                if (!n.read) n
            ];
            _offer(me.id, unread);
            return _capsule(context, me, unread);
          });
    });
  }

  Widget _capsule(
      BuildContext context, Account? me, List<AppNotification> unread) {
    final t = YTokens.of(context);
    final open = _open && unread.isNotEmpty;
    // Open, it stops short of my picture at the other corner.
    final width =
        math.min(MediaQuery.sizeOf(context).width - 24 - 56, 360).toDouble();
    return TapRegion(
        onTapOutside: (_) => _close(),
        child: GlassPill(
            radius: 24,
            child: Padding(
                padding: const EdgeInsets.all(2),
                child: AnimatedSize(
                    duration:
                        Motion.reduced(context) ? Duration.zero : Motion.enter,
                    curve: Curves.easeOutCubic,
                    alignment: AlignmentDirectional.topEnd,
                    child: SizedBox(
                        width: open ? width : null,
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: open
                                ? CrossAxisAlignment.stretch
                                : CrossAxisAlignment.end,
                            children: [
                              Row(
                                  mainAxisSize: open
                                      ? MainAxisSize.max
                                      : MainAxisSize.min,
                                  children: [
                                    if (open)
                                      Expanded(
                                          child: Padding(
                                              padding:
                                                  const EdgeInsetsDirectional
                                                      .fromSTEB(14, 10, 14, 4),
                                              child: Text(
                                                  tr3(
                                                      '${unread.length} 条未读',
                                                      '${unread.length} оқылмаған',
                                                      'Непрочитанных: ${unread.length}',
                                                      '${unread.length} unread',
                                                      ky: '${unread.length} окулбаган',
                                                      uz: '${unread.length} ta oʻqilmagan'),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: YText.labelStrong
                                                      .copyWith(
                                                          color: t.ink))))
                                    else
                                      const NoticesButton(),
                                  ]),
                              if (open)
                                for (final n in unread.take(2))
                                  InkWell(
                                      key: Key('capsule-notice-${n.id}'),
                                      onTap: _notices,
                                      child: Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                              14, 8, 14, 8),
                                          child: Row(children: [
                                            Container(
                                                width: 8,
                                                height: 8,
                                                decoration: BoxDecoration(
                                                    color: t.accent,
                                                    shape: BoxShape.circle)),
                                            const SizedBox(width: 10),
                                            Expanded(
                                                child: Text(noticeLine(n),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: YText.label
                                                        .copyWith(
                                                            color: t.ink))),
                                          ]))),
                              if (open) const SizedBox(height: 6),
                            ]))))));
  }
}
