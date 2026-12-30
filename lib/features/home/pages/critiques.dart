import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/home/state/post.dart';
import 'package:yusal/features/home/widgets/critiques.dart';
import 'package:yusal/features/shared/model/models.dart';
import 'package:yusal/features/shared/ui/components.dart';
import 'package:yusal/features/shared/ui/scope.dart';

/// What others said about my house, on its own: the comments and their
/// replies, and the way back into the design to act on them.
class CritiquesPage extends StatelessWidget {
  const CritiquesPage({super.key, required this.post, this.onEdit});

  /// The post as My home had it, for the count while the rest loads.
  final HousePost post;

  /// Opens the design; without it there is no button.
  final VoidCallback? onEdit;

  String _title(int n) => tr3(
      '$n 条点评', '$n пікір', 'Отзывы: $n', n == 1 ? '1 review' : '$n reviews',
      ky: '$n пикир', uz: '$n ta fikr');

  @override
  Widget build(BuildContext context) {
    watchLang(context);
    final edit = onEdit;
    return Live<PostPageData>(
        provider: postPageProvider(post.id),
        loading: Scaffold(
            appBar: AppBar(title: Text(_title(post.commentCount))),
            body: const SkeletonList(
                count: 4, padding: EdgeInsets.fromLTRB(20, 20, 20, 0))),
        builder: (context, data) {
          final (p, _, comments, _) = data;
          final shown = p ?? post;
          return Scaffold(
              appBar: AppBar(
                  // Counted as the comments under it now stand.
                  title: Consumer(
                      builder: (context, ref, _) => Text(_title(ref
                          .watch(commentPagesProvider(post.id))
                          .counted(shown)
                          .commentCount)))),
              body: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: CritiqueSection(
                      post: shown,
                      comments: comments.items,
                      mine: true,
                      meId: context.session.currentAccount?.id,
                      titled: false)),
              bottomNavigationBar: edit == null
                  ? null
                  : SafeArea(
                      minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                      child: FilledButton(
                          key: const Key('critiques-edit'),
                          style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 52)),
                          onPressed: () {
                            Navigator.of(context).pop();
                            edit();
                          },
                          child: Text(tr3('去改设计', 'Жобаны түзету',
                              'Править проект', 'Edit the design',
                              ky: 'Долбоорду оңдоо',
                              uz: 'Loyihani tuzatish')))));
        });
  }
}
