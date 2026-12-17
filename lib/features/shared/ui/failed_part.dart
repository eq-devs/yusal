import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/brand/yicons.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/service/settings/settings.dart';

/// What shows where a widget failed to build, in place of Flutter's grey
/// box (the error itself is already reported through
/// `FlutterError.onError`).
///
/// A small part of a page (a card, a row) becomes a quiet grey block with
/// at most an icon. A part that fills most of the screen gets one line and
/// one way out: back to the page underneath when there is one, otherwise
/// try again, which builds the failed widget once more.
///
/// It can be built anywhere, even above the app's theme, so it assumes no
/// Theme, Directionality, MediaQuery or Material above it.
class FailedPart extends StatefulWidget {
  const FailedPart({super.key});

  /// Sets [ErrorWidget.builder], once, at startup. Debug builds keep
  /// Flutter's red box with the message unless [details] is false.
  static void install({bool details = kDebugMode}) {
    if (details) return;
    ErrorWidget.builder = (_) => const FailedPart();
  }

  @override
  State<FailedPart> createState() => _FailedPartState();
}

class _FailedPartState extends State<FailedPart> {
  /// Each try fades the part in again, so a press that fails once more
  /// still shows it did something.
  int _tries = 0;

  /// Builds the failed widget again: this part is the child its build
  /// returned in place of what threw, so the parent is the one to rebuild.
  void _retry() {
    setState(() => _tries++);
    context.visitAncestorElements((failed) {
      failed.markNeedsBuild();
      return false;
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget part = LayoutBuilder(builder: (context, box) {
      final t = YTokens.of(context);
      final width = box.hasBoundedWidth
          ? box.maxWidth
          : box.minWidth.clamp(_unbounded, double.infinity);
      final height = box.hasBoundedHeight
          ? box.maxHeight
          : box.minHeight.clamp(_unbounded, double.infinity);
      final view = View.maybeOf(context);
      final screen = view == null
          ? const Size(390, 844)
          : view.physicalSize / view.devicePixelRatio;
      final page = box.hasBoundedWidth &&
          box.hasBoundedHeight &&
          width >= screen.width * 0.8 &&
          height >= screen.height * 0.5;
      return SizedBox(
          width: width,
          height: height,
          child: page ? _page(context, t) : _small(t, width, height));
    });
    if (Theme.of(context).extension<YTokens>() == null) {
      // Above the app's theme: the light look, never Material's default.
      part = Theme(data: buildPlatformTheme(YTokens.light), child: part);
    }
    if (Directionality.maybeOf(context) == null) {
      part = Directionality(textDirection: TextDirection.ltr, child: part);
    }
    return TweenAnimationBuilder<double>(
        key: ValueKey(_tries),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 200),
        builder: (context, opacity, child) =>
            Opacity(opacity: opacity, child: child),
        child: part);
  }

  /// Side along which nothing limits the part (a list, a row): it has no
  /// size of its own there.
  static const _unbounded = 56.0;

  Widget _small(YTokens t, double width, double height) => Semantics(
      label: failedText,
      child: DecoratedBox(
          decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(YRadius.row)),
          child: width >= yTouch && height >= yTouch
              ? Center(child: Icon(YIcons.imageOff, size: 20, color: t.faint))
              : null));

  Widget _page(BuildContext context, YTokens t) {
    final route = ModalRoute.of(context);
    final back = route != null && !route.isFirst;
    Widget body = Center(
        child: Padding(
            padding: const EdgeInsets.all(YSpace.xxl),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(failedText,
                  textAlign: TextAlign.center,
                  style: YText.body.copyWith(color: t.ink)),
              const SizedBox(height: YSpace.md),
              OutlinedButton(
                  onPressed: back ? () => closeOwnRoute(context) : _retry,
                  child: Text(back
                      ? tr3('返回', 'Артқа', 'Назад', 'Back',
                          ky: 'Артка', uz: 'Orqaga')
                      : tr3('重试', 'Қайталау', 'Повторить', 'Retry',
                          ky: 'Кайталоо', uz: 'Qayta urinish'))),
            ])));
    if (MediaQuery.maybeOf(context) != null) body = SafeArea(child: body);
    return Material(color: t.bg, child: body);
  }
}
