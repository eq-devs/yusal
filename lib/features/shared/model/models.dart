/// Platform domain: accounts, service profiles, demands, applications
/// (sign-ups and quotes), cooperations, chat, reviews, notifications,
/// design snapshots and backups. Pure Dart, no Flutter; every object has a
/// stable id and versioned objects keep their whole history.
library;

/// The longest name a house is given, in characters.
const maxHouseName = 60;

// ───────────────────────── accounts and profiles ─────────────────────────

class Account {
  const Account(
      {required this.id,
      required this.phone,
      required this.displayName,
      required this.createdAt,
      this.email = '',
      this.deleted = false,
      this.restricted = false,
      this.role});
  final String id;
  final String phone;
  final String displayName;

  /// The account's email; '' when it has none (or it is someone else's
  /// account, whose email is not shared).
  final String email;
  final DateTime createdAt;
  final bool deleted;
  final bool restricted;

  /// Back-office role (superadmin, moderator, operator, viewer), or null.
  final String? role;

  /// Whether the role grants [perm] (see [AdminPerms]).
  bool can(String perm) =>
      !deleted && (AdminRoles.perms[role] ?? const []).contains(perm);

  Account copyWith(
          {String? displayName,
          String? phone,
          bool? deleted,
          bool? restricted}) =>
      Account(
          id: id,
          phone: phone ?? this.phone,
          displayName: displayName ?? this.displayName,
          createdAt: createdAt,
          email: email,
          deleted: deleted ?? this.deleted,
          restricted: restricted ?? this.restricted,
          role: role);
}

/// Back-office roles, held on the account like the backend.
abstract final class AdminRoles {
  static const superadmin = 'superadmin';
  static const moderator = 'moderator';
  static const operator = 'operator';
  static const viewer = 'viewer';
  static const all = [superadmin, moderator, operator, viewer];
  static const perms = <String?, List<String>>{
    superadmin: [
      AdminPerms.read,
      AdminPerms.moderate,
      AdminPerms.operate,
      AdminPerms.team
    ],
    moderator: [AdminPerms.read, AdminPerms.moderate],
    operator: [AdminPerms.read, AdminPerms.operate],
    viewer: [AdminPerms.read],
  };
}

abstract final class AdminPerms {
  static const read = 'read';
  static const moderate = 'moderate';
  static const operate = 'operate';
  static const team = 'team';
}

/// Where a quantity came from.
enum QtySource { design, manual, siteMeasure }

/// One quantity of a design snapshot.
class QtyItem {
  const QtyItem(
      {required this.name,
      required this.quantity,
      required this.unit,
      required this.source,
      this.stage});
  final String name;

  /// Null when it will be measured on site.
  final double? quantity;
  final String unit;
  final QtySource source;
  final String? stage;
}

enum NoticeKind {
  newApplication,
  confirmRequest,
  cooperationConfirmed,
  cooperationDeclined,
  agreementChange,
  endRequest,
  ended,
  reviewReceived,
  demandExpiring,
  demandExpired,
  outcomeFollowUp,
  reviewApproved,
  reviewRejected,
  demandChanged,
  applicationNotSelected,
  postLiked,
  postCommented,
  commentReplied,
  commentHelpful,
  postReused,
  milestoneRequested,
  milestoneAnswered,
  workLogged,
  contentRemoved,
  reportResolved,
  accountRestricted,
  accountRestored,
  appealAnswered,
  verificationApproved,
  verificationRejected,
  newDemandMatch,

  /// A kind this version of the app does not know yet.
  unknown,
}

enum RefType {
  demand,
  application,
  cooperation,
  conversation,
  profile,
  post,
  report,
  appeal,
  account
}

class AppNotification {
  const AppNotification(
      {required this.id,
      required this.accountId,
      required this.kind,
      required this.refType,
      required this.refId,
      required this.createdAt,
      this.title = '',
      this.actorId = '',
      this.actorName = '',
      this.commentId = '',
      this.text = '',
      this.read = false});
  final String id;
  final String accountId;
  final String refId;

  /// Short subject, e.g. the house title.
  final String title;
  final NoticeKind kind;
  final RefType refType;
  final DateTime createdAt;

  /// Who did it (empty for decisions and deadlines), and for a comment,
  /// which one and the start of its words.
  final String actorId;
  final String actorName;
  final String commentId;
  final String text;
  final bool read;

  AppNotification markRead() => AppNotification(
      id: id,
      accountId: accountId,
      kind: kind,
      refType: refType,
      refId: refId,
      createdAt: createdAt,
      title: title,
      actorId: actorId,
      actorName: actorName,
      commentId: commentId,
      text: text,
      read: true);
}

// ───────────────────────── design snapshot and backup ─────────────────────────

/// A frozen extract of a design at publish time; later design edits never
/// change it.
class DesignSnapshot {
  const DesignSnapshot(
      {required this.id,
      required this.ownerId,
      required this.projectId,
      required this.projectName,
      required this.designUpdatedAt,
      required this.extractedAt,
      required this.stages,
      required this.lines,
      required this.summary,
      this.preview,
      this.planJson});
  final String id;
  final String ownerId;
  final String projectId;
  final String projectName;
  final String designUpdatedAt;
  final DateTime extractedAt;
  final List<String> stages;
  final List<QtyItem> lines;

  /// Footprint, floors and areas in plain words.
  final String summary;

  /// Plan thumbnail bytes (WebP/PNG) when the design has one.
  final List<int>? preview;

  /// Frozen public geometry only; excludes private notes, specs and budget.
  final String? planJson;
}

class BackupRecord {
  const BackupRecord(
      {required this.projectId,
      required this.name,
      required this.houseText,
      required this.backedUpAt,
      required this.designUpdatedAt});
  final String projectId;
  final String name;
  final String houseText;
  final DateTime backedUpAt;

  /// The design's own updatedAt when it was backed up.
  final String designUpdatedAt;
}

// ───────────────────────────── moderation ─────────────────────────────

enum ReportTarget { demand, profile, account, message, post, comment }

enum ReportStatus { open, upheld, dismissed }

class Report {
  const Report(
      {required this.id,
      required this.reporterId,
      required this.target,
      required this.targetId,
      required this.reason,
      required this.createdAt,
      this.status = ReportStatus.open,
      this.handledBy,
      this.handledAt,
      this.resolution = ''});
  final String id;
  final String reporterId;
  final String targetId;
  final String reason;
  final ReportTarget target;
  final DateTime createdAt;
  final ReportStatus status;
  final String? handledBy;
  final DateTime? handledAt;
  final String resolution;
}

/// Every moderation decision keeps who, when and why.
class AuditEntry {
  const AuditEntry(
      {required this.by,
      required this.at,
      required this.action,
      required this.targetId,
      required this.reason,
      this.target = '',
      this.title = '',
      this.byName = ''});
  final String by;
  final String action;
  final String targetId;
  final String reason;
  final DateTime at;

  /// What kind of record (demand, post, account…) and its title then.
  final String target;
  final String title;

  /// The decider's name ('' for the automatic check).
  final String byName;
}

// ─────────────────────────── house posts ───────────────────────────

enum PostStatus { published, hidden }

/// A house design someone shares with everyone: the heart of the feed.
/// Others look, like, rate and comment; the owner can recruit builders
/// for exactly this house, and professionals can offer to build it.
class HousePost {
  const HousePost(
      {required this.id,
      required this.ownerId,
      required this.projectId,
      required this.snapshotId,
      required this.title,
      required this.story,
      required this.region,
      required this.createdAt,
      required this.updatedAt,
      this.area = 0,
      this.floors = 1,
      this.rooms = 0,
      this.estimatedCost,
      this.tags = const [],
      this.openForBuilders = true,
      this.status = PostStatus.published,
      this.likeCount = 0,
      this.commentCount = 0,
      this.ratingSum = 0,
      this.ratingCount = 0,
      this.reuseCount = 0,
      this.showBuild = false,
      this.featured = false,
      this.focus = const [],
      this.preview});
  final String id;
  final String ownerId;
  final String projectId;
  final String snapshotId;
  final String title;
  final String story;
  final String region;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// m² over all floors, number of floors and rooms, measured from the design.
  final double area;
  final int floors;
  final int rooms;

  /// Estimated building cost in tenge, from the design's estimate.
  final int? estimatedCost;
  final List<String> tags;

  /// The owner welcomes builders to apply and quote for this house. When
  /// off, the house is shared to hear opinions ("求点评").
  final bool openForBuilders;

  /// Up to three [feedbackTopics] the author most wants opinions on.
  final List<String> focus;
  final PostStatus status;
  final int likeCount;
  final int commentCount;
  final int ratingSum;
  final int ratingCount;

  /// How many people started their own house from this design.
  final int reuseCount;

  /// The owner shows who is building this house and what has been
  /// inspected and paid out so far.
  final bool showBuild;

  /// Put first in the feed by the back office.
  final bool featured;
  final List<int>? preview;

  double? get rating => ratingCount == 0 ? null : ratingSum / ratingCount;

  HousePost copyWith(
          {String? title,
          String? story,
          String? region,
          bool? openForBuilders,
          PostStatus? status,
          int? likeCount,
          int? commentCount,
          int? ratingSum,
          int? ratingCount,
          int? reuseCount,
          bool? showBuild,
          DateTime? updatedAt,
          List<String>? focus,
          List<String>? tags,
          bool? featured}) =>
      HousePost(
          id: id,
          ownerId: ownerId,
          projectId: projectId,
          snapshotId: snapshotId,
          title: title ?? this.title,
          story: story ?? this.story,
          region: region ?? this.region,
          createdAt: createdAt,
          updatedAt: updatedAt ?? this.updatedAt,
          area: area,
          floors: floors,
          rooms: rooms,
          estimatedCost: estimatedCost,
          tags: tags ?? this.tags,
          openForBuilders: openForBuilders ?? this.openForBuilders,
          status: status ?? this.status,
          likeCount: likeCount ?? this.likeCount,
          commentCount: commentCount ?? this.commentCount,
          ratingSum: ratingSum ?? this.ratingSum,
          ratingCount: ratingCount ?? this.ratingCount,
          reuseCount: reuseCount ?? this.reuseCount,
          showBuild: showBuild ?? this.showBuild,
          featured: featured ?? this.featured,
          focus: focus ?? this.focus,
          preview: preview);
}

/// A comment on a house post, optionally with a 1–5 rating. One rating
/// per person per house; the text can be edited by its author.
class PostComment {
  const PostComment(
      {required this.id,
      required this.postId,
      required this.authorId,
      required this.text,
      required this.createdAt,
      this.rating,
      this.topic,
      this.room,
      this.parentId,
      this.helpful = false});
  final String id;
  final String postId;
  final String authorId;
  final String text;
  final DateTime createdAt;
  final int? rating;

  /// Which aspect the critique is about, one of [feedbackTopics].
  final String? topic;

  /// The room of the house's plan the critique points at, by its id in
  /// the post's snapshot; null when it is about the whole house.
  final String? room;

  /// Set on a reply; replies are one level deep and carry no rating.
  final String? parentId;

  /// The house's author found this useful; it is shown first.
  final bool helpful;

  PostComment copyWith(
          {bool? helpful, int? rating, bool clearRating = false}) =>
      PostComment(
          id: id,
          postId: postId,
          authorId: authorId,
          text: text,
          createdAt: createdAt,
          rating: clearRating ? null : rating ?? this.rating,
          topic: topic,
          room: room,
          parentId: parentId,
          helpful: helpful ?? this.helpful);
}

/// Aspects an author can ask about and a critique can address.
const feedbackTopics = [
  'layout',
  'light',
  'cost',
  'structure',
  'look',
  'warmth'
];

/// Feed ordering.
enum FeedSort { newest, popular, topRated }

/// Houses the feed asks for at a time; the next page is fetched as the
/// list nears its end.
const feedPageSize = 20;

class FeedFilter {
  const FeedFilter(
      {this.region,
      this.sort = FeedSort.newest,
      this.query = '',
      this.openForBuilders = false,
      this.askingFeedback = false,
      this.tag,
      this.page = 1,
      this.pageSize = feedPageSize});
  final String? region;

  /// Only houses carrying this tag (a [postTags] code).
  final String? tag;

  /// Which page of the feed, from 1, and how many houses a page holds.
  final int page;
  final int pageSize;
  final FeedSort sort;
  final String query;
  final bool openForBuilders;

  /// Only houses shared to hear opinions, not (yet) looking for builders.
  final bool askingFeedback;
}

const postTags = [
  'one_floor',
  'two_floors',
  'brick',
  'wood',
  'sip',
  'garage',
  'budget',
  'large'
];

// ───────────────────────────── dictionaries ─────────────────────────────

/// Pilot region: Almaty and its surroundings.
const regionCodes = [
  'almaty',
  'talgar',
  'kaskelen',
  'esik',
  'konaev',
  'otegen',
];
