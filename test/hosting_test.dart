import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Hosting serves Flutter routes and revalidates the entry page', () {
    final hosting =
        jsonDecode(File('firebase.json').readAsStringSync())['hosting'];
    expect(hosting['public'], 'build/web');
    expect(hosting['rewrites'],
        contains(equals({'source': '**', 'destination': '/index.html'})));
    final rule =
        hosting['headers'].firstWhere((item) => item['source'] == '**');
    expect(rule['headers'],
        contains(equals({'key': 'Cache-Control', 'value': 'no-cache'})));
  });
  test('Hosting entry point bootstraps Flutter from the site root', () {
    final html = File('web/index.html').readAsStringSync();
    expect(html, contains(r'<base href="$FLUTTER_BASE_HREF">'));
    expect(html, contains('src="flutter_bootstrap.js"'));
    expect(html, contains('<title>JobApp</title>'));
  });
}
