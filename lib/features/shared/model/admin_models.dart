// Back-office and trust records: paged lists, the to-do list, the dashboard,
// appeals, worker verification, new-demand alerts and push settings.
import 'package:yusal/features/shared/model/models.dart';

/// One page of a back-office list.
class Paged<T> {
  const Paged(this.items,
      {required this.total, this.page = 1, this.pageSize = 20});
  final List<T> items;
  final int total;
  final int page;
  final int pageSize;
  bool get hasMore => page * pageSize < total;
  static Paged<T> of<T>(List<T> all, int page, int size) {
    final from = ((page - 1) * size).clamp(0, all.length);
    final to = (from + size).clamp(0, all.length);
    return Paged(all.sublist(from, to),
        total: all.length, page: page, pageSize: size);
  }
}

/// A report with what a moderator needs to judge it.
class ReportView {
  const ReportView(
      {required this.report,
      this.reporterName = '',
      this.targetTitle = '',
      this.targetOwnerId = '',
      this.targetOwnerName = '',
      this.postId});
  final Report report;
  final String reporterName;
  final String targetTitle;
  final String targetOwnerId;
  final String targetOwnerName;

  /// The house a reported comment belongs to.
  final String? postId;
}

enum AppealStatus { open, accepted, rejected }

/// A request to look again at a decision about one's own record.
class Appeal {
  const Appeal(
      {required this.id,
      required this.accountId,
      required this.target,
      required this.targetId,
      required this.text,
      required this.createdAt,
      this.targetTitle = '',
      this.accountName = '',
      this.status = AppealStatus.open,
      this.resolution = '',
      this.handledAt});
  final String id;
  final String accountId;
  final String targetId;
  final String text;
  final String targetTitle;
  final String accountName;
  final String resolution;

  /// demand | profile | post | account
  final String target;
  final AppealStatus status;
  final DateTime createdAt;
  final DateTime? handledAt;
}

abstract final class PushCategory {
  static const community = 'community';
}

/// One account's push preferences.
class NotificationSettings {
  const NotificationSettings(
      {this.muted = const [], this.quietStart = '', this.quietEnd = ''});
  final List<String> muted;
  final String quietStart;
  final String quietEnd;
}

/// The platform's push restraint.
class PushPolicy {
  const PushPolicy(
      {this.quietStart = '22:00', this.quietEnd = '08:00', this.dailyCap = 10});
  final String quietStart;
  final String quietEnd;
  final int dailyCap;
}

/// One kind of waiting work: how many and the oldest few.
class TodoList<T> {
  const TodoList(this.count, this.items);
  final int count;
  final List<T> items;
}

/// The back office's first screen.
class AdminTodo {
  const AdminTodo(
      {required this.reports, required this.appeals, this.health = const []});
  final TodoList<Report> reports;
  final TodoList<Appeal> appeals;

  /// Warnings, e.g. sweep_stalled.
  final List<String> health;
  int get total => reports.count + appeals.count;
}

/// The back office's numbers.
class AdminDashboard {
  const AdminDashboard({this.today = const {}, this.totals = const {}});

  /// active, new_users, new_posts, …
  final Map<String, int> today;

  /// users, posts, …
  final Map<String, int> totals;
}

/// One account in the back office's user list.
class AdminUserRow {
  const AdminUserRow(
      {required this.id,
      required this.name,
      required this.createdAt,
      this.email = '',
      this.restricted = false,
      this.deleted = false,
      this.role});
  final String id;
  final String name;
  final String email;
  final bool restricted;
  final bool deleted;
  final String? role;
  final DateTime createdAt;
}

/// Everything about one account on one page.
class AccountDetail {
  const AccountDetail(
      {required this.account,
      this.email = '',
      this.lastLogin,
      this.posts = const [],
      this.reportsAbout = const [],
      this.reportsFiled = 0,
      this.appeals = const [],
      this.audit = const [],
      this.banned = false,
      this.methods = const []});
  final Account account;
  final String email;

  /// Banned: cannot sign in or use the app.
  final bool banned;

  /// How the account signs in: email, google, apple, dev.
  final List<String> methods;
  final DateTime? lastLogin;
  final int reportsFiled;
  final List<({String id, String title, bool hidden, bool featured})> posts;
  final List<Report> reportsAbout;
  final List<Appeal> appeals;
  final List<AuditEntry> audit;
}

/// One message from the in-app feedback form.
class FeedbackItem {
  const FeedbackItem(
      {required this.id,
      required this.text,
      required this.createdAt,
      this.accountId,
      this.context = const {},
      this.handledAt});
  final String id;
  final String text;
  final String? accountId;
  final Map<String, String> context;
  final DateTime createdAt;
  final DateTime? handledAt;
}

/// New records on one day, for the trends chart.
class TrendDay {
  const TrendDay(this.date, this.users, this.posts);
  final String date;
  final int users;
  final int posts;
}
