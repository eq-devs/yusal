import 'dart:async';
import 'package:flutter/foundation.dart' show ChangeNotifier, Listenable;
import 'package:yusal/features/notices/repository/notice_repository.dart' show shownNotices;
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/home/repository/post_repository.dart'
    show CommentPage, commentPageSize;
import 'backend.dart';
import 'package:yusal/service/api/api_failure.dart';
import 'package:yusal/features/shared/state/session.dart';
import 'package:yusal/features/shared/model/admin_models.dart';
import 'mock_clock.dart';
import 'mock_seed.dart';

/// Words yusal-api refuses in published text.
const _bannedWords = ['押金', 'депозит', 'залог', 'кепілақы', 'кепіл ақы'];

/// The first banned word in [text], or null.
String? bannedWordIn(String text) {
  final t = text.toLowerCase();
  for (final w in _bannedWords) {
    if (t.contains(w)) return w;
  }
  return null;
}

/// In-memory stand-in for the platform backend, for tests only. It enforces the same
/// permissions and state rules a real server must: the client can never
/// mark itself hired, confirm for the other side, or skip review.
///
/// Data lives only in memory and is re-seeded on every launch.
class MockBackend implements Backend, ClockSource {
  MockBackend(
      {MockClock? clock,
      this.latency = const Duration(milliseconds: 120),
      this.autoReviewDelay = const Duration(milliseconds: 900),
      bool seed = true})
      : clock = clock ?? MockClock() {
    if (seed) seedMockData(this);
  }

  final MockClock clock;

  /// Simulated network delay of every call; zero in tests.
  Duration latency;

  /// Null: demands wait for a moderator. Zero: reviewed synchronously.
  /// Otherwise reviewed automatically after the delay.
  Duration? autoReviewDelay;

  /// Developer switch: chat sends, backups and opening a notice fail as if
  /// offline.
  bool simulateOffline = false;

  final _changes = ChangeNotifier();
  @override
  Listenable get changes => _changes;

  // ── storage ──
  /// Houses a moderator took down.
  final _takenDown = <String>{};
  final accounts = <String, Account>{};
  final notices = <String, AppNotification>{};
  final snapshots = <String, DesignSnapshot>{};
  final backupsByAccount = <String, Map<String, BackupRecord>>{};
  final reportsById = <String, Report>{};
  final posts = <String, HousePost>{};
  final commentsById = <String, PostComment>{};
  final likes = <String, Set<String>>{}; // postId -> account ids
  final _commentTimes = <String, List<DateTime>>{};
  final auditLog = <AuditEntry>[];

  /// Sent feedback by request id: text and attached context.
  final feedback = <String, ({String text, Map<String, String>? context})>{};
  final appealsById = <String, Appeal>{};
  final settings = <String, NotificationSettings>{};
  PushPolicy policy = const PushPolicy();

  /// Profiles a moderator hid; the owner cannot show them again.
  final modHidden = <String>{};
  final _blocks = <String, Set<String>>{};
  String? currentId;
  int _seq = 0;

  String newId(String prefix) => '${prefix}_${++_seq}';
  @override
  DateTime get now => clock.now();

  void notify() {
    _sweep();
    // ignore: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
    _changes.notifyListeners();
  }

  /// Developer tool: move time forward and apply what it triggers.
  void advanceTime(Duration d) {
    clock.advance(d);
    notify();
  }

  /// Developer tool: switch to a seeded account without a code.
  void signInAs(String? accountId) {
    currentId = accountId;
    notify();
  }

  Future<T> _io<T>(T Function() body) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    _sweep();
    final result = body();
    notify();
    return result;
  }

  Future<T> _read<T>(T Function() body) async {
    if (latency > Duration.zero) await Future<void>.delayed(latency);
    _sweep();
    return body();
  }

  String get _me {
    final id = currentId;
    if (id == null || accounts[id] == null || accounts[id]!.deleted) {
      throw const ApiFailure(ApiCodes.notSignedIn);
    }
    return id;
  }

  Account get _meAccount => accounts[_me]!;

  void _requireActive() {
    if (_meAccount.restricted) throw const ApiFailure(ApiCodes.restricted);
  }

  void _requireAdmin([String perm = AdminPerms.moderate]) {
    if (!_meAccount.can(perm)) throw const ApiFailure(ApiCodes.forbidden);
  }

  bool _isBlocked(String a, String b) =>
      (_blocks[a]?.contains(b) ?? false) || (_blocks[b]?.contains(a) ?? false);

  void notice(String accountId, NoticeKind kind, RefType refType, String refId,
      {String title = '', String actorId = '', String commentId = '', String text = ''}) {
    final id = newId('n');
    notices[id] = AppNotification(
        id: id,
        accountId: accountId,
        kind: kind,
        refType: refType,
        refId: refId,
        title: title,
        actorId: actorId,
        actorName: actorId.isEmpty ? '' : accounts[actorId]?.displayName ?? '',
        commentId: commentId,
        text: text,
        createdAt: now);
  }

  /// Time-driven changes; none are left in this version of the app.
  void _sweep() {}

  static String normalisePhone(String phone) =>
      phone.replaceAll(RegExp('[^0-9+]'), '');

  @override
  Future<void> signOut() => _io(() => currentId = null);

  @override
  Future<Account> updateName(String name) => _io(() {
        if (name.trim().isEmpty) throw const ApiFailure(ApiCodes.invalidInput);
        final a = _meAccount.copyWith(displayName: name.trim());
        accounts[a.id] = a;
        return a;
      });

  @override
  Future<Account> updatePhone(String phone) => _io(() {
        final p = normalisePhone(phone);
        final digits = p.replaceAll('+', '').length;
        if (p.isNotEmpty && (digits < 10 || digits > 15)) {
          throw const ApiFailure(ApiCodes.invalidInput, 'phone');
        }
        final a = _meAccount.copyWith(phone: p);
        accounts[a.id] = a;
        return a;
      });

  @override
  Future<void> deleteAccount() => _io(() {
        final me = _me;
        accounts[me] = accounts[me]!.copyWith(deleted: true);
        backupsByAccount.remove(me);
        currentId = null;
      });

  @override
  Future<Account?> account(String id) => _read(() => accounts[id]);

  @override
  Account? get currentAccount {
    final a = currentId == null ? null : accounts[currentId];
    return a == null || a.deleted ? null : a;
  }

  // ───────────────────────────── blocks ─────────────────────────────

  @override
  Future<void> block(String accountId) =>
      _io(() => _blocks.putIfAbsent(_me, () => {}).add(accountId));

  @override
  Future<void> unblock(String accountId) =>
      _io(() => _blocks[_me]?.remove(accountId));

  @override
  Future<Set<String>?> keptBlocked() async => null;

  @override
  Future<Set<String>> blocked() => _read(() => {...?_blocks[currentId]});

  // ───────────────────────── notifications ─────────────────────────

  @override
  Future<List<AppNotification>> notifications() =>
      // As the app's repository: kinds this version has no place for stay out.
      _read(() => notices.values
          .where((n) => n.accountId == _me && shownNotices.contains(n.kind))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  @override
  Future<AppNotification> notification(String id) => _read(() {
        if (simulateOffline) throw const ApiFailure(ApiCodes.network);
        final n = notices[id];
        if (n == null ||
            n.accountId != _me ||
            !(shownNotices.contains(n.kind) || n.kind == NoticeKind.unknown)) {
          throw const ApiFailure(ApiCodes.notFound);
        }
        return n;
      });

  @override
  Future<int> unreadNotifications() => _read(() => currentId == null
      ? 0
      : notices.values
          .where((n) => n.accountId == currentId && !n.read)
          .length);

  @override
  Future<void> markRead(String id) => _io(() {
        final n = notices[id];
        if (n != null && n.accountId == _me) notices[id] = n.markRead();
      });

  @override
  Future<void> markAllRead() => _io(() {
        final me = _me;
        for (final n
            in notices.values.where((n) => n.accountId == me).toList()) {
          notices[n.id] = n.markRead();
        }
      });

  // ─────────────────────────── snapshots ───────────────────────────

  @override
  Future<DesignSnapshot> saveSnapshot(DesignSnapshot s) => _io(() {
        final me = _me;
        final id = newId('snap');
        return snapshots[id] = DesignSnapshot(
            id: id,
            ownerId: me,
            projectId: s.projectId,
            projectName: s.projectName,
            designUpdatedAt: s.designUpdatedAt,
            extractedAt: now,
            stages: s.stages,
            lines: s.lines,
            summary: s.summary,
            preview: s.preview,
            planJson: s.planJson);
      });

  @override
  Future<DesignSnapshot?> snapshot(String id, {String? postId}) => _read(() {
        final s = snapshots[id];
        if (s == null) return null;
        if (postId != null) {
          final p = posts[postId];
          if (p == null || p.snapshotId != id || !_postVisible(p)) return null;
          return _publicSnapshot(id);
        }
        if (s.ownerId == currentId) return s;
        if (posts.values.any((p) => p.snapshotId == id && _postVisible(p))) {
          return _publicSnapshot(id);
        }
        return null;
      });

  /// A snapshot as a visitor sees it: no project id.
  DesignSnapshot? _publicSnapshot(String? id) {
    final s = id == null ? null : snapshots[id];
    if (s == null) return null;
    return DesignSnapshot(
        id: s.id,
        ownerId: s.ownerId,
        projectId: '',
        projectName: s.projectName,
        designUpdatedAt: s.designUpdatedAt,
        extractedAt: s.extractedAt,
        stages: s.stages,
        lines: s.lines,
        summary: s.summary,
        preview: s.preview,
        planJson: s.planJson);
  }

  // ──────────────────────────── backups ────────────────────────────

  @override
  Future<List<BackupRecord>> backups() => _read(() => [
        // Like the server's ?summary=true: the list has no houses.
        for (final b in [...?backupsByAccount[_me]?.values])
          BackupRecord(
              projectId: b.projectId,
              name: b.name,
              houseText: '',
              backedUpAt: b.backedUpAt,
              designUpdatedAt: b.designUpdatedAt)
      ]);

  @override
  Future<DateTime?> lastBackedUp() => _read(() {
        DateTime? last;
        for (final b in [...?backupsByAccount[_me]?.values]) {
          if (last == null || b.backedUpAt.isAfter(last)) last = b.backedUpAt;
        }
        return last;
      });

  @override
  Future<BackupRecord?> backup(String projectId) =>
      _read(() => backupsByAccount[_me]?[projectId]);

  @override
  Future<BackupRecord> upload(
          {required String projectId,
          required String name,
          required String houseText,
          required String designUpdatedAt,
          String? expectedPreviousUpdatedAt,
          bool quiet = false}) =>
      (quiet ? _read : _io)(() {
        final me = _me;
        if (simulateOffline) throw const ApiFailure(ApiCodes.network);
        final store = backupsByAccount.putIfAbsent(me, () => {});
        final old = store[projectId];
        // Never overwrite a backup that changed elsewhere since this device
        // last saw it.
        if (old != null &&
            expectedPreviousUpdatedAt != null &&
            old.designUpdatedAt != expectedPreviousUpdatedAt &&
            old.designUpdatedAt != designUpdatedAt) {
          throw const ApiFailure(ApiCodes.conflict);
        }
        return store[projectId] = BackupRecord(
            projectId: projectId,
            name: name,
            houseText: houseText,
            backedUpAt: now,
            designUpdatedAt: designUpdatedAt);
      });

  /// Developer tool: pretend another device changed the cloud copy.
  void touchBackupFromOtherDevice(
      String projectId, String houseText, String designUpdatedAt) {
    final store = backupsByAccount[currentId];
    final old = store?[projectId];
    if (store == null || old == null) return;
    store[projectId] = BackupRecord(
        projectId: projectId,
        name: old.name,
        houseText: houseText,
        backedUpAt: now,
        designUpdatedAt: designUpdatedAt);
    notify();
  }

  // ─────────────────────────── house posts ───────────────────────────

  bool _postVisible(HousePost p) {
    if (p.ownerId == currentId) return true;
    final owner = accounts[p.ownerId];
    if (owner == null || owner.deleted) return false;
    if (currentId != null && _isBlocked(currentId!, p.ownerId)) return false;
    return p.status == PostStatus.published;
  }

  @override
  Future<List<HousePost>> feed(FeedFilter f) => _read(() {
        final q = f.query.trim().toLowerCase();
        final list = posts.values.where((p) {
          if (!_postVisible(p) || p.status != PostStatus.published) {
            return false;
          }
          if (f.region != null && p.region != f.region) return false;
          if (f.openForBuilders && !p.openForBuilders) return false;
          if (f.askingFeedback && !_asksFeedback(p)) return false;
          if (f.tag != null && !p.tags.contains(f.tag)) return false;
          if (q.isNotEmpty &&
              !p.title.toLowerCase().contains(q) &&
              !p.story.toLowerCase().contains(q)) {
            return false;
          }
          return true;
        }).toList();
        switch (f.sort) {
          case FeedSort.newest:
            list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          case FeedSort.popular:
            list.sort((a, b) => (b.likeCount * 2 + b.commentCount)
                .compareTo(a.likeCount * 2 + a.commentCount));
          case FeedSort.topRated:
            list.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
        }
        return list
            .skip((f.page - 1) * f.pageSize)
            .take(f.pageSize)
            .toList();
      });

  @override
  Future<List<String>> suggest(String query) => _read(() {
        final q = query.trim().toLowerCase();
        if (q.runes.length < 2) return const <String>[];
        final found = [
          for (final p in posts.values)
            if (_postVisible(p) && p.title.toLowerCase().contains(q)) p
        ]..sort((a, b) => (b.likeCount * 2 + b.commentCount)
            .compareTo(a.likeCount * 2 + a.commentCount));
        return {for (final p in found) p.title}.take(8).toList();
      });

  @override
  FutureOr<List<int>?> postPreview(String postId) => posts[postId]?.preview;

  @override
  Future<HousePost?> post(String id) => _read(() {
        final p = posts[id];
        return p == null || !_postVisible(p) ? null : p;
      });

  @override
  Future<List<HousePost>> myPosts() =>
      _read(() => posts.values.where((p) => p.ownerId == _me).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  @override
  Future<List<HousePost>> postsBy(String accountId) => _read(() => posts.values
      .where((p) => p.ownerId == accountId && _postVisible(p))
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  @override
  Future<HousePost> publishPost(HousePost d) => _io(() {
        final me = _me;
        _requireActive();
        final snap = snapshots[d.snapshotId];
        if (snap == null || snap.ownerId != me) {
          throw const ApiFailure(ApiCodes.forbidden, 'snapshot');
        }
        if (d.title.trim().isEmpty) {
          throw const ApiFailure(ApiCodes.invalidInput, 'title');
        }
        final word = bannedWordIn('${d.title} ${d.story}');
        if (word != null) {
          throw ApiFailure(ApiCodes.invalidInput, 'banned:$word');
        }
        // What a moderator took down is not published again.
        if (posts.values.any((p) =>
            _takenDown.contains(p.id) &&
            p.ownerId == me &&
            (p.snapshotId == d.snapshotId ||
                (d.projectId.isNotEmpty && p.projectId == d.projectId)))) {
          throw const ApiFailure(ApiCodes.invalidState, 'takenDown');
        }
        final id = newId('post');
        return posts[id] = HousePost(
            id: id,
            ownerId: me,
            projectId: d.projectId,
            snapshotId: d.snapshotId,
            title: d.title.trim(),
            story: d.story.trim(),
            region: d.region,
            createdAt: now,
            updatedAt: now,
            area: d.area,
            floors: d.floors,
            rooms: d.rooms,
            estimatedCost: d.estimatedCost,
            tags: d.tags,
            openForBuilders: d.openForBuilders,
            focus: _focus(d.focus),
            preview: d.preview ?? snap.preview);
      });

  @override
  Future<HousePost> updatePost(HousePost p) => _io(() {
        final old = posts[p.id];
        if (old == null) throw const ApiFailure(ApiCodes.notFound);
        if (old.ownerId != _me) throw const ApiFailure(ApiCodes.forbidden);
        _requireActive();
        final word = bannedWordIn('${p.title} ${p.story}');
        if (word != null) {
          throw ApiFailure(ApiCodes.invalidInput, 'banned:$word');
        }
        return posts[p.id] = old.copyWith(
            title: p.title.trim(),
            story: p.story.trim(),
            region: p.region,
            tags: p.tags,
            openForBuilders: p.openForBuilders,
            showBuild: p.showBuild,
            focus: _focus(p.focus),
            updatedAt: now);
      });

  /// Shared to hear opinions: not looking for builders.
  bool _asksFeedback(HousePost p) => !p.openForBuilders;

  /// Known topics only, at most three, in the order given.
  List<String> _focus(List<String> f) =>
      f.where(feedbackTopics.contains).toSet().take(3).toList();

  @override
  Future<void> hidePost(String id) => _io(() {
        final p = posts[id];
        if (p == null) throw const ApiFailure(ApiCodes.notFound);
        if (p.ownerId != _me && !_meAccount.can(AdminPerms.moderate)) {
          throw const ApiFailure(ApiCodes.forbidden);
        }
        posts[id] = p.copyWith(status: PostStatus.hidden, updatedAt: now);
      });

  @override
  Future<String?> reusePost(String postId) => _io(() {
        final p = posts[postId];
        if (p == null || !_postVisible(p)) {
          throw const ApiFailure(ApiCodes.notFound);
        }
        final plan = snapshots[p.snapshotId]?.planJson;
        if (plan == null) throw const ApiFailure(ApiCodes.notFound, 'plan');
        posts[postId] = p.copyWith(reuseCount: p.reuseCount + 1);
        if (p.ownerId != currentId) {
          notice(p.ownerId, NoticeKind.postReused, RefType.post, postId,
              title: p.title, actorId: currentId ?? '');
        }
        return plan;
      });

  @override
  Future<bool> toggleLike(String postId) => _io(() {
        final me = _me;
        final p = posts[postId];
        if (p == null || !_postVisible(p)) {
          throw const ApiFailure(ApiCodes.notFound);
        }
        final set = likes.putIfAbsent(postId, () => {});
        final on = !set.remove(me);
        if (on) set.add(me);
        posts[postId] = p.copyWith(likeCount: set.length);
        if (on && p.ownerId != me) {
          notice(p.ownerId, NoticeKind.postLiked, RefType.post, postId,
              title: p.title, actorId: me);
        }
        return on;
      });

  @override
  Future<bool> setLike(String postId, bool liked) async =>
      (likes[postId]?.contains(currentId) ?? false) == liked
          ? _read(() {
              final p = posts[postId];
              if (p == null || !_postVisible(p)) {
                throw const ApiFailure(ApiCodes.notFound);
              }
              return liked;
            })
          : toggleLike(postId);

  @override
  Future<bool> liked(String postId) => _read(
      () => currentId != null && (likes[postId]?.contains(currentId) ?? false));

  @override
  Future<List<HousePost>?> keptFeed(FeedFilter f) async => null;

  @override
  Future<List<HousePost>> likedHouses() async => [
        for (final id in await likedPosts())
          if (await post(id) case final p?) p
      ];

  @override
  Future<List<String>> likedPosts() => _read(() => [
        for (final e in likes.entries)
          if (currentId != null && e.value.contains(currentId)) e.key
      ]);

  /// Every comment of a house the caller may see, newest first (what the
  /// server answers without `limit` and `before`; tests read it).
  Future<List<PostComment>> comments(String postId) => _read(() {
        final p = posts[postId];
        if (p == null || !_postVisible(p)) return const [];
        return commentsById.values.where((c) => c.postId == postId).where(_shownComment)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      });

  /// Comments by deleted accounts, or by someone the caller blocked or
  /// who blocked them, are left out.
  bool _shownComment(PostComment c) =>
      !(accounts[c.authorId]?.deleted ?? true) &&
      (currentId == null || !_isBlocked(currentId!, c.authorId));

  /// Pages are the server's: keyset on created_at then id, newest first;
  /// [limit] below 1 is 50 and above 100 is 100; the next cursor is decided
  /// before authors are filtered, so a page may be empty and still have one.
  @override
  Future<CommentPage> commentPage(String postId,
          {String? before, int limit = commentPageSize}) =>
      _read(() {
        final p = posts[postId];
        if (p == null || !_postVisible(p)) {
          return (items: const <PostComment>[], next: null);
        }
        final n = limit < 1 ? 50 : (limit > 100 ? 100 : limit);
        final from = before == null || before.isEmpty
            ? null
            : _parseCommentCursor(before);
        final top = commentsById.values
            .where((c) =>
                c.postId == postId &&
                c.parentId == null &&
                (from == null || _commentOrder(c, from) > 0))
            .toList()
          ..sort(_commentOrder);
        final page = top.take(n).toList();
        final ids = {for (final c in page) c.id};
        final replies = commentsById.values
            .where((c) => ids.contains(c.parentId))
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        final items = [...page, ...replies.take(1000)]
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return (
          items: items.where(_shownComment).toList(),
          next: top.length > n ? _commentCursor(page.last) : null,
        );
      });

  /// Newest first; equal times by id, larger first (ids compared by length,
  /// then letters, so `cmt_10` follows `cmt_9`).
  static int _commentOrder(PostComment a, PostComment b) {
    final t = b.createdAt.compareTo(a.createdAt);
    if (t != 0) return t;
    final l = b.id.length.compareTo(a.id.length);
    return l != 0 ? l : b.id.compareTo(a.id);
  }

  static String _commentCursor(PostComment c) =>
      '${c.createdAt.toUtc().microsecondsSinceEpoch}~${c.id}';

  /// The critique a cursor stands for (only its time and id matter).
  static PostComment _parseCommentCursor(String cursor) {
    final i = cursor.indexOf('~');
    final micros = i < 0 ? null : int.tryParse(cursor.substring(0, i));
    if (micros == null) {
      throw const ApiFailure(ApiCodes.invalidInput, 'before');
    }
    return PostComment(
        id: cursor.substring(i + 1),
        postId: '',
        authorId: '',
        text: '',
        createdAt:
            DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: true));
  }

  @override
  Future<PostComment> comment(String postId, String text,
          {int? rating, String? topic, String? room, String? parentId}) =>
      _io(() {
        final me = _me;
        _requireActive();
        final p = posts[postId];
        if (p == null || !_postVisible(p)) {
          throw const ApiFailure(ApiCodes.notFound);
        }
        final parent = parentId == null ? null : commentsById[parentId];
        if (parentId != null &&
            (parent == null ||
                parent.postId != postId ||
                parent.parentId != null)) {
          throw const ApiFailure(ApiCodes.notFound, 'parent');
        }
        for (final other in [p.ownerId, if (parent != null) parent.authorId]) {
          if ((_blocks[me]?.contains(other) ?? false) ||
              (_blocks[other]?.contains(me) ?? false)) {
            throw const ApiFailure(ApiCodes.blocked);
          }
        }
        if (parent != null && (rating != null || topic != null || room != null)) {
          throw const ApiFailure(ApiCodes.invalidInput, 'reply');
        }
        if (parent != null && text.trim().isEmpty) {
          throw const ApiFailure(ApiCodes.invalidInput, 'empty');
        }
        if (topic != null && !feedbackTopics.contains(topic)) {
          throw const ApiFailure(ApiCodes.invalidInput, 'topic');
        }
        if (room != null &&
            !RegExp(r'^[A-Za-z0-9._:-]{1,64}$').hasMatch(room)) {
          throw const ApiFailure(ApiCodes.invalidInput, 'room');
        }
        if (text.trim().isEmpty && rating == null) {
          throw const ApiFailure(ApiCodes.invalidInput, 'empty');
        }
        if (rating != null && (rating < 1 || rating > 5)) {
          throw const ApiFailure(ApiCodes.invalidInput, 'rating');
        }
        if (rating != null && p.ownerId == me) {
          throw const ApiFailure(ApiCodes.invalidState, 'own');
        }
        final word = bannedWordIn(text);
        if (word != null) {
          throw ApiFailure(ApiCodes.invalidInput, 'banned:$word');
        }
        final times = _commentTimes.putIfAbsent(me, () => [])
          ..removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
        if (times.length >= 10) throw const ApiFailure(ApiCodes.rateLimited);
        times.add(now);
        // One rating per person: a new rating replaces the old one.
        var sum = p.ratingSum;
        var count = p.ratingCount;
        if (rating != null) {
          final prev = commentsById.values
              .where((c) =>
                  c.postId == postId && c.authorId == me && c.rating != null)
              .toList();
          for (final c in prev) {
            sum -= c.rating!;
            count--;
            // Keep a critique others replied to; only its rating moves.
            if (commentsById.values.any((r) => r.parentId == c.id)) {
              commentsById[c.id] = c.copyWith(clearRating: true);
            } else {
              commentsById.remove(c.id);
            }
          }
          sum += rating;
          count++;
        }
        final id = newId('cmt');
        final c = commentsById[id] = PostComment(
            id: id,
            postId: postId,
            authorId: me,
            text: text.trim(),
            rating: rating,
            topic: topic,
            room: room,
            parentId: parentId,
            createdAt: now);
        posts[postId] = p.copyWith(
            commentCount:
                commentsById.values.where((c) => c.postId == postId).length,
            ratingSum: sum,
            ratingCount: count);
        // A reply to the owner's own comment tells them once, as a reply.
        if (p.ownerId != me && parent?.authorId != p.ownerId) {
          notice(p.ownerId, NoticeKind.postCommented, RefType.post, postId,
              title: p.title, actorId: me, commentId: id, text: c.text);
        }
        if (parent != null && parent.authorId != me) {
          notice(
              parent.authorId, NoticeKind.commentReplied, RefType.post, postId,
              title: p.title, actorId: me, commentId: id, text: c.text);
        }
        return c;
      });

  @override
  Future<PostComment> markHelpful(String commentId, bool helpful) => _io(() {
        final me = _me;
        final c = commentsById[commentId];
        if (c == null) throw const ApiFailure(ApiCodes.notFound);
        final p = posts[c.postId]!;
        if (p.ownerId != me) throw const ApiFailure(ApiCodes.forbidden);
        if (c.parentId != null || c.authorId == me) {
          throw const ApiFailure(ApiCodes.invalidState);
        }
        final next = commentsById[c.id] = c.copyWith(helpful: helpful);
        if (helpful && !c.helpful) {
          notice(c.authorId, NoticeKind.commentHelpful, RefType.post, p.id,
              title: p.title, actorId: me, commentId: c.id, text: c.text);
        }
        return next;
      });

  @override
  Future<void> deleteComment(String id) => _io(() {
        final c = commentsById[id];
        if (c == null) throw const ApiFailure(ApiCodes.notFound);
        final p = posts[c.postId]!;
        if (c.authorId != _me &&
            p.ownerId != _me &&
            !_meAccount.can(AdminPerms.moderate)) {
          throw const ApiFailure(ApiCodes.forbidden);
        }
        _removeComment(c);
        if (c.authorId != _me && p.ownerId != _me) {
          // A moderator took it down: its author hears, as from the server.
          final words = c.text.runes.toList();
          notice(c.authorId, NoticeKind.contentRemoved, RefType.post, p.id,
              title: words.length > 60
                  ? '${String.fromCharCodes(words.take(60))}…'
                  : c.text,
              commentId: c.id);
        }
      });

  void _removeComment(PostComment c) {
    final p = posts[c.postId]!;
    final gone = {
      c.id,
      for (final r in commentsById.values)
        if (r.parentId == c.id) r.id,
    };
    commentsById.removeWhere((id, _) => gone.contains(id));
    // The server forgets the words of removed comments in its notices.
    for (final n in notices.values.toList()) {
      if (gone.contains(n.commentId) && n.text.isNotEmpty) {
        notices[n.id] = AppNotification(
            id: n.id,
            accountId: n.accountId,
            kind: n.kind,
            refType: n.refType,
            refId: n.refId,
            createdAt: n.createdAt,
            title: n.title,
            actorId: n.actorId,
            actorName: n.actorName,
            commentId: n.commentId,
            read: n.read);
      }
    }
    posts[p.id] = p.copyWith(
        commentCount: commentsById.values.where((x) => x.postId == p.id).length,
        ratingSum: c.rating == null ? null : p.ratingSum - c.rating!,
        ratingCount: c.rating == null ? null : p.ratingCount - 1);
  }

  // ─────────────────────────── feedback ───────────────────────────

  @override
  Future<void> sendFeedback(
          {required String requestId,
          required String text,
          Map<String, String>? context}) =>
      _io(() {
        if (simulateOffline) throw const ApiFailure(ApiCodes.network);
        if (text.trim().isEmpty) throw const ApiFailure(ApiCodes.invalidInput);
        feedback.putIfAbsent(
            requestId, () => (text: text.trim(), context: context));
      });

  // ─────────────────────────── moderation ───────────────────────────

  void _record(String by, String action, String target, String targetId,
      String title, String reason) {
    auditLog.add(AuditEntry(
        by: by,
        at: now,
        action: action,
        target: target,
        targetId: targetId,
        title: title,
        reason: reason,
        byName: accounts[by]?.displayName ?? ''));
  }

  /// Owner, title and (for comments) house of a reported record.
  ({String owner, String title, String? postId}) _target(
      ReportTarget kind, String id) {
    switch (kind) {
      case ReportTarget.demand || ReportTarget.profile || ReportTarget.message:
        break;
      case ReportTarget.account:
        final a = accounts[id];
        if (a != null) return (owner: id, title: a.displayName, postId: null);
      case ReportTarget.post:
        final p = posts[id];
        if (p != null) return (owner: p.ownerId, title: p.title, postId: id);
      case ReportTarget.comment:
        final c = commentsById[id];
        if (c != null) {
          final t = c.text.length > 60 ? '${c.text.substring(0, 60)}…' : c.text;
          return (owner: c.authorId, title: t, postId: c.postId);
        }
    }
    return (owner: '', title: '', postId: null);
  }

  @override
  Future<void> report(ReportTarget target, String targetId, String reason) =>
      _io(() {
        final me = _me;
        if (reason.trim().isEmpty) {
          throw const ApiFailure(ApiCodes.invalidInput);
        }
        final dup = reportsById.values.any((r) =>
            r.reporterId == me &&
            r.targetId == targetId &&
            r.status == ReportStatus.open);
        if (dup) return;
        final id = newId('rep');
        reportsById[id] = Report(
            id: id,
            reporterId: me,
            target: target,
            targetId: targetId,
            reason: reason.trim(),
            createdAt: now);
      });

  @override
  Future<Appeal> fileAppeal(String target, String targetId, String text) =>
      _io(() {
        final me = _me;
        if (text.trim().isEmpty || text.length > 1000) {
          throw const ApiFailure(ApiCodes.invalidInput);
        }
        final kind = switch (target) {
          'demand' => ReportTarget.demand,
          'profile' => ReportTarget.profile,
          'post' => ReportTarget.post,
          'account' => ReportTarget.account,
          _ => throw const ApiFailure(ApiCodes.invalidInput, 'target'),
        };
        final t = _target(kind, targetId);
        if (t.owner != me) throw const ApiFailure(ApiCodes.forbidden);
        for (final a in appealsById.values) {
          if (a.accountId == me &&
              a.targetId == targetId &&
              a.status == AppealStatus.open) {
            return a;
          }
        }
        final id = newId('appeal');
        return appealsById[id] = Appeal(
            id: id,
            accountId: me,
            target: target,
            targetId: targetId,
            targetTitle: t.title,
            text: text.trim(),
            createdAt: now);
      });

  @override
  Future<List<Appeal>> myAppeals() => _read(() {
        final me = _me;
        return appealsById.values.where((a) => a.accountId == me).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      });

  // ─────────────────────────── trust ───────────────────────────

  @override
  Future<NotificationSettings> notificationSettings() =>
      _read(() => settings[_me] ?? const NotificationSettings());

  @override
  Future<NotificationSettings> saveNotificationSettings(
          NotificationSettings s) =>
      _io(() {
        final me = _me;
        if (s.muted.any(
            (m) => m != PushCategory.community)) {
          throw const ApiFailure(ApiCodes.invalidInput);
        }
        return settings[me] = s;
      });

  // ─────────────────────────── back office ───────────────────────────

  List<T> _sorted<T>(Iterable<T> items, DateTime Function(T) at,
          {bool oldest = false}) =>
      items.toList()
        ..sort(
            (a, b) => oldest ? at(a).compareTo(at(b)) : at(b).compareTo(at(a)));

  @override
  Future<AdminTodo> todo() => _read(() {
        _requireAdmin(AdminPerms.read);
        TodoList<T> list<T>(List<T> all) =>
            TodoList(all.length, all.take(5).toList());
        return AdminTodo(
            reports: list(_sorted(
                reportsById.values.where((r) => r.status == ReportStatus.open),
                (r) => r.createdAt,
                oldest: true)),
            appeals: list(_sorted(
                appealsById.values.where((a) => a.status == AppealStatus.open),
                (a) => a.createdAt,
                oldest: true)));
      });

  @override
  Future<AdminDashboard> dashboard() => _read(() {
        _requireAdmin(AdminPerms.read);
        final today = DateTime(now.year, now.month, now.day);
        bool on(DateTime? t, DateTime day) =>
            t != null &&
            !t.isBefore(day) &&
            t.isBefore(day.add(const Duration(days: 1)));
        final published =
            posts.values.where((p) => p.status == PostStatus.published);
        return AdminDashboard(today: {
          'active': 1,
          'new_users':
              accounts.values.where((a) => on(a.createdAt, today)).length,
          'new_posts': published.where((p) => on(p.createdAt, today)).length,
        }, totals: {
          'users': accounts.values.where((a) => !a.deleted).length,
          'posts': published.length,
        });
      });

  @override
  Future<Paged<ReportView>> reports(
          {ReportStatus? status, int page = 1, int pageSize = 20}) =>
      _read(() {
        _requireAdmin(AdminPerms.read);
        final list = reportsById.values
            .where((r) => status == null || r.status == status)
            .toList()
          ..sort((a, b) {
            final open = (b.status == ReportStatus.open ? 1 : 0)
                .compareTo(a.status == ReportStatus.open ? 1 : 0);
            return open != 0 ? open : b.createdAt.compareTo(a.createdAt);
          });
        final pg = Paged.of(list, page, pageSize);
        return Paged([
          for (final r in pg.items)
            () {
              final t = _target(r.target, r.targetId);
              return ReportView(
                  report: r,
                  reporterName: accounts[r.reporterId]?.displayName ?? '',
                  targetTitle: t.title,
                  targetOwnerId: t.owner,
                  targetOwnerName: accounts[t.owner]?.displayName ?? '',
                  postId: t.postId);
            }()
        ], total: pg.total, page: pg.page, pageSize: pg.pageSize);
      });

  @override
  Future<void> resolveReport(String reportId, bool upheld, String note) =>
      _io(() {
        _requireAdmin();
        final me = _me;
        final r = reportsById[reportId];
        if (r == null || r.status != ReportStatus.open) {
          throw const ApiFailure(ApiCodes.invalidState);
        }
        if (note.trim().isEmpty) throw const ApiFailure(ApiCodes.invalidInput);
        final t = _target(r.target, r.targetId);
        reportsById[r.id] = r.handle(
            upheld ? ReportStatus.upheld : ReportStatus.dismissed,
            me,
            now,
            note.trim());
        if (upheld) {
          switch (r.target) {
            case ReportTarget.demand || ReportTarget.profile:
              break;
            case ReportTarget.account:
              _restrict(me, r.targetId, true, note.trim());
            case ReportTarget.post:
              final p = posts[r.targetId];
              if (p != null) {
                posts[p.id] = p.copyWith(status: PostStatus.hidden);
              }
            case ReportTarget.comment:
              final c = commentsById[r.targetId];
              if (c != null) _removeComment(c);
            case ReportTarget.message:
              break;
          }
          if (t.owner.isNotEmpty && r.target != ReportTarget.account) {
            final comment = r.target == ReportTarget.comment;
            notice(
                t.owner,
                NoticeKind.contentRemoved,
                comment
                    ? RefType.post
                    : switch (r.target) {
                        ReportTarget.demand => RefType.demand,
                        ReportTarget.profile => RefType.profile,
                        ReportTarget.post => RefType.post,
                        _ => RefType.account,
                      },
                comment ? (t.postId ?? '') : r.targetId,
                title: t.title,
                commentId: comment ? r.targetId : '');
          }
        }
        notice(r.reporterId, NoticeKind.reportResolved, RefType.report, r.id,
            title: t.title);
        _record(me, upheld ? 'uphold' : 'dismiss', r.target.name, r.targetId,
            t.title, note.trim());
      });

  void _restrict(String by, String accountId, bool restricted, String note) {
    final a = accounts[accountId];
    if (a == null) throw const ApiFailure(ApiCodes.notFound);
    accounts[a.id] = a.copyWith(restricted: restricted);
    notice(
        accountId,
        restricted ? NoticeKind.accountRestricted : NoticeKind.accountRestored,
        RefType.account,
        accountId,
        title: note);
    _record(by, restricted ? 'restrict' : 'unrestrict', 'account', accountId,
        a.displayName, note);
  }

  @override
  Future<void> setRestriction(String accountId, bool restricted, String note) =>
      _io(() {
        _requireAdmin();
        if (note.trim().isEmpty) throw const ApiFailure(ApiCodes.invalidInput);
        final a = accounts[accountId];
        if (a == null) throw const ApiFailure(ApiCodes.notFound);
        if (restricted && a.role != null) {
          throw const ApiFailure(ApiCodes.invalidState);
        }
        if (a.restricted == restricted) return;
        _restrict(_me, accountId, restricted, note.trim());
      });

  @override
  Future<void> setPostHidden(String postId, bool hidden, String note) =>
      _io(() {
        _requireAdmin();
        if (note.trim().isEmpty) throw const ApiFailure(ApiCodes.invalidInput);
        final p = posts[postId];
        if (p == null) throw const ApiFailure(ApiCodes.notFound);
        posts[p.id] = p.copyWith(
            status: hidden ? PostStatus.hidden : PostStatus.published);
        hidden ? _takenDown.add(p.id) : _takenDown.remove(p.id);
        if (hidden) {
          notice(p.ownerId, NoticeKind.contentRemoved, RefType.post, p.id,
              title: p.title);
        }
        _record(_me, hidden ? 'post_hide' : 'post_show', 'post', p.id, p.title,
            note.trim());
      });

  @override
  Future<Paged<Appeal>> appeals(
          {AppealStatus? status, int page = 1, int pageSize = 20}) =>
      _read(() {
        _requireAdmin(AdminPerms.read);
        final list = _sorted(
            appealsById.values
                .where((a) => status == null || a.status == status),
            (a) => a.createdAt);
        final pg = Paged.of(list, page, pageSize);
        return Paged([
          for (final a in pg.items)
            Appeal(
                id: a.id,
                accountId: a.accountId,
                target: a.target,
                targetId: a.targetId,
                text: a.text,
                createdAt: a.createdAt,
                targetTitle: a.targetTitle,
                accountName: accounts[a.accountId]?.displayName ?? '',
                status: a.status,
                resolution: a.resolution,
                handledAt: a.handledAt)
        ], total: pg.total, page: pg.page, pageSize: pg.pageSize);
      });

  @override
  Future<void> resolveAppeal(String id, bool accept, String note) => _io(() {
        _requireAdmin();
        final me = _me;
        final a = appealsById[id];
        if (a == null || a.status != AppealStatus.open) {
          throw const ApiFailure(ApiCodes.invalidState);
        }
        if (note.trim().isEmpty) throw const ApiFailure(ApiCodes.invalidInput);
        if (accept) {
          switch (a.target) {
            case 'account':
              _restrict(me, a.accountId, false, note.trim());
            case 'post':
              final p = posts[a.targetId];
              if (p != null) {
                posts[p.id] = p.copyWith(status: PostStatus.published);
              }
          }
        }
        appealsById[id] = Appeal(
            id: a.id,
            accountId: a.accountId,
            target: a.target,
            targetId: a.targetId,
            text: a.text,
            createdAt: a.createdAt,
            targetTitle: a.targetTitle,
            status: accept ? AppealStatus.accepted : AppealStatus.rejected,
            resolution: note.trim(),
            handledAt: now);
        notice(a.accountId, NoticeKind.appealAnswered, RefType.appeal, a.id,
            title: a.target == 'account' ? '' : a.targetTitle);
        _record(me, accept ? 'appeal_accept' : 'appeal_reject', a.target,
            a.targetId, a.targetTitle, note.trim());
      });

  @override
  Future<Paged<AuditEntry>> audit(
          {String? by, String? targetId, int page = 1, int pageSize = 20}) =>
      _read(() {
        _requireAdmin(AdminPerms.read);
        return Paged.of(
            auditLog.reversed
                .where((a) =>
                    (by == null || a.by == by) &&
                    (targetId == null || a.targetId == targetId))
                .toList(),
            page,
            pageSize);
      });

  AdminUserRow _row(Account a) => AdminUserRow(
      id: a.id,
      name: a.displayName,
      createdAt: a.createdAt,
      restricted: a.restricted,
      deleted: a.deleted,
      role: a.role);

  @override
  Future<Paged<AdminUserRow>> users(
          {String query = '',
          bool restricted = false,
          bool admins = false,
          int page = 1,
          int pageSize = 20}) =>
      _read(() {
        _requireAdmin(AdminPerms.read);
        final q = query.trim().toLowerCase();
        return Paged.of(
            _sorted(
                accounts.values.where((a) =>
                    !a.deleted &&
                    (q.isEmpty ||
                        a.displayName.toLowerCase().contains(q) ||
                        a.id == query.trim()) &&
                    (!restricted || a.restricted) &&
                    (!admins || a.role != null)),
                (a) => a.createdAt).map(_row).toList(),
            page,
            pageSize);
      });

  @override
  Future<List<AdminUserRow>> team() => _read(() {
        _requireAdmin(AdminPerms.read);
        return accounts.values
            .where((a) => a.role != null && !a.deleted)
            .map(_row)
            .toList();
      });

  @override
  Future<void> setRole(String accountId, String? role) => _io(() {
        _requireAdmin(AdminPerms.team);
        final me = _me;
        if (accountId == me) throw const ApiFailure(ApiCodes.invalidState);
        if (role != null && !AdminRoles.all.contains(role)) {
          throw const ApiFailure(ApiCodes.invalidInput, 'role');
        }
        final a = accounts[accountId];
        if (a == null || a.deleted) throw const ApiFailure(ApiCodes.notFound);
        if (role != null && a.restricted) {
          throw const ApiFailure(ApiCodes.invalidState);
        }
        accounts[a.id] = a.withRole(role);
        _record(me, role == null ? 'role_revoke' : 'role_grant:$role',
            'account', a.id, a.displayName, '');
      });

  @override
  Future<AccountDetail> accountDetail(String accountId) => _read(() {
        _requireAdmin(AdminPerms.read);
        final a = accounts[accountId];
        if (a == null) throw const ApiFailure(ApiCodes.notFound);
        final mine = {
          ...posts.values.where((p) => p.ownerId == accountId).map((p) => p.id),
          accountId,
        };
        return AccountDetail(
            account: a,
            posts: [
              for (final p in posts.values.where((p) => p.ownerId == accountId))
                (
                  id: p.id,
                  title: p.title,
                  hidden: p.status == PostStatus.hidden,
                  featured: false
                )
            ],
            reportsAbout: _sorted(
                reportsById.values.where((r) => mine.contains(r.targetId)),
                (r) => r.createdAt),
            reportsFiled: reportsById.values
                .where((r) => r.reporterId == accountId)
                .length,
            appeals: _sorted(
                appealsById.values.where((x) => x.accountId == accountId),
                (x) => x.createdAt),
            audit: auditLog.reversed
                .where((e) => mine.contains(e.targetId))
                .take(50)
                .toList());
      });

  @override
  Future<PushPolicy> pushPolicy() => _read(() {
        _requireAdmin(AdminPerms.read);
        return policy;
      });

  @override
  Future<PushPolicy> savePushPolicy(PushPolicy p) => _io(() {
        _requireAdmin(AdminPerms.operate);
        if (p.dailyCap < 0 || p.dailyCap > 100) {
          throw const ApiFailure(ApiCodes.invalidInput);
        }
        _record(_me, 'push_policy', 'platform', 'push-policy', '',
            '${p.quietStart}–${p.quietEnd} · ${p.dailyCap}');
        return policy = p;
      });
}

extension on Account {
  Account withRole(String? role) => Account(
      id: id,
      phone: phone,
      displayName: displayName,
      createdAt: createdAt,
      email: email,
      deleted: deleted,
      restricted: restricted,
      role: role);
}

extension on Report {
  Report handle(ReportStatus status, String by, DateTime at, String note) =>
      Report(
          id: id,
          reporterId: reporterId,
          target: target,
          targetId: targetId,
          reason: reason,
          createdAt: createdAt,
          status: status,
          handledBy: by,
          handledAt: at,
          resolution: note);
}
