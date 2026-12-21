import 'package:flutter/material.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/settings/settings.dart';

/// The drawing set, sheet by sheet: one large, the rest as thumbnails to
/// pick from, and the button that makes the PDF of them all.
class DrawingsPage extends StatefulWidget {
  const DrawingsPage({super.key, required this.sheets, required this.onExport});
  final List<DrawingSheet> sheets;
  final Future<void> Function() onExport;

  @override
  State<DrawingsPage> createState() => _DrawingsPageState();
}

class _DrawingsPageState extends State<DrawingsPage> {
  int _shown = 0;

  Widget _paper(DrawingSheet sheet, {required Color edge, double width = 1}) =>
      AspectRatio(
          aspectRatio: sheetWidth / sheetHeight,
          child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration:
                  BoxDecoration(border: Border.all(color: edge, width: width)),
              child: RepaintBoundary(
                  child: FittedBox(
                      child: SizedBox(
                          width: sheetWidth,
                          height: sheetHeight,
                          child: CustomPaint(painter: _SheetPainter(sheet)))))));

  @override
  Widget build(BuildContext context) {
    final t = Tokens.of(context);
    final sheets = widget.sheets;
    final sheet = sheets[_shown];
    return Scaffold(
        appBar: AppBar(
            leading: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                icon: const Icon(YIcons.close),
                onPressed: () => Navigator.of(context).pop()),
            title: Text(tr3('图纸', 'Сызбалар', 'Чертежи', 'Drawings', ky: 'Чиймелер', uz: 'Chizmalar'))),
        body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  // Pinched open to read the small print.
                  child: InteractiveViewer(
                      maxScale: 6,
                      child: Center(child: _paper(sheet, edge: t.line))))),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('${sheet.title} · ${_shown + 1} / ${sheets.length}',
                  key: const Key('drawings-shown'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: t.muted))),
          SizedBox(
              height: 112,
              child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                  itemCount: sheets.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, i) => Semantics(
                      button: true,
                      selected: i == _shown,
                      label: sheets[i].title,
                      excludeSemantics: true,
                      child: InkWell(
                          key: Key('sheet-$i'),
                          onTap: () => setState(() => _shown = i),
                          child: SizedBox(
                              width: 96,
                              child: Column(children: [
                                _paper(sheets[i],
                                    edge: i == _shown ? t.ink : t.line,
                                    width: i == _shown ? 2 : 1),
                                const SizedBox(height: 4),
                                Text(sheets[i].title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: i == _shown
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: i == _shown ? t.ink : t.muted)),
                              ])))))),
        ]),
        bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: FilledButton(
                key: const Key('drawings-export'),
                style:
                    FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: widget.onExport,
                child: Text(tr3('导出 PDF', 'PDF шығару', 'Экспорт в PDF', 'Export PDF', ky: 'PDF чыгаруу', uz: 'PDF eksport')))));
  }
}

class _SheetPainter extends CustomPainter {
  const _SheetPainter(this.sheet);
  final DrawingSheet sheet;

  @override
  void paint(Canvas canvas, Size size) => sheet.paint(canvas);

  @override
  bool shouldRepaint(_SheetPainter old) => !identical(old.sheet, sheet);
}
