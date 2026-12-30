import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yusal/features/editor/engine/core/analysis/cost_estimate.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/service/api/api_client.dart';
import 'package:yusal/service/firebase_setup.dart';

/// Regions the price lists are kept for; the first is the whole country.
/// yusal-api keeps the same list (`docs/price_keys.json`, checked by
/// `test/platform/price_keys_test.dart`).
const priceRegions = [
  'kz',
  'almaty',
  'astana',
  'shymkent',
  'karaganda',
  'aktobe',
  'pavlodar',
  'kyzylorda',
  'oral',
  'atyrau',
  'kostanay',
  'oskemen',
  'taraz',
  'aktau',
];

/// A price of the user's own to share with others building nearby.
typedef PriceReport = ({String key, bool labour, int price});

/// The price list of each region, kept by the back end from official
/// statistics, the team's entries and what users report.
abstract interface class PriceRepository {
  /// The list of [region]; the last one read when the network is away,
  /// null when there is none.
  Future<PriceBook?> book(String region, Currency currency);

  /// Sends the user's own prices for [region]. Needs a signed-in account.
  Future<void> report(
      String region, Currency currency, List<PriceReport> prices);
}

PriceBook priceBookFromJson(Map<String, dynamic> j, {bool cached = false}) {
  Map<String, PriceQuote> quotes(Object? v) => {
        if (v is Map)
          for (final e in v.entries)
            if (e.value is Map && (e.value as Map)['price'] is num)
              '${e.key}': PriceQuote(((e.value as Map)['price'] as num).round(),
                  source: '${(e.value as Map)['source'] ?? ''}',
                  date: '${(e.value as Map)['date'] ?? ''}',
                  regional: (e.value as Map)['regional'] == true)
      };
  return PriceBook(
      region: '${j['region'] ?? ''}',
      currency: Currency.values.firstWhere((c) => c.name == j['currency'],
          orElse: () => Currency.kzt),
      prices: quotes(j['prices']),
      labour: quotes(j['labour']),
      cached: cached);
}

final class HttpPriceRepository implements PriceRepository {
  HttpPriceRepository(this.api);
  final ApiClient api;

  String _slot(String region, Currency currency) =>
      'price_book_${currency.name}_$region';

  @override
  Future<PriceBook?> book(String region, Currency currency) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final data = await api.request('GET', '/client/prices',
          query: {'region': region, 'currency': currency.name}, auth: false);
      if (data is Map<String, dynamic>) {
        await prefs.setString(_slot(region, currency), jsonEncode(data));
        return priceBookFromJson(data);
      }
    } catch (_) {
      // Offline, or a back end without price lists: use the last one read.
    }
    final kept = prefs.getString(_slot(region, currency));
    if (kept == null) return null;
    try {
      return priceBookFromJson(jsonDecode(kept) as Map<String, dynamic>,
          cached: true);
    } catch (e, s) {
      FirebaseSetup.report(e, s, where: 'price_book.cached');
      return null;
    }
  }

  @override
  Future<void> report(
          String region, Currency currency, List<PriceReport> prices) =>
      api.request('POST', '/client/prices/report', body: {
        'region': region,
        'currency': currency.name,
        'items': [
          for (final p in prices)
            {
              'key': p.key,
              'kind': p.labour ? 'labour' : 'price',
              'price': p.price
            }
        ]
      });
}

final priceRepositoryProvider =
    Provider<PriceRepository>((ref) => HttpPriceRepository(ApiClient.app));

/// The list of a region for pages that show a design without opening it.
final regionPricesProvider =
    FutureProvider.family<PriceBook?, (String, Currency)>(
        (ref, at) => ref.watch(priceRepositoryProvider).book(at.$1, at.$2));

/// The price list [spec] is priced from, asked for and watched by a page;
/// null while there is none.
PriceBook? priceBookOf(WidgetRef ref, CostSpec spec, Currency currency) =>
    spec.region == null || spec.marketSnapshot != null
        ? null
        : ref
            .watch(
                regionPricesProvider((spec.region!, spec.currency ?? currency)))
            .value;

/// Resolve the complete batch together so every row refers to one publication.
final marketPriceResolverProvider =
    Provider<MarketPriceResolver>((ref) => MarketPriceResolver(ApiClient.app));

class MarketPriceResolver {
  MarketPriceResolver(this.api);
  final ApiClient api;

  Future<Map<String, dynamic>> resolve({
    required String region,
    required String asOf,
    required List<Map<String, dynamic>> lines,
    String? projectId,
  }) async {
    // Signed in, the answer also holds the account's own confirmed quotes
    // for this project; signed out it holds public prices only.
    final data = await api.request('POST', '/client/prices/resolve', body: {
      'region': region,
      'currency': 'kzt',
      'as_of': asOf,
      'lines': lines,
      if (projectId != null) 'project_id': projectId,
    });
    return validateMarketResponse(data, lines);
  }
}

/// What an owner paid, one row per product, kept private to the account
/// unless [shared]; shared rows are only ever shown as a median of several
/// accounts. Signed in only.
extension PaidPrices on MarketPriceResolver {
  Future<Map<String, dynamic>> submitInvoice({
    required String region,
    required String projectId,
    required String vendor,
    required String documentNo,
    required String date,
    required bool shared,
    required List<Map<String, dynamic>> rows,
  }) async {
    return await api.request('POST', '/client/prices/invoices', body: {
      'vendor': vendor,
      'region': region,
      'date': date,
      'document_no': documentNo,
      'project_id': projectId,
      'shared': shared,
      'csv': invoiceCsv(rows),
    }) as Map<String, dynamic>;
  }

  /// Budget unit prices against what this project paid, per line.
  Future<List<Map<String, dynamic>>> comparePaid(
      String projectId, List<Map<String, dynamic>> lines) async {
    final data = await api.request('POST', '/client/prices/compare',
        body: {'project_id': projectId, 'lines': lines});
    return [
      for (final r in (data as List)) Map<String, dynamic>.from(r as Map)
    ];
  }
}

/// The paid rows as the CSV the server reads, one row per product. Cells are
/// quoted as RFC 4180 says: a grade such as "B22,5" must reach the server
/// whole, not as "B22 5", which reads as another grade.
String invoiceCsv(List<Map<String, dynamic>> rows) {
  const cols = [
    'material', 'grade', 'diameter_mm', 'unit', 'price', 'quantity', //
    'vat', 'delivery',
  ];
  String cell(Object? v) {
    final s = v == null ? '' : '$v';
    return s.contains(RegExp('[",\r\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
  }

  return [
    cols.join(','),
    for (final r in rows) cols.map((c) => cell(r[c])).join(','),
    '',
  ].join('\n');
}

Map<String, dynamic> validateMarketResponse(
    Object? data, List<Map<String, dynamic>> requests) {
  if (data is! Map<String, dynamic> ||
      data['version'] is! String ||
      (data['version'] as String).isEmpty ||
      data['lines'] is! List) {
    throw const FormatException('Incomplete publication');
  }
  final expected = {for (final request in requests) request['id']: request};
  for (final row in data['lines'] as List) {
    if (row is! Map<String, dynamic>) {
      throw const FormatException('Invalid price line');
    }
    final request = expected.remove(row['id']);
    if (request == null ||
        !{'project', 'supplier', 'official', 'missing'}
            .contains(row['status'])) {
      throw const FormatException('Unexpected price line');
    }
    if (row['status'] != 'missing' &&
        (row['unit'] != request['unit'] ||
            row['price'] is! num ||
            !(row['price'] as num).isFinite ||
            (row['price'] as num) <= 0 ||
            row['date'] is! String ||
            row['source'] is! String)) {
      throw const FormatException('Invalid price or source');
    }
  }
  if (expected.isNotEmpty) throw const FormatException('Missing price lines');
  return data;
}

Map<String, dynamic> freezePriceBook(PriceBook book) {
  Map<String, dynamic> quotes(Map<String, PriceQuote> items) => {
        for (final e in items.entries)
          e.key: {
            'price': e.value.price,
            'source': e.value.source,
            'date': e.value.date,
            if (e.value.regional) 'regional': true,
          }
      };
  return {
    'region': book.region,
    'currency': book.currency.name,
    'prices': quotes(book.prices),
    'labour': quotes(book.labour)
  };
}
