import 'dart:async';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/features/editor/util/line_specs.dart';
import 'package:yusal/features/editor/util/safety_notes.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/analysis/builder_prices.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/heat_loss.dart';
import 'package:yusal/features/editor/engine/core/analysis/house_estimate.dart';
import 'package:yusal/features/editor/engine/core/analysis/material_prices.dart';
import 'package:yusal/features/editor/repository/share_repository.dart';
import 'package:yusal/features/editor/widgets/builder_links_page.dart';
import 'package:yusal/features/editor/engine/render2d/planning_names.dart';
import 'package:yusal/features/shared/ui/scope.dart'
    show attempt, pushPage, requireLogin, toast;
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// The lines a builder is asked to price: the estimate's own lines (not
/// the user's extra ones, which have no price key), one per key with the
/// quantities added up, named and specified in the sender's language.
List<ShareLine> builderLines(CostEstimate e, HouseDocument doc, HeatLoss loss) {
  final kits = lineKits(e.purchases);
  final byKey = <String, ShareLine>{};
  for (final l in e.lines) {
    if (l.custom || l.quantity <= 0) continue;
    final old = byKey[l.key];
    byKey[l.key] = (
      key: l.key,
      name: costLineName(l.key),
      quantity: (old?.quantity ?? 0) + l.quantity,
      unit: unitName(l.unit),
      spec: old != null
          ? old.spec
          : lineSpec(doc, loss, l, kits[l.key] ?? const [])
    );
  }
  return byKey.values.take(maxShareLines).toList();
}

/// A picture small enough for a link: a JPEG of at most [side] pixels a
/// side, null when it cannot be made that small.
Future<List<int>?> _linkPicture(Uint8List? png, {required int side}) async {
  if (png == null) return null;
  try {
    for (final quality in [80, 60]) {
      final small = await FlutterImageCompress.compressWithList(png,
          minWidth: side, minHeight: side, quality: quality);
      if (small.isNotEmpty && small.length <= maxSharePicture) return small;
    }
  } catch (e, s) {
    // No compressor on this platform: the picture goes as it is, if it fits.
    FirebaseSetup.report(e, s, where: 'builder_link.picture');
  }
  return png.length <= maxSharePicture ? png : null;
}

String get _pricesNotSet => tr3(
    '这些价格用不上',
    'Бұл бағаларды қолдану мүмкін болмады',
    'Эти цены не удалось внести',
    "These prices couldn't be used",
    ky: 'Бул бааларды киргизүү мүмкүн болбоду',
    uz: 'Bu narxlarni kiritib boʻlmadi');

/// The house as a link a builder opens and prices, and their prices back
/// in the estimate.
extension BuilderLinkPart on HouseEditorState {
  Future<void> openBuilderLinks() async {
    if (!await requireLogin(context) || !mounted) return;
    await pushPage<void>(
        context,
        (_) => BuilderLinksPage(
            projectId: widget.entry.id,
            currency: estimate.currency,
            fingerprint: houseFingerprint(history.present, derived),
            onSend: sendBuilderLink,
            onUse: useBuilderPrices));
  }

  /// Sends the link of the house as it is now: the one already made for
  /// it, or a new one. [page] is the page asking.
  Future<void> sendBuilderLink(
      BuildContext page, List<BuilderLink> links) async {
    await save();
    if (!mounted || !page.mounted || editor.dirty) return;
    final revision = editor.savedRevision;
    final doc = history.present;
    // The builder answers in the terms the page now asks for, so only a link
    // made with them is sent again.
    var link = links
        .where((l) =>
            !l.revoked &&
            l.designUpdatedAt == revision &&
            l.fingerprint.isNotEmpty)
        .firstOrNull;
    if (link == null) {
      final e = estimate;
      final lines = builderLines(e, doc, heatLoss(doc, derived));
      if (lines.isEmpty) {
        toast(
            page,
            tr3(
                '房子里还没有可报价的东西',
                'Үйде әзірге бағалайтын ештеңе жоқ',
                'В доме пока нечего оценивать',
                'There is nothing in the house to price yet',
                ky: 'Үйдө азырынча баалай турган эч нерсе жок',
                uz: 'Uyda hozircha narxlanadigan narsa yoʻq'));
        return;
      }
      final repo = ref.read(shareRepositoryProvider);
      final input = drawingInput();
      final footprint = doc.footprint;
      link = await attempt(page, () async {
        Uint8List? scene;
        Uint8List? plan;
        // The link is worth sending without a picture: one that fails
        // or takes too long is left out.
        const wait = Duration(seconds: 20);
        try {
          scene = await sceneStill.png(longSide: 1280).timeout(wait);
        } catch (e, s) {
          FirebaseSetup.report(e, s, where: 'builder_link.scene');
        }
        try {
          plan = await buildPlanPng(input, 0).timeout(wait);
        } catch (e, s) {
          FirebaseSetup.report(e, s, where: 'builder_link.plan');
        }
        return repo.create(
            projectId: widget.entry.id,
            name: doc.meta.name,
            summary:
                '${(footprint.width / 1000).toStringAsFixed(1)} × ${(footprint.depth / 1000).toStringAsFixed(1)} $unitM · ${doc.floors.length} ${tr3('层', 'қабат', 'эт.', 'fl.', ky: 'каб.', uz: 'qav.')} · ${e.buildingArea.toStringAsFixed(0)} $unitM2',
            currency: e.currency.name,
            lang: appLang.name,
            designUpdatedAt: revision,
            fingerprint: houseFingerprint(doc, derived),
            seismic: seismicNote(doc.extras.cost.region),
            lines: lines,
            picture: await _linkPicture(scene, side: 1280),
            plan: await _linkPicture(plan, side: 1600));
      });
      if (link == null) return;
      Funnel.builderLinkCreated();
      if (!page.mounted) return;
    }
    final text = '${doc.meta.name}\n${link.url}';
    try {
      if (!kIsWeb) {
        final box = page.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
            text: text,
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size));
        return;
      }
    } catch (e, s) {
      // No share sheet here: the link is copied instead.
      FirebaseSetup.report(e, s, where: 'builder_link.share');
    }
    await Clipboard.setData(ClipboardData(text: link.url));
    if (page.mounted) {
      toast(
          page,
          tr3('链接已复制', 'Сілтеме көшірілді', 'Ссылка скопирована', 'Link copied',
              ky: 'Шилтеме көчүрүлдү', uz: 'Havola nusxalandi'));
    }
  }

  /// Takes a builder's prices into the estimate as one step, so one undo
  /// puts the old prices back. Prices for lines the house no longer has
  /// are left out.
  void useBuilderPrices(BuilderQuote quote) {
    final covers = quote.covers;
    if (covers == null) return;
    final doc = history.present;
    // Also reads the price list, as every estimate on screen does.
    if (quote.currency case final c? when c != estimate.currency) return;
    final plan = builderPriceSteps(
        houseEstimate(withoutFoldedPrices(doc),
            book: priceBook, currency: languageCurrency),
        doc.extras.cost,
        covers,
        quote.prices);
    final ids = CommandContext(
        newId: () => const Uuid().v4(),
        now: () => DateTime.now().toUtc().toIso8601String());
    var state = presentState;
    for (final args in plan.steps) {
      final result = executeCommand(state, DesignCommand('SetCost', args), ids);
      // All of them or none: a part of an offer is another offer.
      if (result is! Applied) {
        notify(_pricesNotSet);
        return;
      }
      state = result.newState;
    }
    if (plan.used == 0) {
      notify(_pricesNotSet);
      return;
    }
    update(() {
      if (editor.commitState(state)) {
        changed();
        Funnel.builderPricesUsed();
      }
    });
    // A price that found no place in the estimate is said, not lost.
    final given = quote.prices.values.where((p) => p > 0).length;
    final some = plan.used < given ? ': ${plan.used} / $given' : '';
    notify(
        '${tr3('已用上 ${quote.name} 的价格', '${quote.name} бағалары енгізілді',
            'Цены от ${quote.name} внесены', 'Prices from ${quote.name} set',
            ky: '${quote.name} баалары киргизилди',
            uz: '${quote.name} narxlari kiritildi')}$some',
        undo: undo);
  }
}
