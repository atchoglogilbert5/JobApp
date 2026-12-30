import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:html/parser.dart' as html;

class Job {
  final String title, company, location, details, url;
  final bool remote;
  final int posted;
  Job(this.title, this.company, this.location, this.details, this.url,
      this.remote, this.posted);
  String get id => base64Url.encode(utf8.encode(url));
  String get age {
    final days = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(posted * 1000))
        .inDays;
    return days <= 0
        ? 'Today'
        : days == 1
            ? 'Yesterday'
            : '$days days ago';
  }

  bool matches(String query, bool remoteOnly) =>
      (!remoteOnly || remote) &&
      query.trim().toLowerCase().split(RegExp(r'\s+')).every(
          (part) => '$title $company $location'.toLowerCase().contains(part));
  Map<String, dynamic> toMap() => {
        'title': title,
        'company_name': company,
        'location': location,
        'details': details,
        'url': url,
        'remote': remote,
        'created_at': posted
      };
  static Job? read(Map data) {
    final uri = Uri.tryParse(data['url']?.toString() ?? '');
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != 'www.arbeitnow.com' ||
        !uri.path.startsWith('/jobs/') ||
        uri.toString().length > 900) return null;
    String field(String key) => data[key]?.toString().trim() ?? '';
    if (field('title').isEmpty || field('company_name').isEmpty) return null;
    var text = field('details');
    if (text.isEmpty) {
      final raw = field('description').replaceAll(
          RegExp(r'</(p|li|h\d|div)>|<br\s*/?>', caseSensitive: false), '\n');
      text = html
              .parseFragment(raw)
              .text
              ?.replaceAll(RegExp(r'\n\s*\n+'), '\n\n')
              .trim() ??
          '';
    }
    return Job(
        field('title'),
        field('company_name'),
        field('location'),
        text,
        uri.toString(),
        data['remote'] == true,
        int.tryParse(field('created_at')) ?? 0);
  }
}

Future<List<Job>> loadJobs() async {
  final response = await http
      .get(Uri.https('www.arbeitnow.com', '/api/job-board-api'))
      .timeout(const Duration(seconds: 18));
  if (response.statusCode != 200) throw Exception('Feed unavailable');
  final rows = jsonDecode(utf8.decode(response.bodyBytes))['data'] as List;
  final jobs = <String, Job>{};
  for (final row in rows.whereType<Map>()) {
    final job = Job.read(row);
    if (job != null) jobs[job.url] = job;
  }
  return jobs.values.toList()..sort((a, b) => b.posted.compareTo(a.posted));
}
