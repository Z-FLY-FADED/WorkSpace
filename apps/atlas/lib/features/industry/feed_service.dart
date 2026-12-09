import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:xml/xml.dart';
import '../research/public_source_service.dart';

class FeedService {
  static Future<List<Map<String, dynamic>>> read(
    String url,
    String source,
    String industry,
  ) async => parse(await PublicSourceService.fetch(url), url, source, industry);

  static List<Map<String, dynamic>> parse(
    String body,
    String url,
    String source,
    String industry,
  ) {
    final document = XmlDocument.parse(body);
    final rows = <Map<String, dynamic>>[];
    String text(XmlElement element, String name) => element.childElements
        .where((e) => e.name.local == name)
        .map((e) => e.innerText.trim())
        .join(' ');
    for (final entry
        in document.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'item' || e.name.local == 'entry')
            .take(100)) {
      var link = text(entry, 'link');
      if (link.isEmpty) {
        final links = entry.childElements.where((e) => e.name.local == 'link');
        link =
            (links
                        .where((e) => e.getAttribute('rel') == 'alternate')
                        .firstOrNull ??
                    links.firstOrNull)
                ?.getAttribute('href') ??
            '';
      }
      final relative = link.isEmpty ? null : Uri.tryParse(link);
      final uri = relative == null ? null : Uri.parse(url).resolveUri(relative);
      final title = text(entry, 'title');
      if (uri == null ||
          !['https', 'http'].contains(uri.scheme) ||
          title.isEmpty) {
        continue;
      }
      final summary =
          ['description', 'summary', 'content']
              .map((field) => text(entry, field))
              .where((value) => value.isNotEmpty)
              .firstOrNull ??
          '';
      final published = ['pubDate', 'published']
          .map((field) => text(entry, field))
          .where((value) => value.isNotEmpty)
          .firstOrNull;
      rows.add({
        'title': title,
        'summary': PublicSourceService.plainText(summary),
        'canonical_url': uri.removeFragment().toString(),
        'source_name': source,
        'industry': industry,
        'published_at': published ?? text(entry, 'updated'),
        'date_type': published == null ? 'updated' : 'published',
        'url_hash': sha256.convert(utf8.encode(uri.toString())).toString(),
        'discovered_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
    return rows;
  }
}
