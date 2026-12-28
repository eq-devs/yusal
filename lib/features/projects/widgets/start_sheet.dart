import 'package:yusal/features/shared/model/models.dart' show maxHouseName;
import 'package:yusal/features/editor/engine/core/number_input.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/widgets/roof_picker.dart';

/// House sizes offered first, in metres.
const sizePresets = [(8, 10), (10, 12), (12, 10), (10, 13), (15, 10)];

/// What the size form hands back: a named house of [width] × [depth] mm
/// under [roof], or, with [sketch], one whose outline is drawn first.
typedef NewDesign = ({
  String name,
  int width,
  int depth,
  String roof,
  bool sketch
});

String defaultHouseName() => tr3('我的房屋', 'Менің үйім', 'Мой дом', 'My house',
    ky: 'Менин үйүм', uz: 'Mening uyim');

/// The "how to start" sheet. Its second page is the size form: choosing
/// "from dimensions" pushes the form in from the right inside the same
/// sheet, which grows to fit, instead of closing it for a dialog. Without
/// [ways] the sheet is the size form alone.
class StartSheet extends StatefulWidget {
  const StartSheet({super.key, this.ways});

  /// The first page; calls `toSize` to move on to the size form.
  final Widget Function(BuildContext context, VoidCallback toSize)? ways;
  @override
  State<StartSheet> createState() => _StartSheetState();
}

class _StartSheetState extends State<StartSheet> {
  late bool size = widget.ways == null;
  // Which way the pages last moved, so going back slides the other way.
  bool forward = true;

  void go(bool toSize) {
    Haptic.tick();
    setState(() {
      forward = toSize;
      size = toSize;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    final page = size
        ? NewDesignForm(
            key: const ValueKey('start-size'),
            onBack: widget.ways == null ? null : () => go(false))
        : KeyedSubtree(
            key: const ValueKey('start-ways'),
            child: widget.ways!(context, () => go(true)));
    return SafeArea(
        child: Padding(
            // The form stays above the keyboard.
            padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom),
            child: ConstrainedBox(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.88),
                child: AnimatedSize(
                    duration: reduced ? Duration.zero : Motion.enter,
                    curve: Motion.settle,
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                        duration: reduced ? Duration.zero : Motion.enter,
                        reverseDuration: reduced ? Duration.zero : Motion.fast,
                        switchInCurve: Motion.settle,
                        switchOutCurve: Curves.easeOut,
                        layoutBuilder: (current, previous) => Stack(
                                alignment: Alignment.topCenter,
                                children: [
                                  ...previous,
                                  if (current != null) current
                                ]),
                        transitionBuilder: (child, animation) {
                          // The page coming in travels a short way from
                          // the side it belongs on; the one leaving only
                          // fades, so the two never cross.
                          final incoming = child.key ==
                              ValueKey(size ? 'start-size' : 'start-ways');
                          final from = Offset(forward ? 0.18 : -0.18, 0);
                          return FadeTransition(
                              opacity: animation,
                              child: incoming
                                  ? SlideTransition(
                                      position: Tween(
                                              begin: from, end: Offset.zero)
                                          .animate(animation),
                                      child: child)
                                  : child);
                        },
                        child: page)))));
  }
}

/// Name, size (with a live outline and common sizes) and roof of a new
/// house. Pops the sheet with a [NewDesign].
class NewDesignForm extends StatefulWidget {
  const NewDesignForm({super.key, this.onBack});

  /// Back to the ways to start; null when the form is the whole sheet.
  final VoidCallback? onBack;
  @override
  State<NewDesignForm> createState() => _NewDesignFormState();
}

class _NewDesignFormState extends State<NewDesignForm> {
  final name = TextEditingController(text: defaultHouseName());
  final width = TextEditingController(text: '12');
  final depth = TextEditingController(text: '10');
  String? validation;
  String roof = 'gable';
  // The outline the editor then grows out of.
  final preview = GlobalKey();

  @override
  void dispose() {
    name.dispose();
    width.dispose();
    depth.dispose();
    super.dispose();
  }

  double? parse(TextEditingController c) {
    final v = parseNumber(c.text);
    return v == null || !v.isFinite ? null : v;
  }

  void submit() {
    final w = parse(width);
    final d = parse(depth);
    if (w == null || d == null || w < 3 || w > 100 || d < 3 || d > 100) {
      setState(() => validation = tr3(
          '宽和长都要在 3 到 100 米之间',
          'Ені мен ұзындығы 3–100 м аралығында болуы керек',
          'Ширина и длина должны быть от 3 до 100 м',
          'Width and length must be 3 to 100 m',
          ky: 'Туурасы жана узундугу 3 мөн 100 м ортосунда болушу керек',
          uz: 'Eni va uzunligi 3 dan 100 m gacha boʻlishi kerak'));
      return;
    }
    Haptic.tap();
    final outline = preview.currentContext;
    if (outline != null) ZoomOrigin.mark(outline);
    Navigator.pop<Object>(context, (
      name: name.text,
      width: (w * 1000).round(),
      depth: (d * 1000).round(),
      roof: roof,
      sketch: false
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final w = parse(width);
    final d = parse(depth);
    Widget size(TextEditingController c, String label) => TextField(
        textInputAction: TextInputAction.next,
        controller: c,
        onChanged: (_) => setState(() => validation = null),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, suffixText: unitM));
    final back = widget.onBack;
    return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        children: [
          SizedBox(
              height: 44,
              child: Stack(alignment: Alignment.center, children: [
                Text(
                    tr3('新建设计', 'Жаңа жоба', 'Новый проект', 'New design',
                        ky: 'Жаңы долбоор', uz: 'Yangi loyiha'),
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
                if (back != null)
                  Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                          key: const Key('start-back'),
                          style: TextButton.styleFrom(
                              padding: const EdgeInsets.only(right: 8),
                              visualDensity: VisualDensity.compact),
                          onPressed: back,
                          icon: const Icon(YIcons.chevronLeft,
                              size: 16),
                          label: Text(tr3('返回', 'Артқа', 'Назад', 'Back',
                              ky: 'Артка', uz: 'Orqaga')))),
                Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                        style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact),
                        onPressed: () => Navigator.pop(context),
                        child: Text(tr3('取消', 'Болдырмау', 'Отмена', 'Cancel',
                            ky: 'Жокко чыгаруу', uz: 'Bekor qilish')))),
              ])),
          const SizedBox(height: 4),
          TextField(
              controller: name,
              inputFormatters: [
                LengthLimitingTextInputFormatter(maxHouseName)
              ],
              decoration: InputDecoration(
                  labelText: tr3('设计名称', 'Жоба атауы', 'Название проекта',
                      'Design name',
                      ky: 'Долбоордун аталышы', uz: 'Loyiha nomi'))),
          const SizedBox(height: 12),
          // Live outline: the numbers become a shape.
          Container(
              key: preview,
              height: 150,
              decoration: BoxDecoration(
                  color: t.room, borderRadius: BorderRadius.circular(16)),
              child: CustomPaint(
                  painter:
                      _SizePreviewPainter(w, d, t.accent, t.ink, t.muted))),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final (pw, pd) in sizePresets)
              ChoiceChip(
                  label: Text('$pw×$pd'),
                  visualDensity: VisualDensity.compact,
                  selected: w == pw && d == pd,
                  onSelected: (_) {
                    Haptic.tick();
                    setState(() {
                      width.text = '$pw';
                      depth.text = '$pd';
                      validation = null;
                    });
                  }),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: size(
                    width,
                    tr3('面宽（左右）', 'Ені (солдан оңға)',
                        'Ширина (слева направо)', 'Width (left to right)',
                        ky: 'Туурасы (солдон оңго)',
                        uz: 'Eni (chapdan oʻngga)'))),
            const SizedBox(width: 10),
            Expanded(
                child: size(
                    depth,
                    tr3('进深（上下）', 'Ұзындығы (жоғары-төмен)',
                        'Длина (сверху вниз)', 'Length (top to bottom)',
                        ky: 'Узундугу (үстүдөн ылдый)',
                        uz: 'Uzunligi (tepadan pastga)'))),
          ]),
          const SizedBox(height: 12),
          // The roof is chosen up front and can be changed any time later.
          Text(tr3('屋顶', 'Шатыр', 'Крыша', 'Roof', ky: 'Чатыр', uz: 'Tom'),
              style: TextStyle(fontSize: 12.5, color: t.muted)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final style in roofStyles)
              ChoiceChip(
                  key: ValueKey('new-roof-$style'),
                  avatar: RoofIcon(style,
                      size: 14, color: roof == style ? t.panel : t.ink),
                  showCheckmark: false,
                  label: Text(roofStyleName(style)),
                  visualDensity: VisualDensity.compact,
                  selected: roof == style,
                  onSelected: (_) {
                    Haptic.tick();
                    setState(() => roof = style);
                  }),
          ]),
          if (validation != null)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(validation!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error))),
          const SizedBox(height: 14),
          FilledButton(
              onPressed: submit,
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48)),
              child: Text(tr3('开始设计', 'Бастау', 'Начать', 'Start',
                  ky: 'Баштоо', uz: 'Boshlash'))),
          if (back == null)
            // Opened straight at the sizes: drawing the outline is the
            // other way in.
            Center(
                child: TextButton.icon(
                    onPressed: () => Navigator.pop<Object>(context, (
                          name: name.text,
                          width: 0,
                          depth: 0,
                          roof: roof,
                          sketch: true
                        )),
                    icon: const Icon(YIcons.sketch),
                    label: Text(tr3('在画布上拖出外形', 'Пішінді сызып беру',
                        'Нарисовать контур', 'Draw the outline',
                        ky: 'Контурду чийүү', uz: 'Konturni chizish')))),
        ]);
  }
}


/// The house outline at scale with its two sizes and the floor area.
class _SizePreviewPainter extends CustomPainter {
  const _SizePreviewPainter(this.w, this.d, this.accent, this.ink, this.muted);
  final double? w;
  final double? d;
  final Color accent;
  final Color ink;
  final Color muted;

  @override
  void paint(Canvas canvas, Size size) {
    final w = this.w;
    final d = this.d;
    if (w == null || d == null || w <= 0 || d <= 0) return;
    const pad = 22.0;
    final k = math.min((size.width - pad * 2) / w, (size.height - pad * 2) / d);
    final rect = Rect.fromCenter(
        center: size.center(Offset.zero) + const Offset(6, -4),
        width: w * k,
        height: d * k);
    canvas
      ..drawRect(rect, Paint()..color = accent.withValues(alpha: 0.12))
      ..drawRect(
          rect,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = ink);
    void label(String text, Offset at,
        {bool vertical = false, double size = 11}) {
      final tp = TextPainter(
          text: TextSpan(
              text: text,
              style: TextStyle(
                  fontSize: size, color: vertical || size < 12 ? muted : ink)),
          textDirection: TextDirection.ltr)
        ..layout();
      canvas
        ..save()
        ..translate(at.dx, at.dy);
      if (vertical) canvas.rotate(-math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
      tp.dispose();
    }

    String m(double v) =>
        v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
    label('${m(w)} m', Offset(rect.center.dx, rect.top - 9));
    label('${m(d)} m', Offset(rect.left - 10, rect.center.dy), vertical: true);
    label('${(w * d).toStringAsFixed(0)} m²', rect.center, size: 13);
  }

  @override
  bool shouldRepaint(covariant _SizePreviewPainter old) =>
      old.w != w || old.d != d || old.accent != accent;
}
