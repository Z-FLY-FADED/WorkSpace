import 'dart:convert';

import 'package:http/http.dart' as http;

import '../planning/planning.dart' show jsonObject;

Future<Map<String, dynamic>> fetchMarketJson(
  http.Client client,
  Uri uri, {
  Map<String, String> headers = const {},
  Duration timeout = const Duration(seconds: 8),
}) async {
  try {
    final response = await client
        .get(
          uri,
          headers: {
            'accept': 'application/json',
            'user-agent': 'Mozilla/5.0 WorkSpace/0.6',
            ...headers,
          },
        )
        .timeout(timeout);
    return response.statusCode == 200
        ? jsonObject(jsonDecode(utf8.decode(response.bodyBytes)))
        : {};
  } on Exception {
    return {};
  }
}
