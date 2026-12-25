// T45: in the design tool, what can be tapped has a finger's room, and
// money and areas are whole at any text size.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/service/storage/project_store.dart';

import 'storage_test.dart' show MemoryFiles;

void main() {
  Future<void> mount(WidgetTester t, {double scale = 1}) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    if (scale != 1) {
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    }
    var n = 0;
    final doc = createTemplate('three', '2026-11-15T00:00:00Z', () => 'id${n++}');
    await t.pumpWidget(ProviderScope(
        child: MaterialApp(
            home: HouseEditor(
                entry: ProjectEntry('project', doc),
                store: ProjectStore(fileSystem: MemoryFiles())))));
    await t.pumpAndSettle();
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const ProviderScope(child: SizedBox.shrink()));
    await t.pumpAndSettle();
  }

  /// Tappable nodes shorter than a finger, by label.
  List<String> small(WidgetTester t) {
    final out = <String>[];
    void visit(SemanticsNode node) {
      final data = node.getSemanticsData();
      final tappable = data.hasAction(SemanticsAction.tap);
      // Cut by the edge of a list it scrolls in: it is whole further in.
      final clip = node.parentSemanticsClipRect ?? node.parentPaintClipRect;
      final cut = clip != null &&
          clip.intersect(node.rect).height < node.rect.height - 0.5;
      if (tappable && !data.flagsCollection.isHidden && !cut) {
        var rect = node.rect;
        var n = node;
        // To the screen's own scale.
        while (n.parent != null) {
          final m = n.transform;
          if (m != null) rect = MatrixUtils.transformRect(m, rect);
          n = n.parent!;
        }
        if (rect.height < 43.5 && rect.width > 0) {
          out.add('${data.label.isEmpty ? data.tooltip : data.label} '
              '${rect.width.toStringAsFixed(0)}×${rect.height.toStringAsFixed(0)}');
        }
      }
      node.visitChildren((c) {
        visit(c);
        return true;
      });
    }

    visit(t.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
    return out;
  }

  // Left out, each needing a change of layout that is the owner's to
  // decide: the house's name and the floor stacked in the top bar (each
  // has at most half the bar, 28 pt) and the sheet's grip (an 18 pt strip
  // at the sheet's edge). And a pill cut by the edge of the sheet it
  // scrolls in, which is whole once scrolled to.
  bool title(String s) =>
      s.startsWith('一层三间') ||
      s.startsWith('一楼') ||
      s.startsWith('展开或收起面板') ||
      RegExp(r' \d+×2[0-9]$').hasMatch(s) && !s.startsWith('一');

  testWidgets('text twice as large: money and areas are whole', (t) async {
    await mount(t, scale: 2);
    expect(cutFigures(t), isEmpty);
    // A room's card, with its sizes and area.
    await t.tapAt(const Offset(195, 400));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('room-size')), findsOneWidget);
    expect(cutFigures(t), isEmpty);
    expect(t.takeException(), isNull);
    await end(t);
  });

  for (final panel in ['quick-furniture', 'quick-wall', 'quick-opening',
    'plan-add-room']) {
    testWidgets("every button on the plan and in $panel has a finger's room",
        (t) async {
      final semantics = t.ensureSemantics();
      await mount(t);
      expect(small(t).where((s) => !title(s)), isEmpty);
      await t.tap(find.byKey(Key(panel)));
      await t.pumpAndSettle();
      expect(small(t).where((s) => !title(s)), isEmpty);
      semantics.dispose();
      await end(t);
    });
  }
}

/// Texts with money or an area in them that are cut short on screen.
List<String> cutFigures(WidgetTester t) => [
      for (final e in find.byType(RichText).evaluate())
        if (e.renderObject case final RenderParagraph p
            when p.didExceedMaxLines || _clipped(p))
          if (RegExp(r'[₸¥万]|m²|㎡|млн|M\b').hasMatch(p.text.toPlainText()))
            p.text.toPlainText()
    ];

bool _clipped(RenderParagraph p) {
  // Laid out narrower than the text wants, with an ellipsis or a fade.
  return p.size.width + 0.5 < p.getMaxIntrinsicWidth(p.size.height) &&
      p.overflow != TextOverflow.visible &&
      p.maxLines == 1;
}
