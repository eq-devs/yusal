import 'package:yusal/service/storage/design_file.dart';
import 'package:yusal/features/shared/ui/widgets.dart' show confirmAlert;
import 'package:yusal/features/shared/ui/components.dart' show SettingsRow;
import 'package:yusal/features/shared/ui/toast.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/commands/house_layout.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import 'package:yusal/features/editor/engine/core/commands/kz_template.dart';
import 'package:yusal/features/editor/engine/core/geometry/derived_house.dart';
import 'package:yusal/features/editor/engine/render2d/floor_plan_painter.dart';
import 'package:yusal/features/editor/engine/render2d/project_preview.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/service/storage/house_import.dart';
import 'package:yusal/service/storage/last_open.dart';
import 'package:yusal/features/editor/widgets/footprint_sketch.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/utils/image_bytes.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/editor/engine/render2d/furniture_names.dart';
import 'package:yusal/features/shared/motion/motion.dart';
import 'package:yusal/features/voice/state/session.dart';
import 'package:yusal/features/voice/actions/houses.dart';
import 'package:yusal/features/voice/state/screen.dart';
import 'package:yusal/features/editor/model/house_wish.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/widgets/roof_picker.dart';
import 'package:yusal/features/projects/widgets/start_sheet.dart';

/// What a page that draws its own list of designs needs from [HouseHome]:
/// the designs and everything that can be done with them. [HouseHome]
/// keeps the logic (storage, import, templates, export) in one place.
abstract interface class DesignList {
  /// False until the first read of the store has finished.
  bool get loaded;
  List<ProjectEntry> get projects;

  /// Files that could not be read: id → reason.
  Map<String, String> get corruptProjects;
  String? get error;

  /// Starts a design from its size (or, with [sketch], by drawing it).
  Future<void> create({bool sketch = false});

  /// Opens the "how to start" sheet, or starts from template [key].
  Future<void> createFromTemplate([String? key]);
  Future<void> import();

  /// Opens a design in the design tool, on [tab] when one is named.
  Future<void> open(ProjectEntry entry, {String? tab});

  /// [anchor] is where the share sheet points on a tablet.
  Future<void> export(ProjectEntry entry, BuildContext anchor);

  /// Moves it to the trash at once and offers to take it back. [undo]
  /// is kept for callers; every place deletes the same way.
  Future<void> delete(ProjectEntry entry, {bool undo = false});

  /// Gives the design a new name, here in the list.
  Future<void> rename(ProjectEntry entry, String name);

  /// A second design like [entry], to try another way without losing
  /// this one.
  Future<void> duplicate(ProjectEntry entry);

  /// Puts the designs in the order of [ids] and keeps it.
  Future<void> reorder(List<String> ids);
  Future<void> deleteCorrupt(String id);

  /// The damaged file as it is, to keep or send for help.
  Future<void> exportCorrupt(String id, BuildContext anchor);

  /// Designs in the trash, newest first; each can come back.
  List<TrashedProject> get trash;
  Future<void> restore(String id);

  /// Removes a design in the trash for good.
  Future<void> purge(String id);

  /// Designs on this device that belong to an account not signed in now.
  int get hiddenForAccount;

  /// Earlier versions of a design kept on this device, newest first.
  Future<List<ProjectVersion>> versions(String id);

  /// An earlier version to look at; null when it won't open.
  Future<HouseDocument?> readVersion(String id, ProjectVersion version);

  /// Puts a design back as it was; false when that version won't open.
  Future<bool> restoreVersion(String id, ProjectVersion version);

  /// The example house's plan, for an empty state or a template row,
  /// drawn with the palette found at [context].
  Widget examplePreview(BuildContext context);
}

class HouseHome extends ConsumerStatefulWidget {
  const HouseHome(
      {super.key,
      this.store,
      this.onFindBuilders,
      this.onPublishPost,
      this.onBackup,
      this.reload,
      this.createRequest,
      this.signIn,
      this.builder});
  final ProjectStore? store;

  /// Asked before a house is raised from the questions: the platform
  /// signs the person in; without it nothing is asked.
  final Future<bool> Function(BuildContext context)? signIn;

  /// Draws the list instead of the drafting-table page; the platform's
  /// "My houses" tab uses it to show the designs in its own look.
  final Widget Function(BuildContext context, DesignList list)? builder;

  /// Platform hooks: publish a demand from a design and back it up. The
  /// design tool works without them.
  final void Function(ProjectEntry entry)? onFindBuilders;
  final void Function(ProjectEntry entry)? onPublishPost;
  final void Function(ProjectEntry entry)? onBackup;

  /// Fires when designs were added from outside, e.g. restored backups.
  final Listenable? reload;

  /// Fires when another screen asks to start a new design (template picker).
  final Listenable? createRequest;
  @override
  ConsumerState<HouseHome> createState() => _HouseHomeState();
}

/// Templates: key → (Chinese, Kazakh, size in metres).
const _templateNames = {
  'kz': ('哈萨克乡村住宅', 'Қазақ ауыл үйі', '10 × 13'),
  'three': ('一层三间', 'Бір қабат, үш бөлме', '12 × 10'),
  'five': ('一层五间', 'Бір қабат, бес бөлме', '15 × 10'),
  'two': ('两层住宅', 'Екі қабатты үй', '12 × 10'),
};

/// Common plot-friendly sizes (width × depth, metres) offered when a
/// design starts from its size.

/// Room names of the village-house template in the current language.
Map<String, String> kazakhTemplateNames() => isKy
    ? const {
        'b1': 'Уктоочу бөлмө 1',
        'b2': 'Уктоочу бөлмө 2',
        'cor': 'Коридор',
        'ent': 'Кире бериш',
        'boil': 'Казандык',
      }
    : isUz
        ? const {
            'b1': 'Yotoqxona 1',
            'b2': 'Yotoqxona 2',
            'cor': 'Koridor',
            'ent': 'Dahliz',
            'boil': 'Qozonxona',
          }
        : isEn
            ? const {
                'b1': 'Bedroom 1',
                'b2': 'Bedroom 2',
                'cor': 'Corridor',
                'ent': 'Hallway',
                'boil': 'Boiler room',
              }
            : isRu
                ? const {
                    'b1': 'Спальня 1',
                    'b2': 'Спальня 2',
                    'cor': 'Коридор',
                    'ent': 'Прихожая',
                    'boil': 'Котельная',
                  }
                : appLang == AppLang.kk
                    ? const {
                        'b1': 'Жатын бөлме 1',
                        'b2': 'Жатын бөлме 2',
                        'cor': 'Дәліз',
                        'ent': 'Кіреберіс',
                        'boil': 'Қазандық',
                      }
                    : const {
                        'b1': '卧室 1',
                        'b2': '卧室 2',
                        'cor': '走廊',
                        'ent': '门厅',
                        'boil': '锅炉房',
                      };

class _HouseHomeState extends ConsumerState<HouseHome>
    implements DesignList, HouseLibrary {
  late final store =
      widget.store ?? ProjectStore(previewRenderer: renderProjectPreview);
  static const importChannel = MethodChannel('yusal/house_import');
  @override
  List<ProjectEntry> projects = [];
  @override
  String? error;
  @override
  bool loaded = false;
  @override
  Map<String, String> get corruptProjects => store.corruptProjects;

  /// The featured template, built once for its preview drawing.
  static HouseDocument? featured;
  static DerivedHouse? featuredDerived;

  @override
  void initState() {
    super.initState();
    HouseLibrary.instance = this;
    widget.reload?.addListener(refresh);
    widget.createRequest?.addListener(_onCreateRequest);
    refresh().then((_) => reopenLast());
    if (!kIsWeb) {
      importChannel.setMethodCallHandler((call) async {
        if (call.method == 'importFile') await receiveFile(call.arguments);
      });
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final pending =
              await importChannel.invokeListMethod<Object?>('getPending');
          for (final file in pending ?? <Object?>[]) {
            await receiveFile(file);
          }
        } on MissingPluginException {
          /* Widget tests and unsupported desktop platforms. */
        }
      });
    }
  }

  @override
  void dispose() {
    if (identical(HouseLibrary.instance, this)) HouseLibrary.instance = null;
    widget.reload?.removeListener(refresh);
    widget.createRequest?.removeListener(_onCreateRequest);
    if (!kIsWeb) importChannel.setMethodCallHandler(null);
    super.dispose();
  }

  void message(String text) {
    if (mounted) {
      showToast(context, text);
    }
  }

  String _importProblem(LoadResult read) => needsNewerApp(read)
      ? corruptReason(newerFile)
      : tr3(
          '这个文件的内容有误，无法打开',
          'Файлдың мазмұны қате, ашу мүмкін емес',
          'Файл повреждён, открыть нельзя',
          "The file is damaged and can't be opened",
          ky: 'Файл бузулган, аны ачуу мүмкүн эмес',
          uz: 'Fayl buzilgan, uni ochib boʻlmaydi');

  Future<void> receiveFile(Object? payload) async {
    if (!mounted || payload is! Map) return;
    if (payload['bytes'] is! Uint8List) {
      message(payload['error'] == 'FILE_TOO_LARGE'
          ? tr3(
              '文件超过 10 MiB，无法打开',
              'Файл 10 MiB-тан үлкен, ашу мүмкін емес',
              'Файл больше 10 МиБ, открыть нельзя',
              "The file is over 10 MiB and can't be opened",
              ky: 'Файл 10 MiB ашык, аны ачуу мүмкүн эмес',
              uz: 'Fayl 10 MiB dan katta, uni ochib boʻlmaydi')
          : tr3(
              '无法读取设计文件',
              'Жоба файлын оқу мүмкін емес',
              'Не удалось прочитать файл проекта',
              "Couldn't read the design file",
              ky: 'Долбоор файлын окуу мүмкүн болбоду',
              uz: 'Loyiha faylini oʻqib boʻlmadi'));
      return;
    }
    final loaded = loadImported(payload['bytes'] as Uint8List);
    if (!loaded.isSuccess) {
      message(_importProblem(loaded));
      return;
    }
    try {
      final id = await store.createProject(loaded.document!);
      Funnel.designCreated(DesignSource.import);
      if (mounted) await open(ProjectEntry(id, loaded.document!));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.import_save');
      message(tr3(
          '无法保存导入的设计',
          'Импортталған жобаны сақтау мүмкін емес',
          'Не удалось сохранить импортированный проект',
          "Couldn't save the imported design",
          ky: 'Импорттолгон долбоорду сактоо мүмкүн болбоду',
          uz: 'Import qilingan loyihani saqlab boʻlmadi'));
    }
  }

  /// After a reload or restart, go straight back to the design that was
  /// being edited.
  Future<void> reopenLast() async {
    final id = await LastOpenProject.read();
    if (id == null || !mounted) return;
    final entry = projects.where((p) => p.id == id).firstOrNull;
    if (entry == null) {
      await LastOpenProject.write(null);
      return;
    }
    await open(entry);
  }

  Future<void> refresh() async {
    try {
      final list = await store.listProjects();
      if (mounted) {
        setState(() {
          loaded = true;
          projects = list;
          error = store.indexWarning == null
              ? null
              : tr3(
                  '设计都在，列表暂时没更新。',
                  'Жобалар сақталған, тізім жаңартылмады.',
                  'Проекты на месте, список пока не обновился.',
                  "Your designs are safe; the list hasn't updated yet.",
                  ky: 'Долбоорлор сакталган, тизме жаңыланган жок.',
                  uz: 'Loyihalar saqlangan, roʻyxat yangilanmadi.');
        });
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.list');
      if (mounted) {
        setState(() {
          loaded = true;
          projects = [];
          error = tr3(
              '暂时无法读取设计，请稍后重试',
              'Жобаларды оқу мүмкін болмады, кейін қайталаңыз',
              'Не удалось прочитать проекты, попробуйте позже',
              "Couldn't read the designs; try again later",
              ky: 'Долбоорлорду окуу мүмкүн болбоду; кийинчерээк кайталаңыз',
              uz: 'Loyihalarni oʻqib boʻlmadi; keyinroq qayta urining');
        });
      }
    }
  }

  /// "＋ → 从零画" opens the size dialog straight away: one step to a
  /// house, not two choosers in a row.
  /// "Design my house": how to start, the questions first (how big, how
  /// many floors and bedrooms), then sizes, a sketch or a template.
  void _onCreateRequest() {
    if (mounted) createFromTemplate();
  }

  @override
  Future<void> open(ProjectEntry entry, {String? tab}) async {
    try {
      final document = await store.openProject(entry.id);
      if (!mounted) return;
      // From a touched card the editor grows out of that card.
      await Navigator.of(context).push(ZoomPageRoute<void>(
          builder: (_) => HouseEditor(
              entry: ProjectEntry(entry.id, document),
              store: store,
              initialTab: tab)));
      await refresh();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.open');
      message(tr3(
          '这个设计无法打开，请检查文件',
          'Жобаны ашу мүмкін емес, файлды тексеріңіз',
          'Не удалось открыть проект, проверьте файл',
          "Couldn't open the design; check the file",
          ky: 'Долбоорду ачуу мүмкүн болбоду; файлды текшериңиз',
          uz: 'Loyihani ochib boʻlmadi; faylni tekshiring'));
    }
  }

  @override
  List<({String id, String name})> get designs =>
      [for (final p in projects) (id: p.id, name: p.document.meta.name)];

  /// Closes an open editor, saving it first, so a design opened by voice
  /// is not stacked on top of another.
  Future<void> _closeEditor() async {
    for (final s in VoiceScreens.mounted.toList()) {
      if (s is DesignHost) await (s as DesignHost).saveNow();
    }
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    await refresh();
  }

  @override
  Future<void> openDesign(String id) async {
    await _closeEditor();
    final entry = projects.where((p) => p.id == id).firstOrNull;
    // Not awaited: it completes when the editor closes.
    if (entry != null && mounted) open(entry);
  }

  @override
  Future<void> addDesign(HouseDocument doc) async {
    await _closeEditor();
    final id = await store.createProject(doc);
    Funnel.designCreated(DesignSource.voice);
    if (mounted) open(ProjectEntry(id, doc));
  }

  @override
  HouseDocument newDesign(String template,
      {String? name, int? width, int? depth}) {
    var doc = template == 'blank'
        ? withRoof(
            createHouse(
                name: tr3('我的房屋', 'Менің үйім', 'Мой дом', 'My house',
                    ky: 'Менин үйүм', uz: 'Mening uyim'),
                width: width ?? 12000,
                depth: depth ?? 10000,
                columns: 1,
                rows: 1,
                initialRoom: true,
                timestamp: DateTime.now().toUtc().toIso8601String(),
                newId: () => const Uuid().v4()),
            'gable')
        : buildTemplate(template);
    if (name != null && name.trim().isNotEmpty) {
      doc = composeDocument(
          Meta(
              name: name.trim(),
              createdAt: doc.meta.createdAt,
              updatedAt: doc.meta.updatedAt),
          extractDesignState(doc));
    }
    return doc;
  }

  HouseDocument buildTemplate(String key) {
    final now = DateTime.now().toUtc().toIso8601String();
    if (key == 'kz') {
      return createKazakhTemplate(now, () => const Uuid().v4(),
          name: tr3('哈萨克乡村住宅', 'Қазақ ауыл үйі', 'Казахский сельский дом',
              'Kazakh village house',
              ky: 'Казак айылындагы үй', uz: 'Qozoq qishlogʻidagi uy'),
          names: kazakhTemplateNames());
    }
    final names = _templateNames[key];
    return createTemplate(key, now, () => const Uuid().v4(),
        name: names == null ? null : tr(names.$1, names.$2));
  }

  /// Template drawings for the start sheet, built once.
  static final _templatePreviews = <String, (HouseDocument, DerivedHouse)>{};

  Widget templatePreview(String key) {
    final t = Tokens.of(context);
    try {
      final (doc, derived) = _templatePreviews.putIfAbsent(key, () {
        final d = key == 'kz'
            ? createKazakhTemplate(
                '2026-01-01T00:00:00Z', () => 'preview${_featuredIds++}',
                names: kazakhTemplateNames())
            : createTemplate(
                key, '2026-01-01T00:00:00Z', () => 'preview${_featuredIds++}');
        return (d, deriveHouse(d));
      });
      return CustomPaint(
          painter: FloorPlanPainter(derived.floors.first.base,
              {for (final r in doc.floors.first.rooms) r.id: ''}, const {},
              openings: derived.floors.first.openings,
              tokens: t,
              showDimensions: false,
              showLabels: false,
              viewportInsets: const EdgeInsets.all(6)));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.template_preview');
      return Icon(YIcons.home, color: t.muted);
    }
  }

  /// How to start: from a size, by sketching the outline, or from a
  /// template shown as its plan (Planner 5D, Floorplanner and 酷家乐 all
  /// open with this choice instead of a blank sheet or a bare list).
  @override
  Future<void> createFromTemplate([String? chosen]) async {
    final picked = chosen ??
        await showMotionSheet<Object>(
            context: context,
            isScrollControlled: true,
            builder: (context) => StartSheet(ways: (context, toSize) {
                  final t = Tokens.of(context);
                  Widget way(String key, IconData icon, String title,
                          {String? example}) =>
                      SettingsRow(
                          key: Key('start-$key'),
                          icon: icon,
                          title: title,
                          subtitle: example,
                          // The size form is the next page of this sheet.
                          onTap: () => key == 'blank'
                              ? toSize()
                              : Navigator.pop(context, key));
                  Widget template(
                          MapEntry<String, (String, String, String)> e) =>
                      InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.pop(context, e.key),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DecoratedBox(
                                    decoration: BoxDecoration(
                                        color: softFill(t),
                                        borderRadius:
                                            BorderRadius.circular(12)),
                                    child: AspectRatio(
                                        aspectRatio: 1.25,
                                        child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: templatePreview(e.key)))),
                                const SizedBox(height: 6),
                                Text(tr(e.value.$1, e.value.$2),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700)),
                                Text('${e.value.$3} $unitM',
                                    style: mono(size: 12, color: t.muted)),
                              ]));
                  return ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      children: [
                        Text(
                            tr3('怎么开始？', 'Қалай бастаймыз?', 'С чего начнём?',
                                'Where shall we start?',
                                ky: 'Эмнеден баштайбыз?',
                                uz: 'Nimadan boshlaymiz?'),
                            style: const TextStyle(
                                fontSize: 20, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        // Said aloud first, where the assistant is
                        // there to hear it. Signed out it is still
                        // offered, and says it needs an account.
                        if (VoiceSession.current case final voice?) ...[
                          way(
                              'voice',
                              YIcons.mic,
                              tr3(
                                  '说出你想要的家',
                                  'Қалаған үйіңізді айтыңыз',
                                  'Расскажите, какой дом нужен',
                                  'Say the home you want',
                                  ky: 'Каалаган үйүңүздү айтыңыз',
                                  uz: 'Xohlagan uyingizni ayting'),
                              example: !voice.loggedIn()
                                  ? tr3(
                                      '登录后就能用',
                                      'Кіргеннен кейін қолдануға болады',
                                      'Доступно после входа',
                                      'Available after you sign in',
                                      ky: 'Киргенден кийин колдонсо болот',
                                      uz: 'Kirgandan keyin ishlaydi')
                                  : tr3(
                                      '比如“两层，四间卧室，10 乘 12 米”',
                                      'Мысалы: «екі қабат, төрт жатын бөлме, 10 × 12 м»',
                                      'Например: «два этажа, четыре спальни, 10 на 12 м»',
                                      'For example: “two floors, four bedrooms, 10 by 12 m”',
                                      ky: 'Мисалы: «эки кабат, төрт уктоочу бөлмө, 10 × 12 м»',
                                      uz: 'Masalan: “ikki qavat, toʻrtta yotoqxona, 10 × 12 m”')),
                        ],
                        // The questions come next: most people know how
                        // many rooms they want before any size of wall.
                        way(
                            'wizard',
                            YIcons.ai,
                            tr3(
                                '回答几个问题，帮我出一套',
                                'Сұрақтарға жауап беріп, жоба алу',
                                'Ответить на вопросы и получить проект',
                                'Answer questions and get a design',
                                ky: 'Суроолорго жооп берип, долбоор алыңыз',
                                uz: 'Savollarga javob bering va loyiha oling')),
                        way(
                            'blank',
                            YIcons.room,
                            tr3('按长宽新建', 'Өлшеммен бастау', 'Начать с размеров',
                                'Start from dimensions',
                                ky: 'Өлчөмдөрдөн баштоо',
                                uz: 'Oʻlchamlardan boshlash')),
                        way(
                            'sketch',
                            YIcons.sketch,
                            tr3('在画布上拖出外形', 'Пішінді сызып беру',
                                'Нарисовать контур', 'Draw the outline',
                                ky: 'Контурду чийүү', uz: 'Konturni chizish')),
                        // A design somebody sent is one more way to
                        // start, so it sits with the others.
                        way(
                            'import',
                            YIcons.doc,
                            tr3('从文件打开', 'Файлдан ашу', 'Открыть из файла',
                                'Open from a file',
                                ky: 'Файлдан ачуу', uz: 'Fayldan ochish')),
                        const SizedBox(height: 16),
                        Text(
                            tr3('或者从模板改', 'Немесе үлгіден', 'Или с шаблона',
                                'Or from a template',
                                ky: 'Же үлгүдөн', uz: 'Yoki namunadan'),
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        LayoutBuilder(builder: (context, c) {
                          final columns =
                              math.max(2, (c.maxWidth / 220).floor());
                          final w = (c.maxWidth - 10 * (columns - 1)) / columns;
                          return Wrap(spacing: 10, runSpacing: 10, children: [
                            for (final e in _templateNames.entries)
                              SizedBox(width: w, child: template(e)),
                          ]);
                        }),
                      ]);
                }));
    if (picked == null || !mounted) return;
    if (picked is NewDesign) return _createFrom(picked);
    final key = picked as String;
    if (key == 'voice') {
      final voice = VoiceSession.current;
      if (voice == null) return;
      // Signed out, the sign-in comes first and the listening right after.
      if (!voice.loggedIn() && !(await widget.signIn?.call(context) ?? false)) {
        return;
      }
      if (!mounted || !voice.loggedIn()) return;
      return voice.listen();
    }
    if (key == 'blank') return create();
    if (key == 'import') return import();
    if (key == 'sketch') return create(sketch: true);
    if (key == 'wizard') {
      // Raising a house is for a signed-in account: asked for on the
      // button, with the answers still open behind it.
      final wish =
          await showHouseWizard(context, draft: true, gate: widget.signIn);
      if (wish == null) return;
      // Drawn here, at once and offline, by the same layout the
      // assistant's plan_house uses; the assistant can change it after.
      final plans = housePlans(wish.brief,
          name: tr3('我的房屋', 'Менің үйім', 'Мой дом', 'My house',
              ky: 'Менин үйүм', uz: 'Mening uyim'),
          timestamp: DateTime.now().toUtc().toIso8601String(),
          newId: () => const Uuid().v4(),
          names: wishRoomNames());
      if (plans.isEmpty) {
        message(tr3(
            '这套要求画不出来，换个大小或少几间试试',
            'Бұл талаппен сызу мүмкін болмады, өлшемін не бөлме санын өзгертіп көріңіз',
            'По этим пожеланиям начертить не удалось, измените размер или число комнат',
            "Couldn't draw with these wishes; change the size or the number of rooms",
            ky: 'Бул каалоолор менен чийүү мүмкүн болбоду; өлчөмдү же бөлмөлөрдүн санын өзгөртүңүз',
            uz: 'Bu istaklar bilan chizib boʻlmadi; oʻlcham yoki xonalar sonini oʻzgartiring'));
        return;
      }
      if (!mounted) return;
      // Several ways to lay it out: the user picks.
      final plan = plans.length == 1
          ? plans.single
          : await showHousePlans(context, plans);
      if (plan == null) return;
      final doc = plan.document;
      try {
        final id = await store.createProject(doc);
        Funnel.designCreated(DesignSource.wizard);
        if (mounted) await open(ProjectEntry(id, doc));
      } catch (e, s) {
        FirebaseSetup.report(e, s, where: 'home.create_planned');
        message(tr3(
            '无法创建，请检查存储空间',
            'Жасау мүмкін емес, жадты тексеріңіз',
            'Не удалось создать, проверьте свободное место',
            "Couldn't create it; check free storage",
            ky: 'Түзүү мүмкүн болбоду; бош эстутумду текшериңиз',
            uz: 'Yaratib boʻlmadi; boʻsh xotirani tekshiring'));
      }
      return;
    }
    try {
      final doc = buildTemplate(key);
      final id = await store.createProject(doc);
      Funnel.designCreated(DesignSource.template);
      if (mounted) await open(ProjectEntry(id, doc));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.create_template');
      message(tr3(
          '无法创建，请检查存储空间',
          'Жасау мүмкін емес, жадты тексеріңіз',
          'Не удалось создать, проверьте свободное место',
          "Couldn't create it; check free storage",
          ky: 'Түзүү мүмкүн болбоду; бош эстутумду текшериңиз',
          uz: 'Yaratib boʻlmadi; boʻsh xotirani tekshiring'));
    }
  }

  @override
  Future<void> create({bool sketch = false}) async {
    final design = sketch
        ? (
            name: defaultHouseName(),
            width: 0,
            depth: 0,
            roof: 'gable',
            sketch: true
          )
        : await showMotionSheet<NewDesign>(
            context: context,
            isScrollControlled: true,
            builder: (context) => const StartSheet());
    if (design == null || !mounted) return;
    return _createFrom(design);
  }

  /// Makes the house the size form asked for, or lets it be sketched first,
  /// and opens it.
  Future<void> _createFrom(NewDesign design) async {
    var width = design.width;
    var depth = design.depth;
    if (design.sketch) {
      final dimensions = await Navigator.of(context).push<FootprintDimensions>(
          MaterialPageRoute(builder: (_) => const FootprintSketch()));
      if (dimensions == null) return;
      width = dimensions.width;
      depth = dimensions.depth;
    }
    final doc = withRoof(
        createHouse(
            name: design.name,
            width: width,
            depth: depth,
            columns: 1,
            rows: 1,
            initialRoom: true,
            timestamp: DateTime.now().toUtc().toIso8601String(),
            newId: () => const Uuid().v4()),
        design.roof);
    try {
      final id = await store.createProject(doc);
      Funnel.designCreated(
          design.sketch ? DesignSource.sketch : DesignSource.blank);
      if (mounted) await open(ProjectEntry(id, doc));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.create_design');
      message(tr3(
          '无法创建，请检查存储空间',
          'Жасау мүмкін емес, жадты тексеріңіз',
          'Не удалось создать, проверьте свободное место',
          "Couldn't create it; check free storage",
          ky: 'Түзүү мүмкүн болбоду; бош эстутумду текшериңиз',
          uz: 'Yaratib boʻlmadi; boʻsh xotirani tekshiring'));
    }
  }

  @override
  Future<void> import() async {
    try {
      final file = await openFile(acceptedTypeGroups: [
        XTypeGroup(
            label: tr3('房屋设计', 'Үй жобасы', 'Проект дома', 'House design',
                ky: 'Үй долбоору', uz: 'Uy loyihasi'),
            // .house is what earlier versions exported; iOS knows it as data.
            extensions: const ['uisal', 'house'],
            uniformTypeIdentifiers: const ['com.yusal.uisal', 'public.data'])
      ]);
      if (file == null) return;
      if (await file.length() > maxHouseBytes) {
        message(tr3(
            '文件超过 10 MiB，无法打开',
            'Файл 10 MiB-тан үлкен, ашу мүмкін емес',
            'Файл больше 10 МиБ, открыть нельзя',
            "The file is over 10 MiB and can't be opened",
            ky: 'Файл 10 MiB ашык, аны ачуу мүмкүн эмес',
            uz: 'Fayl 10 MiB dan katta, uni ochib boʻlmaydi'));
        return;
      }
      final loaded = await loadHouseStream(file.openRead(0, maxHouseBytes + 1),
          length: await file.length());
      if (!loaded.isSuccess) {
        message(_importProblem(loaded));
        return;
      }
      final id = await store.createProject(loaded.document!);
      Funnel.designCreated(DesignSource.import);
      if (mounted) await open(ProjectEntry(id, loaded.document!));
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.import_file');
      message(tr3('无法导入设计', 'Жобаны импорттау мүмкін емес',
          'Не удалось импортировать проект', "Couldn't import the design",
          ky: 'Долбоорду импорттоо мүмкүн болбоду',
          uz: 'Loyihani import qilib boʻlmadi'));
    }
  }

  Future<bool> confirmDelete(String title, String name) => confirmAlert(context,
      title: title,
      body: name,
      okStyle: FilledButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.error,
          foregroundColor: Theme.of(context).colorScheme.onError),
      ok: deleteText);

  @override
  Future<void> export(ProjectEntry entry, BuildContext anchor) async {
    final doc = entry.document;
    final packed = packDesign(encodeHouse(doc, compact: true));
    final filename = '${exportBaseName(doc.meta.name)}.uisal';
    await _share(
        XFile.fromData(packed, mimeType: 'application/x-uisal', name: filename),
        filename,
        anchor);
  }

  Future<void> _share(XFile file, String filename, BuildContext anchor) async {
    try {
      if (kIsWeb) {
        await file.saveTo(filename);
      } else {
        final box = anchor.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
            files: [file],
            // On phones the name given to the file object is ignored.
            fileNameOverrides: [filename],
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size));
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.export');
      message(tr3(
          '导出失败，请重试',
          'Экспорт сәтсіз, қайталаңыз',
          'Не удалось экспортировать. Повторите.',
          "Couldn't export. Try again.",
          ky: 'Экспорттоо мүмкүн болбоду. Кайра аракет кылыңыз.',
          uz: 'Eksport qilib boʻlmadi. Qayta urining.'));
    }
  }

  @override
  Future<void> rename(ProjectEntry entry, String name) async {
    final clean = name.trim();
    if (clean.isEmpty || clean == entry.document.meta.name) return;
    try {
      await store.renameProject(entry.id, clean);
      await refresh();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.rename');
      message(tr3('改名失败', 'Атауын өзгерту сәтсіз', 'Не удалось переименовать',
          "Couldn't rename",
          ky: 'Атын өзгөртүү мүмкүн болбоду',
          uz: 'Nomini oʻzgartirib boʻlmadi'));
    }
  }

  @override
  Future<void> duplicate(ProjectEntry entry) async {
    final doc = entry.document;
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await store.createProject(composeDocument(
          Meta(
              name: tr3('${doc.meta.name} 副本', '${doc.meta.name} (көшірме)',
                  '${doc.meta.name} (копия)', '${doc.meta.name} (copy)',
                  ky: '${doc.meta.name} (көчүрмө)',
                  uz: '${doc.meta.name} (nusxa)'),
              createdAt: now,
              updatedAt: now),
          extractDesignState(doc)));
      await refresh();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.duplicate');
      message(tr3(
          '复制失败', 'Көшіру сәтсіз', 'Не удалось скопировать', "Couldn't copy",
          ky: 'Көчүрүү мүмкүн болбоду', uz: 'Nusxa olib boʻlmadi'));
    }
  }

  @override
  Future<void> reorder(List<String> ids) async {
    final byId = {for (final e in projects) e.id: e};
    setState(() => projects = [
          for (final id in ids)
            if (byId[id] != null) byId[id]!
        ]);
    await store.saveOrder(ids);
  }

  /// Everywhere the same: the house goes to the trash at once, and the
  /// note that says so can take it back. Nothing of it is lost on the
  /// way, its photos included; the trash keeps it for 30 days.
  @override
  Future<void> delete(ProjectEntry entry, {bool undo = false}) async {
    final order = [for (final e in projects) e.id];
    try {
      await store.deleteProject(entry.id);
      await refresh();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.delete');
      message(tr3('删除失败', 'Жою сәтсіз', 'Не удалось удалить', "Couldn't delete",
          ky: 'Өчүрүү мүмкүн болбоду', uz: 'Oʻchirib boʻlmadi'));
      return;
    }
    if (!mounted) return;
    showToast(
        context,
        tr3(
            '「${entry.document.meta.name}」已移到回收站',
            '«${entry.document.meta.name}» себетке жіберілді',
            '«${entry.document.meta.name}» в корзине',
            '“${entry.document.meta.name}” moved to the bin',
            ky: '«${entry.document.meta.name}» себетке жөнөтүлдү',
            uz: '“${entry.document.meta.name}” savatga oʻtkazildi'),
        actionLabel: tr3('撤销', 'Қайтару', 'Отменить', 'Undo',
            ky: 'Кайтаруу', uz: 'Qaytarish'), action: () async {
      try {
        // The same id and place: its backup and its post still know it.
        await store.restoreProject(entry.id);
        await store.saveOrder(order);
        await refresh();
      } catch (e, s) {
        FirebaseSetup.report(e, s, where: 'home.undelete');
        message(tr3('没能恢复', 'Қалпына келтіру сәтсіз', 'Не удалось вернуть',
            "Couldn't bring it back",
            ky: 'Калыбына келтирүү мүмкүн болгон жок',
            uz: 'Qaytarib boʻlmadi'));
      }
    });
  }

  @override
  List<TrashedProject> get trash => store.trash;

  @override
  int get hiddenForAccount => store.hiddenForAccount;

  @override
  Future<void> restore(String id) async {
    try {
      await store.restoreProject(id);
      await refresh();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.restore');
      message(tr3('没能恢复', 'Қалпына келтіру сәтсіз', 'Не удалось вернуть',
          "Couldn't bring it back",
          ky: 'Калыбына келтирүү мүмкүн болгон жок', uz: 'Qaytarib boʻlmadi'));
    }
  }

  @override
  Future<void> purge(String id) async {
    try {
      await store.purgeProject(id);
      await refresh();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.purge');
      message(tr3('删除失败', 'Жою сәтсіз', 'Не удалось удалить', "Couldn't delete",
          ky: 'Өчүрүү мүмкүн болбоду', uz: 'Oʻchirib boʻlmadi'));
    }
  }

  @override
  Future<List<ProjectVersion>> versions(String id) => store.versions(id);

  @override
  Future<HouseDocument?> readVersion(String id, ProjectVersion version) async {
    final doc = await store.readVersion(id, version);
    if (doc == null) message(_versionWontOpen);
    return doc;
  }

  String get _versionWontOpen => tr3('这一版打不开', 'Бұл нұсқа ашылмайды',
      'Эта версия не открывается', "This version won't open",
      ky: 'Бул версия ачылбайт', uz: 'Bu versiya ochilmaydi');

  @override
  Future<bool> restoreVersion(String id, ProjectVersion version) async {
    try {
      final ok = await store.restoreVersion(id, version);
      await refresh();
      if (!ok) {
        message(_versionWontOpen);
      }
      return ok;
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.restore_version');
      message(tr3('没能恢复', 'Қалпына келтіру сәтсіз', 'Не удалось вернуть',
          "Couldn't bring it back",
          ky: 'Калыбына келтирүү мүмкүн болгон жок', uz: 'Qaytarib boʻlmadi'));
      return false;
    }
  }

  @override
  Future<void> exportCorrupt(String id, BuildContext anchor) async {
    final bytes = await store.recoveryBytes(id);
    if (bytes == null) {
      message(tr3(
          '文件不在了，没法导出',
          'Файл жоқ, экспорттау мүмкін емес',
          'Файла нет, экспортировать нечего',
          'The file is gone; nothing to export',
          ky: 'Файл жок, экспорттоого эч нерсе жок',
          uz: 'Fayl yoʻq, eksport qilib boʻlmaydi'));
      return;
    }
    if (!anchor.mounted) return;
    await _share(
        XFile.fromData(bytes,
            mimeType: 'application/x-uisal', name: '$id.uisal'),
        '$id.uisal',
        anchor);
  }

  @override
  Future<void> deleteCorrupt(String id) async {
    if (!await confirmDelete(
        tr3(
            '删除无法打开的设计？',
            'Ашылмайтын жобаны жою керек пе?',
            'Удалить проект, который не открывается?',
            "Delete the design that won't open?",
            ky: 'Ачылбаган долбоорду өчүрөсүзбү?',
            uz: 'Ochilmaydigan loyiha oʻchirilsinmi?'),
        id)) {
      return;
    }
    await store.deleteProject(id);
    await refresh();
  }

  @override
  Widget examplePreview(BuildContext context) {
    final t = Tokens.of(context);
    try {
      featured ??= createKazakhTemplate(
          '2026-01-01T00:00:00Z', () => 'featured${_featuredIds++}',
          names: kazakhTemplateNames());
      featuredDerived ??= deriveHouse(featured!);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.example_preview');
      return const SizedBox.shrink();
    }
    final doc = featured!;
    final derived = featuredDerived!;
    return CustomPaint(
        painter: FloorPlanPainter(derived.floors.first.base,
            {for (final r in doc.floors.first.rooms) r.id: ''}, const {},
            openings: derived.floors.first.openings,
            tokens: t,
            furniture: doc.extras.furniture,
            showDimensions: false,
            showLabels: false,
            viewportInsets: const EdgeInsets.all(8)));
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(settingsProvider);
    final choose = ref.read(settingsProvider.notifier);
    if (widget.builder != null) return widget.builder!(context, this);
    final t = Tokens.of(context);
    final width = MediaQuery.sizeOf(context).width;
    // Inside the platform's "My houses" tab, language and theme live in
    // "Me"; the header only names the list and offers import.
    final embedded = widget.onFindBuilders != null;
    final header = Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 16,
        runSpacing: 10,
        children: [
          Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    embedded
                        ? tr3('我的设计', 'Жобаларым', 'Мои проекты', 'My designs',
                            ky: 'Менин долбоорлорум', uz: 'Mening loyihalarim')
                        : tr3('自建房设计工具', 'Үй жобалау құралы',
                            'Проектирование дома', 'House design',
                            ky: 'Үй долбоору', uz: 'Uy loyihasi'),
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w700)),
                if (!embedded)
                  Text(
                      tr3(
                          '定长宽 · 拖出隔墙 · 放门窗 · 看 3D',
                          'өлшем · қабырға · есік-терезе · 3D',
                          'размеры · стены · окна и двери · 3D',
                          'dimensions · walls · windows and doors · 3D',
                          ky: 'өлчөмдөр · дубалдар · терезе-эшиктер · 3D',
                          uz: 'oʻlchamlar · devorlar · deraza va eshiklar · 3D'),
                      style: mono(size: 12, color: t.muted)),
              ]),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (!embedded)
              FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Seg<AppLang>(
                      label: 'Тіл / 语言 / Language',
                      value: app.lang,
                      items: languageNames,
                      onChanged: choose.setLang)),
            if (!embedded)
              Seg<ThemeChoice>(
                  value: app.theme,
                  items: [
                    (
                      ThemeChoice.auto,
                      tr3('◐ 自动', '◐ Авто', '◐ Авто', '◐ Auto',
                          ky: '◐ Авто', uz: '◐ Avto')
                    ),
                    (
                      ThemeChoice.day,
                      tr3('☀ 日间', '☀ Күндіз', '☀ День', '☀ Day',
                          ky: '☀ Күндүз', uz: '☀ Kunduzi')
                    ),
                    (
                      ThemeChoice.night,
                      tr3('☾ 夜间', '☾ Түн', '☾ Ночь', '☾ Night',
                          ky: '☾ Түн', uz: '☾ Tun')
                    ),
                  ],
                  onChanged: choose.setTheme),
            Btn(
                label: tr3('导入', 'Импорт', 'Импорт', 'Import',
                    ky: 'Импорт', uz: 'Import'),
                icon: YIcons.doc,
                tooltip: tr3('导入 .uisal', '.uisal файлын ашу', 'Открыть .uisal',
                    'Open .uisal',
                    ky: '.uisal файлын ачуу', uz: '.uisal faylini ochish'),
                onPressed: import),
          ]),
        ]);
    final hero = Sheet(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              tr3(
                  '从长宽开始，设计你的家',
                  'Өлшемнен бастап, үйіңізді жобалаңыз',
                  'Начните с размеров и спроектируйте свой дом',
                  'Start with dimensions and design your house',
                  ky: 'Өлчөмдөрдөн баштап, үйүңүздү долбоорлоңуз',
                  uz: 'Oʻlchamlardan boshlab uyingizni loyihalang'),
              style: TextStyle(
                  fontSize: width < 420 ? 22 : 28,
                  fontWeight: FontWeight.w700,
                  height: 1.25)),
          const SizedBox(height: 8),
          Text(
              tr3(
                  '定长宽 · 拖出隔墙 · 放门窗与家具 · 看 3D 与室内漫游 · 构造与工程量',
                  'Өлшем · қабырға · есік-терезе мен жиһаз · 3D және ішкі серуен · құрылым мен көлем',
                  'Размеры · стены · окна, двери и мебель · 3D и прогулка внутри · конструкции и объёмы',
                  'Dimensions · walls · windows, doors and furniture · 3D and walk-through · structure and quantities',
                  ky: 'Өлчөмдөр · дубалдар · терезе, эшик жана эмерек · 3D жана кыдыруу · конструкция жана көлөмдөр',
                  uz: 'Oʻlchamlar · devorlar · deraza, eshik va mebel · 3D va aylanish · konstruksiya va miqdorlar'),
              style: TextStyle(color: t.muted)),
          const SizedBox(height: 16),
          Wrap(spacing: 10, runSpacing: 10, children: [
            // A new design starts from the choice of how: a few questions,
            // a size, a sketch or a template.
            FilledButton.icon(
                onPressed: createFromTemplate,
                icon: const Icon(YIcons.add),
                label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(tr3(
                        '新建设计', 'Жаңа жоба', 'Новый проект', 'New design',
                        ky: 'Жаңы долбоор', uz: 'Yangi loyiha')))),
            OutlinedButton.icon(
                onPressed: createFromTemplate,
                icon: const Icon(YIcons.grid),
                label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(tr3('也可以从示例开始', 'Үлгіден бастау',
                        'Начать с примера', 'Start from an example',
                        ky: 'Мисалдан баштоо', uz: 'Namunadan boshlash')))),
          ]),
        ]));
    return Scaffold(
        backgroundColor: t.bg,
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
                        children: [
                          header,
                          const SizedBox(height: 16),
                          hero,
                          // Newcomers see the example first; returning users
                          // their own designs.
                          if (projects.isEmpty) ...[
                            const SizedBox(height: 12),
                            featuredCard(width),
                          ],
                          const SizedBox(height: 24),
                          Text(
                              tr3('最近设计', 'Соңғы жобалар', 'Недавние проекты',
                                  'Recent designs',
                                  ky: 'Акыркы долбоорлор',
                                  uz: 'Soʻnggi loyihalar'),
                              style: const TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 10),
                          if (error != null)
                            Text(error!, style: TextStyle(color: t.crit)),
                          if (projects.isEmpty)
                            Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 24),
                                child: Text(
                                    tr3(
                                        '还没有设计，创建你的第一栋房屋。',
                                        'Әзірге жоба жоқ, алғашқы үйіңізді жасаңыз.',
                                        'Проектов пока нет. Создайте свой первый дом.',
                                        'No designs yet. Create your first house.',
                                        ky: 'Азырынча долбоор жок. Биринчи үйүңүздү түзүңүз.',
                                        uz: 'Hozircha loyiha yoʻq. Birinchi uyingizni yarating.'),
                                    style: TextStyle(color: t.muted))),
                          for (final entry in store.corruptProjects.entries)
                            Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Sheet(
                                    child: ListTile(
                                        contentPadding: tilePad,
                                        leading: Icon(YIcons.alert,
                                            color: t.crit),
                                        title: Text(entry.key),
                                        subtitle:
                                            Text(corruptReason(entry.value)),
                                        trailing: entry.value == newerFile
                                            ? null
                                            : IconButton(
                                                tooltip: tr3(
                                                    '删除损坏的设计',
                                                    'Бүлінген жобаны жою',
                                                    'Удалить повреждённый проект',
                                                    'Delete the damaged design',
                                                    ky:
                                                        'Бузулган долбоорду өчүрүү',
                                                    uz:
                                                        'Buzilgan loyihani oʻchirish'),
                                                icon: const Icon(YIcons.delete),
                                                onPressed: () => deleteCorrupt(
                                                    entry.key))))),
                          LayoutBuilder(builder: (context, c) {
                            final columns =
                                math.max(1, (c.maxWidth / 280).floor());
                            final w =
                                (c.maxWidth - 12 * (columns - 1)) / columns;
                            return Wrap(spacing: 12, runSpacing: 12, children: [
                              for (final entry in projects)
                                SizedBox(width: w, child: projectCard(entry)),
                            ]);
                          }),
                          if (projects.isNotEmpty) ...[
                            const SizedBox(height: 24),
                            featuredCard(width),
                          ],
                        ])))));
  }

  Widget projectCard(ProjectEntry entry) {
    final t = Tokens.of(context);
    final doc = entry.document;
    String m(int mm) => dec((mm / 1000).toString());
    return Sheet(
        child: InkWell(
            onTap: () => open(entry),
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                          color: t.room,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: t.line)),
                      clipBehavior: Clip.antiAlias,
                      child: entry.preview == null
                          ? Icon(YIcons.home, color: t.muted)
                          // Same bytes every build: decoded once, then
                          // cached, and only at the tile's size.
                          : Image.memory(imageBytes(entry.preview!),
                              cacheWidth:
                                  (64 * MediaQuery.devicePixelRatioOf(context))
                                      .round(),
                              fit: BoxFit.contain)),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(doc.meta.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                            '${m(doc.footprint.width)} × ${m(doc.footprint.depth)} $unitM · ${doc.floors.length} ${tr3('层', 'қабат', 'эт.', 'fl.', ky: 'каб.', uz: 'qav.')}\n${tr3('更新于', 'Жаңартылды', 'Обновлён', 'Updated', ky: 'Жаңыланды', uz: 'Yangilandi')} ${doc.meta.updatedAt.split('T').first}',
                            style: mono(size: 12, color: t.muted)),
                      ])),
                  PopupMenuButton<String>(
                    tooltip: tr3('项目操作', 'Жоба әрекеттері',
                        'Действия с проектом', 'Design actions',
                        ky: 'Долбоор боюнча аракеттер', uz: 'Loyiha amallari'),
                    onSelected: (action) async {
                      switch (action) {
                        case 'edit':
                          await open(entry);
                        case 'post':
                          widget.onPublishPost?.call(entry);
                        case 'builders':
                          widget.onFindBuilders?.call(entry);
                        case 'backup':
                          widget.onBackup?.call(entry);
                        case 'export':
                          await export(entry, context);
                        case 'delete':
                          await delete(entry);
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                          value: 'edit',
                          child: Text(tr3(
                              '编辑设计', 'Жобаны өңдеу', 'Редактировать', 'Edit',
                              ky: 'Түзөтүү', uz: 'Tahrirlash'))),
                      if (widget.onPublishPost != null)
                        PopupMenuItem(
                            value: 'post',
                            child: Text(tr3('发布作品', 'Жобаны жариялау',
                                'Опубликовать проект', 'Publish the design',
                                ky: 'Долбоорду жарыялоо',
                                uz: 'Loyihani eʼlon qilish'))),
                      if (widget.onFindBuilders != null)
                        PopupMenuItem(
                            value: 'builders',
                            child: Text(tr3('找施工方', 'Мердігер табу',
                                'Найти подрядчика', 'Find a contractor',
                                ky: 'Подрядчы табуу', uz: 'Pudratchi topish'))),
                      PopupMenuItem(
                          value: 'export',
                          child: Text(tr3('导出设计文件', 'Жоба файлын экспорттау',
                              'Экспорт файла проекта', 'Export the design file',
                              ky: 'Долбоор файлын экспорттоо',
                              uz: 'Loyiha faylini eksport qilish'))),
                      if (widget.onBackup != null)
                        PopupMenuItem(
                            value: 'backup',
                            child: Text(tr3('备份', 'Сақтық көшірме',
                                'Резервная копия', 'Backup',
                                ky: 'Резервдик көчүрмө', uz: 'Zaxira nusxa'))),
                      const PopupMenuDivider(),
                      PopupMenuItem(
                          value: 'delete',
                          child: Text(tr3('删除设计', 'Жобаны жою',
                              'Удалить проект', 'Delete the design',
                              ky: 'Долбоорду өчүрүү',
                              uz: 'Loyihani oʻchirish'))),
                    ],
                  ),
                ]))));
  }

  /// The drafting page's own house, ready to open and edit.
  Widget featuredCard(double width) {
    final t = Tokens.of(context);
    try {
      featured ??= createKazakhTemplate(
          '2026-01-01T00:00:00Z', () => 'featured${_featuredIds++}',
          names: kazakhTemplateNames());
      featuredDerived ??= deriveHouse(featured!);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'home.featured_card');
      return const SizedBox.shrink();
    }
    final doc = featured!;
    final derived = featuredDerived!;
    final narrow = width < 560;
    final preview = SizedBox(
        width: narrow ? double.infinity : 210,
        height: narrow ? 170 : 230,
        child: CustomPaint(
            painter: FloorPlanPainter(derived.floors.first.base,
                {for (final r in doc.floors.first.rooms) r.id: ''}, const {},
                openings: derived.floors.first.openings,
                tokens: t,
                furniture: doc.extras.furniture,
                showDimensions: false,
                showLabels: false,
                viewportInsets: const EdgeInsets.all(8))));
    final text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          TagPill(
              tr3('示例', 'Үлгі', 'Пример', 'Example', ky: 'Мисал', uz: 'Namuna'),
              t.accent),
          const SizedBox(height: 6),
          Text(
              tr3('哈萨克乡村住宅 10×13', 'Қазақ ауыл үйі 10×13',
                  'Казахский сельский дом 10×13', 'Kazakh village house 10×13',
                  ky: 'Казак айылындагы үй 10×13',
                  uz: 'Qozoq qishlogʻidagi uy 10×13'),
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
              tr3(
                  '一层 · 外墙 400 mm · 平屋顶 · 8 个房间。',
                  'Бір қабат · сыртқы қабырға 400 мм · тегіс шатыр · 8 бөлме.',
                  'Один этаж · наружные стены 400 мм · плоская крыша · 8 комнат.',
                  'One floor · 400 mm outer walls · flat roof · 8 rooms.',
                  ky: 'Бир кабат · 400 мм сырткы дубалдар · жалпак чатыр · 8 бөлмө.',
                  uz: 'Bir qavat · 400 mm tashqi devorlar · tekis tom · 8 xona.'),
              style: TextStyle(color: t.muted, height: 1.5)),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: () => createFromTemplate('kz'),
              icon: const Icon(YIcons.openExternal, size: 18),
              label: Text(tr3(
                  '打开这个示例', 'Үлгіні ашу', 'Открыть пример', 'Open the example',
                  ky: 'Мисалды ачуу', uz: 'Namunani ochish'))),
        ]);
    return Sheet(
        padding: const EdgeInsets.all(14),
        child: narrow
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [preview, const SizedBox(height: 12), text])
            : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                preview,
                const SizedBox(width: 18),
                Expanded(child: text),
              ]));
  }
}

var _featuredIds = 0;
