import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/utils/json.dart';

/// One line of the materials list a builder prices: [key] is the estimate's
/// price key, [name] is in the sender's language.
typedef ShareLine = ({String key, String name, double quantity, String unit});

/// What one builder answered on a link.
class BuilderQuote {
  const BuilderQuote(
      {required this.id,
      required this.name,
      required this.total,
      required this.priced,
      required this.prices,
      required this.note,
      required this.updatedAt});
  final String id;
  final String name;

  /// Their figure for the house: their own total, or their prices added up.
  final int total;

  /// How many lines carry a price.
  final int priced;
  final Map<String, int> prices;
  final String note;
  final DateTime updatedAt;
}

/// A house sent to builders as a link, with what came back.
class BuilderLink {
  const BuilderLink(
      {required this.id,
      required this.token,
      required this.name,
      required this.lines,
      required this.createdAt,
      required this.designUpdatedAt,
      required this.revoked,
      required this.opens,
      required this.quotes});
  final String id;
  final String token;
  final String name;

  /// How many lines the builder was asked to price.
  final int lines;
  final DateTime createdAt;

  /// The design's `updatedAt` when the link was made: the link shows the
  /// house as it was then.
  final String designUpdatedAt;

  /// Switched off: the page shows nothing and takes no answers.
  final bool revoked;

  /// How many times the page was opened.
  final int opens;
  final List<BuilderQuote> quotes;

  /// The address to send. The page is served by the API itself.
  String get url => '$apiBaseUrl/h/$token';
}

BuilderLink builderLinkFrom(Map<String, dynamic> j) => BuilderLink(
        id: '${j['id']}',
        token: '${j['token']}',
        name: '${j['name'] ?? ''}',
        lines: jsonInt(j['lines']) ?? 0,
        createdAt: jsonTime(j['created_at']),
        designUpdatedAt: '${j['design_updated_at'] ?? ''}',
        revoked: j['revoked'] == true,
        opens: jsonInt(j['opens']) ?? 0,
        quotes: [
          for (final q in (j['quotes'] as List? ?? const []))
            if (q is Map<String, dynamic>)
              BuilderQuote(
                  id: '${q['id']}',
                  name: '${q['name'] ?? ''}',
                  total: jsonInt(q['total']) ?? 0,
                  priced: jsonInt(q['priced']) ?? 0,
                  prices: {
                    if (q['prices'] is Map)
                      for (final e in (q['prices'] as Map).entries)
                        if (e.value is num) '${e.key}': (e.value as num).round()
                  },
                  note: '${q['note'] ?? ''}',
                  updatedAt: jsonTime(q['updated_at']))
        ]);

/// Houses sent to builders as private links, and their answers.
abstract interface class ShareRepository {
  /// Makes a link for the house. [picture] and [plan] are PNG, JPEG or WebP,
  /// each at most [maxSharePicture] bytes. Needs a signed-in account.
  Future<BuilderLink> create(
      {required String projectId,
      required String name,
      required String summary,
      required String currency,
      required String lang,
      required String designUpdatedAt,
      required List<ShareLine> lines,
      List<int>? picture,
      List<int>? plan});

  /// The links of one design, newest first, with their answers.
  Future<List<BuilderLink>> links(String projectId);

  /// Switches a link off.
  Future<void> revoke(String id);
}

/// The most bytes a picture of a link may have (yusal-api's
/// `share.MaxPictureBytes`).
const maxSharePicture = 512 * 1024;

/// The longest name of a house or of a line, in code points (yusal-api's
/// `share.MaxName`).
const maxShareName = 80;

/// [name] cut to what a link takes: a long one is no reason not to send it.
String shareName(String name) => name.runes.length <= maxShareName
    ? name
    : '${String.fromCharCodes(name.runes.take(maxShareName - 1))}…';

/// The most lines a link may carry (yusal-api's `share.MaxLines`).
const maxShareLines = 200;

final class HttpShareRepository implements ShareRepository {
  HttpShareRepository(this.api);
  final ApiClient api;

  @override
  Future<BuilderLink> create(
      {required String projectId,
      required String name,
      required String summary,
      required String currency,
      required String lang,
      required String designUpdatedAt,
      required List<ShareLine> lines,
      List<int>? picture,
      List<int>? plan}) async {
    final data = await api.request('POST', '/client/shares', body: {
      'project_id': projectId,
      'name': shareName(name),
      'summary': summary,
      'currency': currency,
      'lang': lang,
      'design_updated_at': designUpdatedAt,
      'lines': [
        for (final l in lines)
          {
            'key': l.key,
            'name': shareName(l.name),
            'quantity': l.quantity,
            'unit': l.unit
          }
      ],
      if (picture != null) 'picture': base64Encode(picture),
      if (plan != null) 'plan': base64Encode(plan),
    });
    final link = builderLinkFrom(data as Map<String, dynamic>);
    api.notify();
    return link;
  }

  @override
  Future<List<BuilderLink>> links(String projectId) async {
    final data = await api
        .request('GET', '/client/shares', query: {'project_id': projectId});
    return [
      for (final j in data as List)
        if (j is Map<String, dynamic>) builderLinkFrom(j)
    ];
  }

  @override
  Future<void> revoke(String id) async {
    await api.request('DELETE', '/client/shares/$id');
    api.notify();
  }
}

final shareRepositoryProvider =
    Provider<ShareRepository>((ref) => HttpShareRepository(ApiClient.app));
