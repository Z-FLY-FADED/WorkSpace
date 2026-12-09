import 'package:atlas_workspace/core/asset_catalog.dart';
import 'package:atlas_workspace/features/knowledge/knowhow_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'All bundled guides have unique keys, valid links and local illustrations',
    () async {
      final catalog = await AssetCatalog.load();
      final articles = (catalog['knowledge'] as List).cast<Map>();
      final assets = <String>{};
      final keys = articles.map((article) => article['stable_key']).toSet();
      expect(articles, hasLength(21));
      expect(keys, {
        for (var index = 1; index <= 21; index++) 'builtin:$index',
      });
      for (final article in articles) {
        final guide = Map<String, dynamic>.from(article['knowhow'] as Map);
        expect(validKnowhowGuide(guide), isTrue);
        expect(guide['key'], article['stable_key']);
        expect(article['title'], isNotEmpty);
        expect(article['summary'], isNotEmpty);
        expect(article['primary_category'], isNotEmpty);
        expect(article['secondary_category'], isNotEmpty);
        final related = (guide['related'] as List).cast<String>();
        expect(related.toSet(), hasLength(related.length));
        expect(related, isNotEmpty);
        expect(related, isNot(contains(guide['key'])));
        expect(related, everyElement(isIn(keys)));
        expect(
          (guide['references'] as List).cast<Map>().map((reference) {
            final url = Uri.tryParse(reference['url'] as String);
            return url != null && url.scheme == 'https' && url.host.isNotEmpty;
          }),
          everyElement(isTrue),
        );
        final chapters = (guide['principles'] as List).cast<Map>();
        expect(chapters, hasLength(3));
        expect(
          chapters.every((entry) => (entry['body'] as String).length > 55),
          isTrue,
        );
        final asset = knowhowFigureAsset(guide)!;
        expect(assets.add(asset), isTrue);
        final bytes = (await rootBundle.load(asset)).buffer.asUint8List();
        expect(String.fromCharCodes(bytes.sublist(8, 12)), 'WEBP');
      }
    },
  );
}
