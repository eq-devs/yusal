import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/features/editor/engine/core/commands/house_templates.dart';
import '../support/mock/mock_backend.dart';
import '../support/mock/mock_clock.dart';
import '../support/mock/mock_seed.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/shared/model/admin_models.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/model/design_snapshot.dart';

MockBackend backend({bool seed = true}) => MockBackend(
    clock: MockClock(DateTime.utc(2026, 11, 3, 9)),
    latency: Duration.zero,
    autoReviewDelay: Duration.zero,
    seed: seed);

void main() {
  group('accounts', () {
    test('the phone can be changed, cleared and must look like one', () async {
      final b = backend()..signInAs(SeedIds.owner);
      final a = await b.updatePhone('+7 (701) 555-00-11');
      expect(a.phone, '+77015550011');
      expect(b.currentAccount?.phone, '+77015550011');
      await expectLater(
          b.updatePhone('12345'),
          throwsA(predicate(
              (e) => (e! as ApiFailure).code == ApiCodes.invalidInput)));
      expect((await b.updatePhone('')).phone, '');
    });

    test('deleting an account signs it out', () async {
      final b = backend()..signInAs(SeedIds.owner);
      await b.deleteAccount();
      expect(b.currentAccount, isNull);
    });
  });
  group('backups', () {
    test('a cloud copy changed elsewhere is never overwritten', () async {
      final b = backend()..signInAs(SeedIds.owner);
      await b.upload(
          projectId: 'p1', name: 'A', houseText: '{}', designUpdatedAt: 't1');
      b.touchBackupFromOtherDevice('p1', '{"x":1}', 't9');
      await expectLater(
          b.upload(
              projectId: 'p1',
              name: 'A',
              houseText: '{}',
              designUpdatedAt: 't2',
              expectedPreviousUpdatedAt: 't1'),
          throwsA(
              predicate((e) => (e! as ApiFailure).code == ApiCodes.conflict)));
      b.simulateOffline = true;
      await expectLater(
          b.upload(
              projectId: 'p2',
              name: 'B',
              houseText: '{}',
              designUpdatedAt: 't'),
          throwsA(
              predicate((e) => (e! as ApiFailure).code == ApiCodes.network)));
    });
  });

  group('moderation', () {
    test(
        'roles: viewers read, only superadmins grant, nobody changes their own',
        () async {
      final b = backend()..signInAs(SeedIds.admin);
      expect(b.currentAccount!.role, AdminRoles.superadmin);
      await b.setRole(SeedIds.owner2, AdminRoles.viewer);
      await expectLater(
          b.setRole(SeedIds.admin, null), throwsA(isA<ApiFailure>()));
      b.signInAs(SeedIds.owner2);
      expect((await b.todo()).total, greaterThanOrEqualTo(0));
      await expectLater(b.setRole(SeedIds.owner, AdminRoles.viewer),
          throwsA(isA<ApiFailure>()));
      b.signInAs(SeedIds.admin);
      await b.setRole(SeedIds.owner2, null);
      expect(b.accounts[SeedIds.owner2]!.role, isNull);
    });

    test('a reported house is hidden, the owner appeals and it comes back',
        () async {
      final b = backend()..signInAs(SeedIds.owner2);
      await b.report(ReportTarget.post, 'post_aigerim', 'code:fake');
      b.signInAs(SeedIds.admin);
      final open = await b.reports(status: ReportStatus.open);
      final v =
          open.items.singleWhere((r) => r.report.targetId == 'post_aigerim');
      expect(v.targetOwnerId, SeedIds.owner);
      expect(v.targetTitle, isNotEmpty);
      await b.resolveReport(v.report.id, true, 'code:fake');
      expect(b.posts['post_aigerim']!.status, PostStatus.hidden);
      expect(
          b.notices.values.where((n) =>
              n.accountId == SeedIds.owner &&
              n.kind == NoticeKind.contentRemoved),
          isNotEmpty);
      expect(
          b.notices.values.where((n) =>
              n.accountId == SeedIds.owner2 &&
              n.kind == NoticeKind.reportResolved),
          isNotEmpty);

      b.signInAs(SeedIds.owner);
      final appeal = await b.fileAppeal('post', 'post_aigerim', '是我自己的房子');
      b.signInAs(SeedIds.owner2);
      await expectLater(b.fileAppeal('post', 'post_aigerim', 'x'),
          throwsA(isA<ApiFailure>()));
      b.signInAs(SeedIds.admin);
      expect((await b.todo()).appeals.count, 1);
      await b.resolveAppeal(appeal.id, true, '误判');
      expect(b.posts['post_aigerim']!.status, PostStatus.published);
      b.signInAs(SeedIds.owner);
      expect((await b.myAppeals()).single.status, AppealStatus.accepted);
    });

    test('a reported comment is removed and the house recounts', () async {
      final b = backend();
      final c = b.commentsById.values.firstWhere((c) => c.parentId == null);
      final before = b.posts[c.postId]!.commentCount;
      b.signInAs(c.authorId == SeedIds.owner2 ? SeedIds.mason : SeedIds.owner2);
      await b.report(ReportTarget.comment, c.id, 'code:abuse');
      b.signInAs(SeedIds.admin);
      final v = (await b.reports())
          .items
          .singleWhere((r) => r.report.targetId == c.id);
      expect(v.postId, c.postId);
      await b.resolveReport(v.report.id, true, 'code:abuse');
      expect(b.commentsById.containsKey(c.id), isFalse);
      expect(b.posts[c.postId]!.commentCount, lessThan(before));
    });

    test('restriction can be lifted; admins cannot be restricted', () async {
      final b = backend()..signInAs(SeedIds.admin);
      await b.setRestriction(SeedIds.mason, true, 'code:spam');
      expect(b.accounts[SeedIds.mason]!.restricted, isTrue);
      expect((await b.users(restricted: true)).items.map((u) => u.id),
          [SeedIds.mason]);
      await b.setRestriction(SeedIds.mason, false, '已核实');
      expect(b.accounts[SeedIds.mason]!.restricted, isFalse);
      await b.setRole(SeedIds.owner2, AdminRoles.moderator);
      await expectLater(b.setRestriction(SeedIds.owner2, true, 'x'),
          throwsA(isA<ApiFailure>()));
      final detail = await b.accountDetail(SeedIds.mason);
      expect(detail.audit.map((e) => e.action),
          containsAll(['restrict', 'unrestrict']));
    });
  });

  group('notifications', () {
    test('only community pushes can be muted', () async {
      final b = backend()..signInAs(SeedIds.owner);
      await b.saveNotificationSettings(
          const NotificationSettings(muted: [PushCategory.community]));
      expect((await b.notificationSettings()).muted, [PushCategory.community]);
      await expectLater(
          b.saveNotificationSettings(
              const NotificationSettings(muted: ['deals'])),
          throwsA(isA<ApiFailure>()));
    });
  });

  group('design snapshot', () {
    test('extracts quantities of the chosen stages from a template', () {
      var n = 0;
      final doc =
          createTemplate('three', '2026-09-30T00:00:00Z', () => 'id${n++}');
      final walls = extractDesign(doc, ['walls']);
      expect(walls.lines, isNotEmpty);
      expect(walls.lines.every((l) => l.stage == 'walls'), isTrue);
      expect(walls.lines.any((l) => l.source == QtySource.design), isTrue);
      final all = extractDesign(doc, const []);
      expect(all.lines.length, greaterThan(walls.lines.length));
      expect(all.width, doc.footprint.width);
    });
  });
}
