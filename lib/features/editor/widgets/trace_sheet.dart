part of '../page.dart';

/// Tracing over a photo: a picture of a hand sketch or an old drawing is
/// laid under a floor plan, scaled by two points a known distance apart,
/// moved into place and turned, so walls can be drawn over it. The photo
/// stays on this device beside the design and never goes into it.
extension _TraceTools on _HouseEditorState {
  String get traceTitle =>
      tr3('照片描图', 'Фотодан сызу', 'Обвести по фото', 'Trace a photo',
          ky: 'Сүрөттөн чийүү', uz: 'Rasmdan chizish');

  String get currentFloorId => history.present.floors[floorIndex].id;
  TraceSetup? get currentTrace => traces[currentFloorId];

  String _traceImage(String floorId) => 'trace-$floorId.jpg';
  String _traceSetup(String floorId) => 'trace-$floorId.json';

  /// The photos of every floor of the open design, read once on opening.
  Future<void> loadTraces() async {
    for (final floor in history.present.floors) {
      final json =
          await widget.store.readSide(widget.entry.id, _traceSetup(floor.id));
      final bytes =
          await widget.store.readSide(widget.entry.id, _traceImage(floor.id));
      if (json == null || bytes == null) continue;
      TraceSetup? setup;
      try {
        setup = TraceSetup.fromJson(jsonDecode(utf8.decode(json)));
      } catch (e, s) {
        FirebaseSetup.report(e, s, where: 'trace.setup');
      }
      final image = await _decodeTrace(Uint8List.fromList(bytes));
      if (setup == null || image == null || !mounted) continue;
      update(() {
        traces[floor.id] = setup!;
        traceImages[floor.id] = image;
      });
    }
  }

  Future<ui.Image?> _decodeTrace(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      return (await codec.getNextFrame()).image;
    } catch (_) {
      // A photo the codec cannot read: the caller treats it as none.
      return null;
    }
  }

  void _saveTrace(String floorId) {
    final setup = traces[floorId];
    if (setup == null) return;
    widget.store.writeSide(widget.entry.id, _traceSetup(floorId),
        utf8.encode(jsonEncode(setup.toJson())));
  }

  void setTrace(TraceSetup setup) {
    final id = currentFloorId;
    update(() => traces[id] = setup);
    _saveTrace(id);
  }

  Future<void> pickTracePhoto() async {
    final failed = tr3('无法读取这张照片', 'Бұл фотоны оқу мүмкін емес',
        'Не удалось прочитать фото', "Couldn't read that photo",
        ky: 'Бул сүрөттү окуу мүмкүн болбоду', uz: 'Bu rasmni oʻqib boʻlmadi');
    try {
      final file = await openFile(acceptedTypeGroups: [
        XTypeGroup(
            label: tr3('照片', 'Фото', 'Фото', 'Photo', ky: 'Сүрөт', uz: 'Rasm'),
            extensions: const ['jpg', 'jpeg', 'png', 'heic', 'webp'],
            uniformTypeIdentifiers: const ['public.image'])
      ]);
      if (file == null) return;
      var bytes = await file.readAsBytes();
      try {
        // Kept small: the short side at most 1600 pixels.
        final small = await FlutterImageCompress.compressWithList(bytes,
            minWidth: 1600, minHeight: 1600, quality: 75);
        if (small.isNotEmpty) bytes = small;
      } catch (_) {/* Optional: the photo stays as it was. */}
      if (bytes.length > 8 * 1024 * 1024) {
        notify(failed);
        return;
      }
      final image = await _decodeTrace(bytes);
      if (image == null || !mounted) {
        notify(failed);
        return;
      }
      final id = currentFloorId;
      final doc = history.present;
      await widget.store.writeSide(widget.entry.id, _traceImage(id), bytes);
      update(() {
        traceImages[id] = image;
        traces[id] = TraceSetup.fit(image.width, image.height,
            doc.footprint.width.toDouble(), doc.footprint.depth.toDouble());
      });
      _saveTrace(id);
      startTraceCalibrate();
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'trace.pick');
      notify(failed);
    }
  }

  void removeTrace() {
    final id = currentFloorId;
    update(() {
      traces.remove(id);
      traceImages.remove(id);
      if (tool == EditorTool.trace) endTrace();
    });
    widget.store.writeSide(widget.entry.id, _traceImage(id), null);
    widget.store.writeSide(widget.entry.id, _traceSetup(id), null);
  }

  void startTraceCalibrate() => update(() {
        cancelDrag();
        clearWallSelection();
        tool = EditorTool.trace;
        traceMoving = false;
        tracePoints = [];
        placementHint = tr3(
            '在照片上点一面已知长度的墙的一端',
            'Фотода ұзындығы белгілі қабырғаның бір ұшын басыңыз',
            'Нажмите на фото один конец стены известной длины',
            'Tap one end of a wall whose length you know on the photo',
            ky: 'Сүрөттө узундугу белгилүү дубалдын бир учун басыңыз',
            uz: 'Rasmda uzunligi maʼlum devorning bir uchiga bosing');
      });

  void startTraceMove() => update(() {
        cancelDrag();
        clearWallSelection();
        tool = EditorTool.trace;
        traceMoving = true;
        tracePoints = [];
        placementHint = tr3(
            '一根手指拖动照片对齐，两根手指平移缩放',
            'Фотоны бір саусақпен сүйреңіз, екі саусақпен жылжытып үлкейтіңіз',
            'Тащите фото одним пальцем, двумя двигайте и масштабируйте план',
            'Drag the photo with one finger; pan and zoom with two',
            ky: 'Сүрөттү бир манжа менен сүйрөңүз, эки манжа менен жылдырып чоңойтуңуз',
            uz: 'Rasmni bir barmoq bilan suring, ikki barmoq bilan siljiting va kattalashtiring');
      });

  void endTrace() {
    tool = EditorTool.browse;
    traceMoving = false;
    tracePoints = [];
    traceDragLast = null;
    placementHint = null;
  }

  Future<void> addTracePoint(Offset local, Size size) async {
    final p = worldAt(local, size);
    if (tracePoints.length >= 2) tracePoints = [];
    update(() {
      tracePoints = [...tracePoints, p];
      placementHint = tracePoints.length == 1
          ? tr3('再点这面墙的另一端', 'Қабырғаның екінші ұшын басыңыз',
              'Теперь другой конец стены', 'Now tap the other end of the wall',
              ky: 'Эми дубалдын экинчи учун басыңыз',
              uz: 'Endi devorning ikkinchi uchiga bosing')
          : null;
    });
    if (tracePoints.length < 2) return;
    final setup = currentTrace;
    final length = await askMm(
        tr3(
            '这两点之间实际多长 (mm)',
            'Екі нүктенің арасы шын мәнінде қанша (мм)',
            'Настоящее расстояние между точками, мм',
            'Real distance between the two points, mm',
            ky: 'Эки чекиттин ортосундагы чыныгы аралык, мм',
            uz: 'Ikki nuqta orasidagi haqiqiy masofa, mm'),
        (tracePoints[1] - tracePoints[0]).distance);
    final a = tracePoints[0];
    final b = tracePoints[1];
    final next = length == null || setup == null
        ? null
        : setup
            .calibrated((x: a.dx, y: a.dy), (x: b.dx, y: b.dy), length * 1.0);
    if (next != null) {
      setTrace(next);
      startTraceMove();
    } else {
      update(() => tracePoints = []);
    }
  }

  void traceDown(Offset local, Size size) {
    if (traceMoving) traceDragLast = worldAt(local, size);
  }

  void traceMove(Offset local, Size size) {
    final last = traceDragLast;
    final setup = currentTrace;
    if (!traceMoving || last == null || setup == null) return;
    final p = worldAt(local, size);
    traceDragLast = p;
    update(() =>
        traces[currentFloorId] = setup.moved(p.dx - last.dx, p.dy - last.dy));
  }

  void traceUp() {
    if (traceDragLast != null) _saveTrace(currentFloorId);
    traceDragLast = null;
  }

  Widget traceChip() => PillToggle(
      label: traceTitle,
      icon: YIcons.image,
      checkbox: false,
      selected: currentTrace?.visible ?? false,
      onChanged: (_) => chooseTrace());

  Future<void> chooseTrace() async {
    if (currentTrace == null) {
      await pickTracePhoto();
      return;
    }
    await showMotionSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) => StatefulBuilder(builder: (context, setSheet) {
              final t = Tokens.of(context);
              final setup = currentTrace;
              if (setup == null) return const SizedBox.shrink();
              void close(VoidCallback then) {
                Navigator.of(context).pop();
                then();
              }

              return SafeArea(
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(traceTitle,
                                style: const TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            Text(
                                tr3(
                                    '先点一面已知长度的墙的两端定比例，再拖到和房子对齐，然后用画墙工具沿着照片描。照片只存在这台设备上，分享设计时不会带出去。',
                                    'Алдымен ұзындығы белгілі қабырғаның екі ұшын басып масштаб қойыңыз, сосын фотоны үйге сүйреп келтіріп, қабырға құралымен сызыңыз. Фото тек осы құрылғыда сақталады, жобамен бірге жіберілмейді.',
                                    'Сначала отметьте концы стены известной длины, чтобы задать масштаб, затем сдвиньте фото к дому и обводите инструментом стен. Фото хранится только на этом устройстве и не уходит вместе с проектом.',
                                    'First tap both ends of a wall whose length you know to set the scale, then drag the photo onto the house and draw walls over it. The photo stays on this device and is never shared with the design.',
                                    ky: 'Адегенде масштаб үчүн узундугу белгилүү дубалдын эки учун басыңыз, андан кийин сүрөттү үйгө сүйрөп, дубал куралы менен чийиңиз. Сүрөт ушул түзмөктө гана сакталат, долбоор менен бөлүшүлбөйт.',
                                    uz: 'Avval masshtab uchun uzunligi maʼlum devorning ikki uchiga bosing, soʻng rasmni uyga surib, devor asbobi bilan chizing. Rasm faqat shu qurilmada saqlanadi, loyiha bilan ulashilmaydi.'),
                                style: TextStyle(fontSize: 13, color: t.muted)),
                            const SizedBox(height: 12),
                            Wrap(spacing: 8, runSpacing: 8, children: [
                              Btn(
                                  label: tr3('定比例', 'Масштаб', 'Масштаб',
                                      'Set the scale',
                                      ky: 'Масштаб', uz: 'Masshtab'),
                                  icon: YIcons.ruler,
                                  onPressed: () => close(startTraceCalibrate)),
                              Btn(
                                  label: tr3('拖动对齐', 'Сүйреп келтіру',
                                      'Сдвинуть', 'Move into place',
                                      ky: 'Сүйрөп жайгаштыруу',
                                      uz: 'Surib joylash'),
                                  icon: YIcons.expand,
                                  onPressed: () => close(startTraceMove)),
                              Btn(
                                  label: tr3('转 90°', '90° бұру',
                                      'Повернуть на 90°', 'Turn 90°',
                                      ky: '90° буруу', uz: '90° burish'),
                                  icon: YIcons.rotate,
                                  onPressed: () {
                                    setTrace(setup.turned());
                                    setSheet(() {});
                                  }),
                              Btn(
                                  label: setup.visible
                                      ? tr3('隐藏照片', 'Фотоны жасыру',
                                          'Скрыть фото', 'Hide the photo',
                                          ky: 'Сүрөттү жашыруу',
                                          uz: 'Rasmni yashirish')
                                      : tr3('显示照片', 'Фотоны көрсету',
                                          'Показать фото', 'Show the photo',
                                          ky: 'Сүрөттү көрсөтүү',
                                          uz: 'Rasmni koʻrsatish'),
                                  icon: YIcons.image,
                                  onPressed: () {
                                    setTrace(setup.copyWith(
                                        visible: !setup.visible));
                                    setSheet(() {});
                                  }),
                              Btn(
                                  label: tr3('换一张', 'Басқа фото', 'Другое фото',
                                      'Another photo',
                                      ky: 'Башка сүрөт', uz: 'Boshqa rasm'),
                                  icon: YIcons.refresh,
                                  onPressed: () => close(pickTracePhoto)),
                              Btn(
                                  label: tr3('删除照片', 'Фотоны жою',
                                      'Удалить фото', 'Remove the photo',
                                      ky: 'Сүрөттү өчүрүү',
                                      uz: 'Rasmni oʻchirish'),
                                  icon: YIcons.delete,
                                  onPressed: () => close(removeTrace)),
                            ]),
                            const SizedBox(height: 12),
                            Text(
                                tr3('透明度', 'Мөлдірлігі', 'Прозрачность',
                                    'Opacity',
                                    ky: 'Тунуктугу', uz: 'Shaffofligi'),
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                            Slider(
                                value: setup.opacity,
                                min: 0.1,
                                label: '${(setup.opacity * 100).round()}%',
                                onChanged: (v) {
                                  update(() => traces[currentFloorId] =
                                      setup.copyWith(opacity: v));
                                  setSheet(() {});
                                },
                                onChangeEnd: (_) => _saveTrace(currentFloorId)),
                          ])));
            }));
  }
}
