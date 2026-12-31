import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:yusal/features/editor/widgets/plan_fan.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/editor/engine/core/document/site_records.dart';
import 'package:yusal/features/editor/engine/core/serialization/house_codec.dart';
import 'package:yusal/features/backup/repository/backup_repository.dart';
import 'package:yusal/features/backup/state/backup.dart';

export 'package:yusal/features/backup/state/backup.dart' show BackupMarks;
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/service/firebase_setup.dart';
import 'package:yusal/service/funnel.dart';
import 'package:yusal/service/storage/house_import.dart';
import 'package:yusal/service/storage/project_store.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/localization/l10n.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/constant/theme.dart';
import 'package:yusal/features/shared/ui/widgets.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// Compares the local design with its cloud copy.
BackupState backupState(
    String localUpdatedAt, BackupRecord? cloud, String? lastSynced) {
  if (cloud == null) return BackupState.none;
  if (cloud.designUpdatedAt == localUpdatedAt) return BackupState.inSync;
  final localChanged = lastSynced == null || localUpdatedAt != lastSynced;
  final cloudChanged =
      lastSynced == null || cloud.designUpdatedAt != lastSynced;
  if (localChanged && cloudChanged) return BackupState.diverged;
  return localChanged ? BackupState.localNewer : BackupState.cloudNewer;
}

/// Account backup and restore of local designs. Local saving keeps working
/// offline; a failed upload changes nothing locally; conflicts are never
/// resolved silently.
class BackupPage extends StatelessWidget {
  const BackupPage({super.key, this.highlight});
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    // A restore writes to this device only, which the backend does not
    // report: the list is read again by hand.
    final refresh = LiveRefresh();
    watchLang(context);
    return PageScaffold(
        title: tr3('备份与恢复', 'Сақтық көшірме', 'Резервные копии', 'Backups', ky: 'Резервдик көчүрмөлөр', uz: 'Zaxira nusxalar'),
        body: OnChange(
            builder: (context) => context.session.currentAccount == null
                ? EmptyState(
                    icon: YIcons.offline,
                    title: tr3(
                        '登录后可以把设计备份到账号',
                        'Кіргеннен кейін сақтауға болады',
                        'Войдите, чтобы сохранять проекты в аккаунт',
                        'Sign in to save designs to your account', ky: 'Долбоорлорду аккаунтка сактоо үчүн кириңиз', uz: 'Loyihalarni akkauntga saqlash uchun kiring'),
                    action: FilledButton(
                        onPressed: () => requireLogin(context),
                        child: Text(tr3('登录', 'Кіру', 'Войти', 'Sign in', ky: 'Кирүү', uz: 'Kirish'))))
                : Live<List<BackupRow>>(
                    refresh: refresh,
                    provider: backupRowsProvider,
                    builder: (context, rows) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (rows.isEmpty)
                                EmptyState(
                                    icon: YIcons.doc,
                                    art: const PlanFan(badge: YIcons.cloud),
                                    title: tr3(
                                        '还没有设计', 'Жоба жоқ', 'Нет проектов', 'No designs', ky: 'Долбоорлор жок', uz: 'Loyihalar yoʻq')),
                              for (final (i, row) in rows.indexed) ...[
                                if (i > 0) const Divider(height: 1),
                                _BackupTile(
                                    row: row,
                                    onRestored: refresh.call,
                                    highlighted: row.entry?.id == highlight),
                              ],
                            ]))));
  }
}

class _BackupTile extends StatelessWidget {
  const _BackupTile(
      {required this.row, required this.highlighted, required this.onRestored});
  final BackupRow row;
  final Future<void> Function() onRestored;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final t = YTokens.of(context);
    final e = row.entry;
    final cloud = row.cloud;
    final store = context.projectStore;
    final state = e == null
        ? null
        : backupState(e.document.meta.updatedAt, cloud, row.mark);
    final name = e?.document.meta.name ?? cloud!.name;

    late Future<void> Function() resolveConflict;
    final untouched = tr3('本地设计未受影响', 'Жергілікті жоба сақталды', 'Локальный проект не затронут', "The local design wasn't touched", ky: 'Түзмөктөгү долбоорго тийилген жок', uz: 'Qurilmadagi loyihaga tegilmadi');

    Future<void> upload({bool force = false}) async {
      var doc = e!.document;
      final backups = context.read(backupRepositoryProvider);
      try {
        // Written over, the account's copy leaves the entries of its book.
        final old = force ? await backups.backup(e.id) : null;
        if (old != null) {
          final theirs = loadHouse(utf8.encode(old.houseText));
          if (needsNewerApp(theirs)) {
            if (context.mounted) toast(context, corruptReason(newerFile));
            return;
          }
          final book = theirs.document;
          if (book != null) {
            final whole = withEventsOf(doc, book);
            if (!identical(whole, doc)) doc = await store.saveProject(e.id, whole);
          }
        }
        await backups.upload(
            projectId: e.id,
            name: doc.meta.name,
            houseText: encodeHouse(doc),
            designUpdatedAt: doc.meta.updatedAt,
            expectedPreviousUpdatedAt: force ? null : row.mark);
        await BackupMarks.write(e.id, doc.meta.updatedAt,
            account: store.currentOwner?.call());
        store.setBackedUp(e.id, true);
        if (context.mounted) {
          toast(context, tr3('已备份', 'Сақталды', 'Сохранено', 'Saved', ky: 'Сакталды', uz: 'Saqlandi'));
        }
      } on ApiFailure catch (f) {
        if (!context.mounted) return;
        if (f.code == ApiCodes.conflict) {
          await resolveConflict();
        } else {
          toast(context,
              '${failureText(f)} · $untouched');
        }
      }
    }

    /// The account's copy, read; null, with the reason said, when there is
    /// none to use or another account signed in meanwhile.
    Future<HouseDocument?> fromCloud(String account) async {
      if (cloud == null) return null;
      final c = await attempt(
          context,
          () async =>
              await context
                  .read(backupRepositoryProvider)
                  .backup(cloud.projectId) ??
              (throw const ApiFailure(ApiCodes.notFound)));
      if (!context.mounted || context.session.currentAccount?.id != account) {
        return null;
      }
      if (c == null) return null;
      final loaded = loadHouse(utf8.encode(c.houseText));
      if (needsNewerApp(loaded)) {
        toast(context, corruptReason(newerFile));
      } else if (!loaded.isSuccess) {
        toast(
            context,
            tr3('不支持这个备份的版本，原文件没动。', 'Бұл нұсқа қолдау көрсетілмейді.', 'Версия файла не поддерживается; ничего не изменено.', "This file version isn't supported; nothing changed.", ky: 'Файлдын бул версиясы колдоого алынбайт; эч нерсе өзгөргөн жок.', uz: 'Faylning bu versiyasi qoʻllab-quvvatlanmaydi; hech narsa oʻzgarmadi.'));
      }
      return loaded.document;
    }

    /// Only the cloud copy changed since the two were one: it takes this
    /// one's place, and this one stays as an earlier version.
    Future<void> takeCloud() async {
      final reload = PlatformReload.of(context);
      final account = context.session.currentAccount?.id;
      if (account == null) return;
      if (store.isOpen(e!.id)) {
        toast(context, tr3('先关掉这个设计', 'Алдымен жобаны жабыңыз', 'Сначала закройте проект', 'Close the design first', ky: 'Адегенде долбоорду жабыңыз', uz: 'Avval loyihani yoping'));
        return;
      }
      final theirs = await fromCloud(account);
      if (theirs == null) return;
      var taken = false;
      try {
        final owner = store.currentOwner?.call();
        taken = await takeNewer(store, e.id,
                mine: e.document, theirs: theirs, account: owner) ||
            // Taken by itself since this page was read.
            await BackupMarks.read(e.id, account: owner) ==
                theirs.meta.updatedAt;
      } on StorageFailure catch (f, s) {
        FirebaseSetup.report(f, s, where: 'backup.take_newer');
      }
      if (taken) store.setBackedUp(e.id, true);
      reload?.bump();
      await onRestored();
      if (context.mounted) {
        toast(
            context,
            taken
                ? tr3('已更新，原来的在“以前的版本”里', 'Жаңартылды. Ескісі «Бұрынғы нұсқаларда»', 'Обновлено. Старая — в «Прежних версиях»', 'Updated. The old one is in Earlier versions', ky: 'Жаңыртылды. Эскиси «Мурунку версияларда»', uz: 'Yangilandi. Eskisi «Oldingi versiyalar»da')
                : untouched);
      }
    }

    /// Restores the cloud copy as a new local design; nothing is overwritten.
    Future<void> restoreAsCopy({required bool copy}) async {
      // My houses lists it too, when this page sits over the shell.
      final reload = PlatformReload.of(context);
      final account = context.session.currentAccount?.id;
      if (account == null || cloud == null) return;
      final doc = await fromCloud(account);
      if (doc == null) return;
      final id = await store.createProject(
          copy
              ? composeDocument(
                  Meta(
                      name:
                          '${doc.meta.name}（${tr3('云端副本', 'бұлт көшірмесі', 'копия из облака', 'cloud copy', ky: 'булуттагы көчүрмө', uz: 'bulutdagi nusxa')}）',
                      createdAt: doc.meta.createdAt,
                      updatedAt: doc.meta.updatedAt),
                  extractDesignState(doc))
              : doc,
          // Restored in place of the lost design: the same design, so its
          // row reads "backed up" rather than a new one beside a copy
          // that is "only in the account".
          id: copy ? null : cloud.projectId);
      Funnel.designCreated(DesignSource.restore);
      if (!copy && id == cloud.projectId) {
        await BackupMarks.write(id, doc.meta.updatedAt, account: account);
      }
      reload?.bump();
      await onRestored();
      if (context.mounted) {
        toast(context, tr3('已恢复到本设备', 'Қалпына келтірілді', 'Восстановлено', 'Restored', ky: 'Калыбына келтирилди', uz: 'Tiklandi'));
      }
    }

    resolveConflict = () async {
      final choice = await pickOne<String>(
          context,
          tr3('本地和云端都改过', 'Екі жақта да өзгерген',
              'Изменено и здесь, и в облаке',
              'Changed both here and in the cloud', ky: 'Бул жерде да, булутта да өзгөртүлгөн', uz: 'Bu yerda ham, bulutda ham oʻzgartirilgan'),
          [
            (
              'copy',
              tr3(
                  '把云端版本恢复为副本（云端 ${fmtDay(cloud?.backedUpAt)}）',
                  'Бұлт нұсқасын көшірме етіп алу',
                  'Восстановить облачную версию как копию',
                  'Restore the cloud version as a copy', ky: 'Булуттагы версияны көчүрмө катары калыбына келтирүү', uz: 'Bulutdagi versiyani nusxa sifatida tiklash')
            ),
            (
              'local',
              tr3(
                  '用本机版本覆盖云端（本机 ${e!.document.meta.updatedAt.substring(0, 16)}）',
                  'Бұлтқа осы құрылғыны жазу',
                  'Записать в облако версию с этого устройства',
                  "Write this device's version to the cloud", ky: 'Бул түзмөктүн версиясын булутка жазуу', uz: 'Bu qurilma versiyasini bulutga yozish')
            ),
          ]);
      if (choice == 'local') await upload(force: true);
      if (choice == 'copy') await restoreAsCopy(copy: true);
    };

    final (label, color) = switch (state) {
      null => (tr3('仅在云端', 'Тек бұлтта', 'Только в облаке', 'Only in the cloud', ky: 'Булутта гана', uz: 'Faqat bulutda'), t.info),
      BackupState.none => (tr3('未备份', 'Сақталмаған', 'Нет копии', 'No backup', ky: 'Резервдик көчүрмө жок', uz: 'Zaxira nusxa yoʻq'), t.muted),
      BackupState.inSync => (
          tr3('已备份 · ${fmtDay(cloud?.backedUpAt)}', 'Сақталған', 'Сохранено', 'Saved', ky: 'Сакталды', uz: 'Saqlandi'),
          t.ok
        ),
      BackupState.localNewer => (
          tr3('本机有新修改', 'Жаңа өзгерістер', 'Есть новые изменения', 'New changes', ky: 'Жаңы өзгөртүүлөр', uz: 'Yangi oʻzgarishlar'),
          t.warn
        ),
      BackupState.cloudNewer => (
          tr3('云端较新', 'Бұлттағысы жаңа', 'В облаке новее', 'Newer in the cloud', ky: 'Булутта жаңыраак', uz: 'Bulutda yangiroq'),
          t.info
        ),
      BackupState.diverged => (
          tr3('两边都改过', 'Екі жақта өзгерген', 'Конфликт версий', 'Version conflict', ky: 'Версиялардын карама-каршылыгы', uz: 'Versiyalar ziddiyati'),
          t.crit
        ),
    };
    final diverged = state == BackupState.diverged;
    // The one thing to do about it, beside its name.
    final action = state == BackupState.cloudNewer
        ? BusyButton(
            expand: false,
            outlined: true,
            onPressed: takeCloud,
            label: tr3('取回新版', 'Жаңасын алу', 'Взять новую', 'Get the newer one', ky: 'Жаңысын алуу', uz: 'Yangisini olish'))
        : e != null && state != BackupState.inSync
        ? OutlinedButton(
            onPressed: diverged ? resolveConflict : upload,
            child: Text(diverged
                ? tr3('选择保留哪个', 'Таңдау', 'Выбрать версию', 'Choose a version', ky: 'Версия тандаңыз', uz: 'Versiya tanlang')
                : tr3('备份', 'Сақтау', 'Сохранить копию', 'Save a backup', ky: 'Резервдик көчүрмө сактоо', uz: 'Zaxira nusxa saqlash')))
        : cloud != null && e == null
            ? BusyButton(
                expand: false,
                outlined: true,
                onPressed: () => restoreAsCopy(copy: false),
                label: tr3('恢复到本设备', 'Осы құрылғыға', 'Восстановить сюда', 'Restore here', ky: 'Бул жерге калыбына келтирүү', uz: 'Shu yerga tiklash'))
            : null;
    return ColoredBox(
        color: highlighted ? t.accentSoft : Colors.transparent,
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: YSpace.md),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(name, style: YText.bodyStrong),
                      Text(label, style: YText.label.copyWith(color: color)),
                    ])),
                if (action != null) ...[
                  const SizedBox(width: YSpace.md),
                  // Long words (Russian) shrink rather than push the name out.
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: FittedBox(fit: BoxFit.scaleDown, child: action)),
                ],
              ]),
              if (cloud != null && e != null && state != BackupState.inSync)
                TextButton(
                    style: TextButton.styleFrom(
                        padding: EdgeInsets.zero,
                        alignment: AlignmentDirectional.centerStart),
                    onPressed: () => restoreAsCopy(copy: true),
                    child: Text(tr3('恢复云端为副本', 'Көшірме ретінде',
                        'Облачную копию — как новый проект',
                        'Cloud copy as a new design', ky: 'Булуттагы көчүрмө жаңы долбоор катары', uz: 'Bulutdagi nusxa yangi loyiha sifatida'))),
            ])));
  }
}

/// Lets the backup page tell the design list that designs were added.
class PlatformReload extends InheritedWidget {
  const PlatformReload(
      {super.key, required this.notifier, required super.child});
  final ReloadNotifier notifier;
  static ReloadNotifier? of(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PlatformReload>()?.notifier;
  @override
  bool updateShouldNotify(PlatformReload old) => false;
}

class ReloadNotifier extends ChangeNotifier {
  void bump() => notifyListeners();
}
