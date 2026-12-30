import 'dart:async';
import 'package:yusal/service/storage/design_file.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/features/editor/util/drawing_export.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Leaving with unsaved changes, and exporting the design.
extension LeavePart on HouseEditorState {
  /// Back while the design cannot be saved: wait, keep a copy as a file,
  /// or leave without the last changes.
  Future<void> leaveUnsaved() async {
    final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
                key: const Key('leave-unsaved'),
                title: Text(tr3('还没保存上', 'Әлі сақталмады', 'Ещё не сохранено',
                    "Not saved yet",
                    ky: 'Азырынча сакталган жок', uz: 'Hali saqlanmadi')),
                content: Text(tr3(
                    '手机存储写不进去。最近的改动还没存。',
                    'Телефон жадына жазылмай тұр. Соңғы өзгерістер сақталмады.',
                    'Память телефона не принимает запись. Последние изменения не сохранены.',
                    "The phone's storage won't take the save. The latest changes aren't kept.",
                    ky: 'Телефондун эстутумуна жазылбай жатат. Акыркы өзгөртүүлөр сакталган жок.',
                    uz: 'Telefon xotirasiga yozilmayapti. Oxirgi oʻzgarishlar saqlanmadi.')),
                actions: [
                  TextButton(
                      key: const Key('leave-unsaved-drop'),
                      onPressed: () => Navigator.pop(context, 'drop'),
                      child: Text(tr3('不保存离开', 'Сақтамай шығу',
                          'Выйти без сохранения', 'Leave without saving',
                          ky: 'Сактабай чыгуу', uz: 'Saqlamay chiqish'))),
                  TextButton(
                      key: const Key('leave-unsaved-export'),
                      onPressed: () => Navigator.pop(context, 'export'),
                      child: Text(tr3('导出文件', 'Файлды экспорттау',
                          'Экспорт файла', 'Export file',
                          ky: 'Файлды экспорттоо',
                          uz: 'Faylni eksport qilish'))),
                  FilledButton(
                      key: const Key('leave-unsaved-wait'),
                      onPressed: () => Navigator.pop(context),
                      child: Text(tr3(
                          '继续等', 'Күте тұру', 'Подождать', 'Keep waiting',
                          ky: 'Күтө туруу', uz: 'Kutib turish'))),
                ]));
    if (!mounted) return;
    switch (choice) {
      case 'export':
        await export();
      case 'drop':
        editor.discardChanges();
        Navigator.pop(context);
    }
  }

  Future<void> export() async {
    try {
      await save();
      if (!mounted) return;
      final raw = packDesign(encodeHouse(history.present, compact: true));
      final filename = '${exportBaseName(history.present.meta.name)}.uisal';
      final file = XFile.fromData(raw,
          mimeType: 'application/x-uisal', name: filename);
      if (kIsWeb) {
        await file.saveTo(filename);
      } else {
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(ShareParams(
            files: [file],
            // On phones the name given to the file object is ignored.
            fileNameOverrides: [filename],
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size));
      }
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'editor.export');
      notify(tr3(
          '暂时无法导出这个设计',
          'Жобаны қазір шығару мүмкін емес',
          'Сейчас не удаётся экспортировать проект',
          "Can't export the design right now",
          ky: 'Долбоорду азыр экспорттоо мүмкүн эмес',
          uz: 'Loyihani hozir eksport qilib boʻlmaydi'));
    }
  }
}
