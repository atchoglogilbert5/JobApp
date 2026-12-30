import 'package:cloud_firestore/cloud_firestore.dart';

class Job {
  final String id, title, company, location, details;
  final DateTime startsAt;
  Job(this.id, this.title, this.company, this.location, this.details,
      this.startsAt);
  String get schedule {
    final t = startsAt.toLocal();
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${pad(t.day)}.${pad(t.month)} · ${pad(t.hour)}:${pad(t.minute)}';
  }

  bool matches(String query) =>
      query.trim().toLowerCase().split(RegExp(r'\s+')).every(
          (part) => '$title $company $location'.toLowerCase().contains(part));
  static Job? read(String id, Map<String, dynamic> data) {
    final time = data['startsAt'];
    if (data['status'] != 'open' ||
        time is! Timestamp ||
        !time.toDate().isAfter(DateTime.now())) return null;
    String field(String key) =>
        data[key] is String ? (data[key] as String).trim() : '';
    if (['title', 'company', 'location'].any((k) => field(k).isEmpty))
      return null;
    return Job(id, field('title'), field('company'), field('location'),
        field('details'), time.toDate());
  }
}

Future<List<Job>> loadJobs() async {
  final result = await FirebaseFirestore.instance
      .collection('publicQuickShifts')
      .where('status', isEqualTo: 'open')
      .get(const GetOptions(source: Source.server))
      .timeout(const Duration(seconds: 15));
  return result.docs
      .map((d) => Job.read(d.id, d.data()))
      .whereType<Job>()
      .toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
}
