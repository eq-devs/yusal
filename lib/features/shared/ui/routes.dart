import 'package:flutter/widgets.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/scope.dart';
import 'package:yusal/service/storage/project_store.dart';

/// The screens one feature opens in another, as values: a feature says
/// where to go ([pageFor], [openRef]) without importing the page, so features
/// do not import each other's pages and the feature graph stays acyclic.
/// `app.dart` turns each one into its page (`appPage`, an exhaustive
/// switch: a new destination does not compile until it has a page).
sealed class Destination {
  const Destination();
}

final class ToAdmin extends Destination {
  const ToAdmin();
}

final class ToAppeals extends Destination {
  const ToAppeals();
}

final class ToBackup extends Destination {
  const ToBackup({this.highlight});
  final String? highlight;
}

final class ToEditor extends Destination {
  const ToEditor(this.entry, this.store);
  final ProjectEntry entry;
  final ProjectStore store;
}

final class ToLogin extends Destination {
  const ToLogin();
}

final class ToNotices extends Destination {
  const ToNotices();
}

/// One notice's detail: what happened, who, and what they said, with the
/// way into the house or comment it is about.
final class ToNotice extends Destination {
  const ToNotice(this.noticeId, {this.notice});
  final String noticeId;

  /// The notice as the list already had it, shown before it loads.
  final AppNotification? notice;
}

final class ToPost extends Destination {
  const ToPost(this.postId,
      {this.preview, this.comments = false, this.commentId});
  final String postId;
  final HousePost? preview;

  /// Opens at the reviews and comments rather than the top.
  final bool comments;

  /// With [comments], the one to show and mark.
  final String? commentId;
}

/// What others said about my house, with the way back into its design.
final class ToCritiques extends Destination {
  const ToCritiques(this.post, {this.onEdit});
  final HousePost post;
  final VoidCallback? onEdit;
}

final class ToPublishPost extends Destination {
  const ToPublishPost(this.entry);
  final ProjectEntry entry;
}

final class ToShell extends Destination {
  const ToShell();
}

final class ToVision extends Destination {
  const ToVision();
}

/// Where the app builds pages: `main()` and the tests' setup set
/// `Routes.pages = appPage` (from `app.dart`).
abstract final class Routes {
  static Widget Function(Destination)? _pages;

  // ignore: avoid_setters_without_getters
  static set pages(Widget Function(Destination) pages) => _pages = pages;
}

/// The page for [to].
Widget pageFor(Destination to) {
  final pages = Routes._pages;
  if (pages == null) {
    throw StateError('Routes.pages = appPage was not set');
  }
  return pages(to);
}

/// The page of a referenced object (notices and tapped pushes). Requests,
/// quotes, cooperation, chats and pro profiles are not in this version of
/// the app: old notices about them have no page.
Destination? refDestination(RefType type, String id) => switch (type) {
      RefType.post => ToPost(id),
      RefType.appeal || RefType.account => const ToAppeals(),
      _ => null,
    };

/// Opens the page for a referenced object (notices and tapped pushes).
Future<void> openRef(BuildContext context, RefType type, String id) {
  final to = refDestination(type, id);
  if (to == null) return Future<void>.value();
  return pushPage<void>(context, (_) => pageFor(to));
}
