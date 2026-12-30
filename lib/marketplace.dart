import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;

import 'company_store.dart';
import 'shift_store.dart';
import 'application_store.dart';

void main() => runApp(const JobApp());

class JobApp extends StatelessWidget {
  const JobApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'JobApp', theme: ThemeData(colorSchemeSeed: const Color(0xFF176B65), useMaterial3: true, cardTheme: const CardThemeData(elevation: 0, margin: EdgeInsets.only(bottom: 12)), inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder())),
    home: const Marketplace(requireAccount: true),
  );
}

enum ShiftStatus { open, applied, assigned, accepted, working, completed, cancelled }

class Shift {
  Shift(this.title, this.location, this.country, this.contact, {this.hourlyRateCents});
  String title, location, country, contact;
  String? documentId;
  String? schedule;
  bool sample = false;
  final applicants = <String>{};
  String? assigned;

  bool apply(String worker) {
    if (status != ShiftStatus.open && status != ShiftStatus.applied) return false;
    if (!applicants.add(worker)) return false;
    status = ShiftStatus.applied;
    return true;
  }

  bool assign(String worker) {
    if (status != ShiftStatus.applied || assigned != null || !applicants.contains(worker)) return false;
    assigned = worker;
    status = ShiftStatus.assigned;
    return true;
  }

  int? hourlyRateCents;
  int? get grossEstimateCents {
    final rate = hourlyRateCents;
    final from = start;
    final to = end;
    if (rate == null || from == null || to == null || to.isBefore(from)) return null;
    return (rate * to.difference(from).inSeconds / 3600).round();
  }
  bool verified = false;
  final signedBy = <bool>{};
  bool submitted = false;
  bool paymentReview = false;
  bool get signed => signedBy.length == 2;
  bool get upcoming => status == ShiftStatus.assigned || status == ShiftStatus.accepted;
  bool get agreed => [ShiftStatus.accepted,ShiftStatus.working,ShiftStatus.completed].contains(status);
  bool sign(bool company) => agreed && signedBy.add(company);
  final clockSources=<String>[];
  bool clock(DateTime at,{bool company=false}) {
    if (status == ShiftStatus.accepted) {
      start = at;
      status = ShiftStatus.working;
    } else if (status == ShiftStatus.working && !at.isBefore(start!)) {
      end = at;
      status = ShiftStatus.completed;
    } else { return false; }
    clockSources.add(company?'Company':'Worker');
    return true;
  }
  bool submitHours(){
    if (status != ShiftStatus.completed || end == null || submitted) return false;
    submitted = true;
    return true;
  }
  bool agree(){
    if (!submitted || paymentReview) return false;
    verified = paymentReview = true;
    return true;
  }
  ShiftStatus status = ShiftStatus.open;
  DateTime? start, end;
}

int? parseHourlyRate(String value) {
  final normalized = value.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,5}(\.\d{1,2})?$').hasMatch(normalized)) return null;
  final parts = normalized.split('.');
  final cents = int.parse(parts.first) * 100 +
      (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
  return cents > 0 ? cents : null;
}

String euro(int cents) => '€${(cents / 100).toStringAsFixed(2)}';

class Marketplace extends StatefulWidget {
  const Marketplace({super.key, this.companyStore, this.employeeStore, this.shiftStore, this.applicationStore, this.employerOnly = false, this.requireAccount = false});
  final bool employerOnly, requireAccount;
  final ApplicationStore? applicationStore;
  final ShiftStore? shiftStore;
  final EmployeeStore? employeeStore;
  final CompanyStore? companyStore;
  @override
  State<Marketplace> createState() => _MarketplaceState();
}

class _MarketplaceState extends State<Marketplace> {
  late bool employer = widget.employerOnly;
  final profiles = <bool, List<String>>{};
  String? localCompanyId;
  static const firebaseKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const firebaseProject = 'l3pl-marketplace-7c924';
  EmployeeStore? signedInEmployee;
  bool authenticating = false;

  Future<void> authenticateWorker() async {
    if (authenticating) return;
    if (firebaseKey.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Authentication is not configured.')));
      return;
    }
    final email = TextEditingController();
    final password = TextEditingController();
    final register = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Log in or sign up to apply'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Log in')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign up')),
      ],
    ));
    final address = email.text.trim();
    final secret = password.text;
    email.dispose();
    password.dispose();
    if (!mounted || register == null) return;
    setState(() => authenticating = true);
    try {
      final operation = register ? 'signUp' : 'signInWithPassword';
      final response = await http.post(Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:$operation', {'key': firebaseKey}),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': address, 'password': secret, 'returnSecureToken': true}));
      if (response.statusCode != 200) throw StateError('Authentication failed');
      final data = jsonDecode(response.body);
      final token = data['idToken'] as String;
      final uid = data['localId'] as String;
      final store = EmployeeStore(http.Client(), firebaseProject, uid, () async => token);
      if (!mounted) return;
      setState(() { signedInEmployee = store; profiles.remove(false); });
      await loadProfile(false, store);
      if (mounted && profiles[false] == null) await editProfile();
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Login or registration failed. Check your credentials and retry.')));
    } finally {
      if (mounted) setState(() => authenticating = false);
    }
  }


  Future<void> applyAsCompany(Shift shift) async {
    if (profiles[true] == null) {
      await editProfile(lightCompany: true);
      return;
    }
    final applicant = '${profiles[true]!.first} ($localCompanyId)';
    setState(() {
      if (shift.apply(applicant)) {
        notifyRole(true, '${shift.title}: applied as $applicant');
      }
    });
  }
  final shifts = <Shift>[];
  String get worker => profiles[false]?.first ?? widget.applicationStore?.employee ?? 'Demo employee';
  List<Shift> get visibleShifts => employer ? shifts.where((s) => !s.sample).toList() : shifts;
  void sampleShifts() {
    if (shifts.any((s) => s.sample)) return;
    setState(() {
      shifts.addAll([
        Shift('Sample • Café service', 'Bonn', 'Germany', 'Demo', hourlyRateCents: 1500)..sample = true..schedule = '09:00–13:00',
        Shift('Sample • Event setup', 'Essen', 'Germany', 'Demo', hourlyRateCents: 1700)..sample = true..schedule = '14:00–18:00',
      ]);
    });
  }
  final inbox = <bool, List<String>>{false: [], true: []};

  Future<List<String>?> editFields(String title, String submit,
      List<String> labels, List<String> initial,
      {bool profile = false, bool nameOnlyRequired = false}) async {
    final values = List<String>.of(initial);
    while (values.length < labels.length) { values.add(''); }
    final form = GlobalKey<FormState>();
    return showDialog<List<String>>(context: context, builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Form(key: form, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(labels.length, (i) => TextFormField(
          initialValue: values[i],
          onChanged: (v) => values[i] = v,
          decoration: InputDecoration(labelText: labels[i]),
          keyboardType: profile && i == 6 ? TextInputType.emailAddress :
            !profile && i == 4 ? const TextInputType.numberWithOptions(decimal: true) :
            (i == 3 ? TextInputType.phone : TextInputType.text),
          validator: (v) {
            if (nameOnlyRequired && i > 0 && (v ?? '').trim().isEmpty) {
              return null;
            }
            if (profile && i >= 4) {
              final text = v?.trim() ?? '';
              if (text.isEmpty) return null;
              if (i == 6 && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
                return 'Enter a valid contact email';
              }
              return null;
            }
            if (profile && i == 3 && (v?.trim().isNotEmpty ?? false) && (!RegExp(r'^\+?[0-9 ()-]+$').hasMatch(v?.trim() ?? '') ||
                (v ?? '').replaceAll(RegExp(r'\D'), '').length < 3)) {
              return 'Enter a phone number';
            }
            if (!profile && i == 5) return null;
            if (i == 4) {
              return v == null || v.trim().isEmpty || parseHourlyRate(v) != null
                  ? null : 'Enter a positive hourly rate (max 2 decimals)';
            }
            return v == null || v.trim().isEmpty ? 'Required' : null;
          },
        )),
      ))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(ctx, values.map((v) => v.trim()).toList());
          }
        }, child: Text(submit)),
      ],
    ));
  }
  final busy = <bool>{};
  ProfileStore? storeFor(bool role) => role ? widget.companyStore : (widget.employeeStore ?? signedInEmployee);

  @override
  void initState() {
    super.initState();
    for (final role in [true, false]) {
      final store = storeFor(role);
      if (store != null) loadProfile(role, store);
    }
  }

  @override
  void didUpdateWidget(Marketplace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.employeeStore != widget.employeeStore) workerDraft = null;
  }

  Future<void> loadProfile(bool role, ProfileStore store) async {
    if (busy.contains(role)) return;
    setState(() => busy.add(role));
    try {
      final values = await store.load();
      if (mounted && storeFor(role)==store) setState(() {
        if(values==null){profiles.remove(role);}else{profiles[role]=values;}
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(role ? 'Could not load company profile.' : 'Could not load profile.'),
          action: SnackBarAction(label: 'Retry', onPressed: () {
            if (mounted && storeFor(role) == store) {
              loadProfile(role, store);
            }
          }),
        ));
      }
    } finally {
      if (mounted) setState(() => busy.remove(role));
    }
  }

  List<String>? workerDraft;
  Future<void> editProfile({bool lightCompany = false}) async {
    final role = lightCompany || employer;
    if (busy.contains(role)) return;
    final result = await editFields(role ? 'Company profile' : 'Employee profile',
      'Save profile', lightCompany ? ['Company name'] : [role ? 'Company name' : 'Full name', 'City', 'Country', 'Contact number',
        if (role) ...['Street address (optional)', 'Contact person (optional)']
        else ...['Skills (optional)', 'Availability (optional)'],
        'Contact email (optional)'],
      (!role ? workerDraft : null) ?? profiles[role] ?? [],
      profile: true, nameOnlyRequired: role && widget.companyStore == null);
    if (!mounted || result == null) return;
    final store = storeFor(role);
    if (store != null) {
      setState(() => busy.add(role));
      try {
        await store.save(result);
      } catch (_) {
        if (!role && mounted && storeFor(false) == store) workerDraft = result;
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile was not saved.')));
        return;
      } finally {
        if (mounted) setState(() => busy.remove(role));
      }
    }
    if (!role) workerDraft = null;
    if (mounted) setState(() {
      profiles[role] = result;
      if (role && store == null) {
        localCompanyId ??= 'C-${DateTime.now().microsecondsSinceEpoch}';
      }
    });
  }
  bool savingShift = false;
  Future<void> addShift([Shift? existing]) async {
    final result = await editFields(existing == null ? 'Post a shift' : 'Edit shift',
      existing == null ? 'Post' : 'Save shift',
      ['Job title', 'City / location', 'Country', 'Business contact number', 'Gross EUR/hour (optional)', 'Date and time (optional)'],
      existing == null ? ['', '', 'Germany', '', ''] :
        [existing.title, existing.location, existing.country, existing.contact,
          existing.hourlyRateCents == null ? '' : (existing.hourlyRateCents! / 100).toStringAsFixed(2), existing.schedule ?? '']);
    if (!mounted || result == null || savingShift) return;
    final store = widget.shiftStore;
    String? id;
    if (store != null) {
      setState(() => savingShift = true);
      try {
        id = await store.save(result, parseHourlyRate(result[4]), id: existing?.documentId);
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Shift could not be saved.')));
        return;
      } finally {
        if (mounted) setState(() => savingShift = false);
      }
    }
    if (!mounted) return;
    setState(() {
      if (existing == null) {
        shifts.add(Shift(result[0], result[1], result[2], result[3], hourlyRateCents: parseHourlyRate(result[4]))..documentId = id..schedule = result[5]);
      } else {
        existing.schedule = result[5];
        existing.title = result[0];
        existing.location = result[1];
        existing.country = result[2];
        existing.contact = result[3];
        existing.hourlyRateCents = parseHourlyRate(result[4]);
      }
    });
  }
  void notifyRole(bool role, String message) => inbox[role]!.insert(0, message);
  void showInbox() {
    final messages = inbox[employer]!;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Notifications'),
      content: messages.isEmpty ? const Text('No notifications yet.') :
        SizedBox(width: 350, child: ListView(shrinkWrap: true,
          children: messages.map((m) => ListTile(title: Text(m))).toList())),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  void showHistory() {
    final completed = shifts.where((s) => s.status == ShiftStatus.completed).toList();
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Work history'),
      content: completed.isEmpty ? const Text('No completed shifts yet.') :
        SizedBox(width: 350, child: ListView(shrinkWrap: true,
          children: completed.map((s) => ListTile(
            title: Text(s.title),
            subtitle: Text('${s.end!.difference(s.start!).inMinutes} minutes • ${s.verified ? 'Hours verified' : 'Awaiting verification'}'),
          )).toList())),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  void showEarnings() {
    final completed = shifts.where((s) => s.status == ShiftStatus.completed).toList();
    final known = completed.where((s) => s.grossEstimateCents != null);
    final verified = known.where((s) => s.verified).fold<int>(0, (total, s) => total + s.grossEstimateCents!);
    final pending = known.where((s) => !s.verified).fold<int>(0, (total, s) => total + s.grossEstimateCents!);
    final missing = completed.length - known.length;
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Earnings'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Verified gross estimate: ${euro(verified)}'),
        Text('Pending verification: ${euro(pending)}'),
        if (missing > 0) Text('Shifts without a rate: $missing'),
        const Text('Demo estimates only; no payments have been made.'),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
    ));
  }
  final applying = <Shift>{};

  Future<void> submitApplication(Shift s) async {
    final store = widget.applicationStore;
    final source = widget.shiftStore;
    final id = s.documentId;
    if (store == null || source == null || id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This shift is not available online.')));
      return;
    }
    if (profiles[false] == null || busy.contains(false)) return;
    if (widget.employeeStore == null || widget.employeeStore!.uid != store.employee || widget.employeeStore!.project != source.project) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sign in with your worker profile before applying.')));
      return;
    }
    if (applying.contains(s) || (s.status != ShiftStatus.open && s.status != ShiftStatus.applied)) return;
    setState(() => applying.add(s));
    try {
      await store.apply(source.project, source.owner, id);
      if (!mounted || (s.status != ShiftStatus.open && s.status != ShiftStatus.applied)) return;
      setState(() {
        s.apply(worker);
        notifyRole(true, '${s.title}: applied');
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not confirm your application.')));
    } finally {
      if (mounted) setState(() => applying.remove(s));
    }
  }

  void myShifts(){
    bool signedOnly=false;
    showDialog<void>(context:context,builder:(ctx)=>StatefulBuilder(builder:(context,refresh){
      final mine=shifts.where((s)=>s.assigned==worker && (signedOnly?s.signed:s.upcoming));
      return AlertDialog(
        title:Wrap(children:[for(final option in [false,true])
          ChoiceChip(label:Text(option?'Signed':'Upcoming'),selected:signedOnly==option,onSelected:(_)=>refresh(()=>signedOnly=option))]),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
          if(mine.isEmpty)const Text('No matching shifts.'),
          for(final s in mine) ListTile(title:Text(s.title),subtitle:Text('${s.schedule??"Schedule pending"} • ${s.signedBy.length}/2 signed')),
        ])),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))]);
    }));
  }

  Widget agreement(Shift s)=>ExpansionTile(
    tilePadding:EdgeInsets.zero,
    title:const Text('Shift agreement'),
    subtitle:Text('Worker: ${s.signedBy.contains(false)?"signed":"pending"} • Company: ${s.signedBy.contains(true)?"signed":"pending"}'),
    children:[
      Text('${s.assigned} • ${s.title} • ${s.location} • ${s.schedule??"Schedule to confirm"}'),
      Text(s.hourlyRateCents==null?'Rate to confirm':'${euro(s.hourlyRateCents!)}/hour gross'),
      const Text('Demo acknowledgement only'),
      if(!s.signedBy.contains(employer))TextButton(onPressed:()=>setState((){if(s.sign(employer))notifyRole(!employer,'${s.title}: agreement signed');}),child:Text(employer?'Sign as company':'Sign as worker')),
    ]);
  final loadingApplicants = <Shift>{};
  Future<void> showOnlineApplicants(Shift s) async {
    if (!loadingApplicants.add(s)) return;
    setState(() {});
    final store = widget.shiftStore!;
    try {
      final names = await store.applicants(s.documentId!);
      if (!mounted) return;
      final selected = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Applicants'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (names.isEmpty) const Text('No applicants yet.'),
          for (final entry in names.entries) ListTile(title: Text(entry.value),
            trailing: TextButton(onPressed: () => Navigator.pop(ctx, entry.key), child: const Text('Assign')))
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ));
      if (selected == null || !mounted) return;
      await store.assignApplicant(s.documentId!, selected);
      if (mounted) setState(() {
        s.assigned = names[selected];
        s.status = ShiftStatus.assigned;
        notifyRole(false, '${s.title}: assigned');
      });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not load or assign applicants. Refresh and retry.')));
    } finally {
      if (mounted) setState(() => loadingApplicants.remove(s));
    }
  }

  Widget? action(Shift s) {
    if (employer && widget.shiftStore != null && s.documentId != null &&
        (s.status == ShiftStatus.open || s.status == ShiftStatus.applied)) {
      return FilledButton(onPressed: loadingApplicants.contains(s) ? null : () => showOnlineApplicants(s),
          child: const Text('View applicants'));
    }
    String? label;
    VoidCallback? change;
    if (employer && (s.status == ShiftStatus.accepted || s.status==ShiftStatus.working)) {
      return FilledButton(onPressed:()=>setState((){if(s.clock(DateTime.now(),company:true))notifyRole(false,'${s.title}: ${s.status.name}');}),
        child:Text(s.status==ShiftStatus.accepted?'Clock worker in':'Clock worker out'));
    }
    if (employer && s.status == ShiftStatus.applied) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Applicants (${s.applicants.length})'),
        for (final name in s.applicants) Column(
          crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,style:const TextStyle(fontWeight:FontWeight.bold)),
          Wrap(children:[
            FilledButton(onPressed: () => setState(() {
              if (s.assign(name)) notifyRole(false, '${s.title}: assigned');
            }), child: const Text('Assign')),
            TextButton(onPressed:()=>setState((){
              s.applicants.remove(name);
              if(s.applicants.isEmpty)s.status=ShiftStatus.open;
              notifyRole(false,'${s.title}: application rejected');
            }),child:const Text('Reject application')),
          ]),
        ]),
      ]);
    } else if (!employer) {
      if (s.assigned != null && s.assigned != worker) return null;
      switch (s.status) {
        case ShiftStatus.applied:
          if (s.applicants.contains(worker)) return null;
          continue open;
        open:
        case ShiftStatus.open:
          if (widget.requireAccount && signedInEmployee == null && widget.employeeStore == null) {
            return FilledButton(onPressed: authenticating ? null : authenticateWorker, child: const Text('Apply'));
          }
          if (profiles[false] == null) {
            return FilledButton(onPressed:busy.contains(false)?null:editProfile,child:const Text('Apply'));
          }
          if (widget.applicationStore != null) {
            return FilledButton(
              onPressed: applying.contains(s) ? null : () => submitApplication(s),
              child: Text(applying.contains(s) ? 'Applying…' : 'Apply'),
            );
          }
          if (widget.requireAccount && !s.sample) {
            return FilledButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This shift is not connected to online applications.'))), child: const Text('Apply'));
          }
          label = 'Apply'; change = () => s.apply(worker); break;
        case ShiftStatus.assigned:
          label = 'Accept shift'; change = () => s.status = ShiftStatus.accepted; break;
        case ShiftStatus.accepted:
          label = 'Clock in'; change = () { s.clock(DateTime.now()); }; break;
        case ShiftStatus.working:
          label = 'Clock out'; change = () { s.clock(DateTime.now()); }; break;
        default: break;
      }
    }
    final callback = change;
    return label == null || callback == null ? null : FilledButton(onPressed: () => setState(() {
      callback();
      notifyRole(!employer, '${s.title}: ${s.status.name}');
    }), child: Text(label));
  }
  String shiftQuery = '';
  ShiftStatus? statusFilter;
  int minimumRate = 0;
  bool scheduledOnly = false;
  bool highestPayFirst = false;

  Future<void> showShiftFilters() async {
    await showDialog<void>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('Shift filters'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Minimum gross pay: €$minimumRate / hour'),
        Slider(value: minimumRate.toDouble(), min: 0, max: 30, divisions: 30, onChanged: (v) {setState(() => minimumRate = v.round()); refresh(() {});}),
        SwitchListTile(title: const Text('Scheduled shifts only'), value: scheduledOnly, onChanged: (v) {setState(() => scheduledOnly = v); refresh(() {});}),
        SwitchListTile(title: const Text('Highest pay first'), value: highestPayFirst, onChanged: (v) {setState(() => highestPayFirst = v); refresh(() {});}),
      ]),
      actions: [TextButton(onPressed: () {setState(() {minimumRate = 0; scheduledOnly = false; highestPayFirst = false; statusFilter = null;}); refresh(() {});}, child: const Text('Reset')), FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done'))],
    )));
  }
  @override
  Widget build(BuildContext context) {
    final shown = visibleShifts.where((s) => (minimumRate == 0 || (s.hourlyRateCents ?? 0) >= minimumRate * 100) && (!scheduledOnly || (s.schedule?.trim().isNotEmpty ?? false)) && (statusFilter == null || s.status == statusFilter) && '${s.title} ${s.location} ${s.country} ${s.schedule ?? ""}'.toLowerCase().contains(shiftQuery.toLowerCase())).toList();
    if (highestPayFirst) shown.sort((a,b) => (b.hourlyRateCents ?? 0).compareTo(a.hourlyRateCents ?? 0));
    return Scaffold(
    appBar: AppBar(title: Text(widget.employerOnly ? 'OtherApp' : 'JobApp'), actions: [
      if (!employer) IconButton(tooltip:'My shifts',onPressed:myShifts,icon:const Icon(Icons.event_available)),
      if (!employer) IconButton(tooltip: 'Earnings', onPressed: showEarnings, icon: const Icon(Icons.payments_outlined)),
      if (!employer) IconButton(tooltip: 'Work history', onPressed: showHistory, icon: const Icon(Icons.history)),
      IconButton(tooltip: 'Notifications', onPressed: showInbox, icon: const Icon(Icons.notifications_outlined)),
    ]),
    floatingActionButton: employer ? FloatingActionButton.extended(onPressed: savingShift ? null : () => addShift(), icon: const Icon(Icons.add), label: const Text('Post shift')) : null,
    body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 840), child: Column(children: [
      const Padding(padding: EdgeInsets.all(8), child: Text('Local demo • no live accounts or bookings')),
      if (!widget.employerOnly) SegmentedButton<bool>(segments: const [
        ButtonSegment(value: false, label: Text('Employee'), icon: Icon(Icons.person)),
        ButtonSegment(value: true, label: Text('Employer'), icon: Icon(Icons.business)),
      ], selected: {employer}, onSelectionChanged: (v) => setState(() { employer = v.first; statusFilter = null; minimumRate = 0; scheduledOnly = false; highestPayFirst = false; })),
      Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: Align(alignment: Alignment.centerLeft, child: Text(employer ? 'Employer dashboard' : 'Find work', style: Theme.of(context).textTheme.titleLarge))),
      ListTile(
        leading: Icon(employer ? Icons.business : Icons.person),
        title: Text(busy.contains(employer) ? 'Updating profile…' : profiles[employer]?[0] ?? 'Create profile'),
        subtitle: Text(profiles[employer] == null ? 'Set up your profile' : profiles[employer]!.skip(1).where((v) => v.isNotEmpty).join(' • ')),
        trailing: storeFor(employer)==null ? const Icon(Icons.edit) : IconButton(
          tooltip:'Refresh profile',icon:const Icon(Icons.refresh),
          onPressed:busy.contains(employer)?null:()=>loadProfile(employer,storeFor(employer)!)),

        onTap: editProfile,
      ),
      if (localCompanyId != null && (employer || shifts.any((s) => s.sample)))
        Text('Company ID: $localCompanyId'),
      if (employer) Text('My shifts (${shown.length})')
      else if (widget.shiftStore == null && !shifts.any((s) => s.sample))
        TextButton(onPressed: sampleShifts, child: const Text('Load sample shifts')),
      if (visibleShifts.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8), child: Row(children: [
        Expanded(child: TextField(key: const Key('shift-search'), onChanged: (v) => setState(() => shiftQuery = v),
          decoration: const InputDecoration(hintText: 'Search shifts', prefixIcon: Icon(Icons.search), isDense: true))),
        const SizedBox(width: 8),
        IconButton(tooltip: 'Advanced filters', onPressed: showShiftFilters, icon: const Icon(Icons.tune)),
        PopupMenuButton<ShiftStatus>(tooltip: 'Filter status', icon: const Icon(Icons.filter_list),
          onSelected: (v) => setState(() => statusFilter = v),
          itemBuilder: (_) => [for (final status in ShiftStatus.values) PopupMenuItem(value: status, child: Text(status.name))]),
        if (statusFilter != null) IconButton(tooltip: 'Clear status filter', onPressed: () => setState(() => statusFilter = null), icon: const Icon(Icons.close)),
      ])),
      Expanded(child: shown.isEmpty ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.event_busy_outlined, size: 40), const SizedBox(height: 8), Text(visibleShifts.isEmpty ? 'No shifts yet.' : 'No matching shifts.'), if (visibleShifts.isEmpty) Text(employer ? 'Post a shift to get started.' : 'Available shifts will appear here.')])) : ListView.builder(
        padding: const EdgeInsets.all(16), itemCount: shown.length, itemBuilder: (context, i) {
          final s = shown[i];
          final shiftAction = action(s);
          return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.title, style: Theme.of(context).textTheme.titleLarge),
              Text('${s.location}, ${s.country}'),
              if (s.schedule?.isNotEmpty ?? false) Text(s.schedule!),
              if (!s.sample) Text('Contact: ${s.contact}'),
              if (s.hourlyRateCents != null) Text('Gross rate: ${euro(s.hourlyRateCents!)} / hour'),
              Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Chip(avatar: Icon(s.status == ShiftStatus.open ? Icons.circle_outlined : Icons.check_circle_outline, size: 16), label: Text('Status: ${s.status.name}'))),
              if (s.status == ShiftStatus.completed)
                Text(s.verified ? 'Hours verified' : 'Hours awaiting verification'),
              if (employer && s.status == ShiftStatus.completed && !s.verified)
                TextButton(onPressed: () => setState(() {
                  s.verified = true;
                  notifyRole(false, '${s.title}: hours verified');
                }), child: const Text('Verify hours')),
              if (employer && [ShiftStatus.assigned, ShiftStatus.accepted, ShiftStatus.working, ShiftStatus.completed].contains(s.status)) ...[
                Text('Assigned employee: ${s.assigned ?? worker}'),
                if (profiles[false] != null && s.assigned == worker)
                  Text('Employee contact: ${profiles[false]![3]}')
                else
                  const Text('Employee contact not provided'),
              ],
              if (s.start != null) Text('Clock in: ${s.start!.toLocal()}'),
              if (s.end != null) Text('Worked: ${s.end!.difference(s.start!).inMinutes} minutes'),
              if (shiftAction != null) shiftAction,
              if (!employer && s.sample && widget.companyStore == null &&
                  s.status == ShiftStatus.open)
                TextButton(
                  onPressed: () => applyAsCompany(s),
                  child: const Text('Apply as company'),
                ),
              if (employer && s.status == ShiftStatus.open)
                Wrap(children: [
                  TextButton(onPressed: savingShift ? null : () => addShift(s), child: const Text('Edit shift')),
                  TextButton(onPressed: () => setState(() {
                    s.status = ShiftStatus.cancelled;
                    notifyRole(false, '${s.title}: cancelled');
                  }), child: const Text('Cancel shift')),
                ]),
              if (s.agreed && (employer || s.assigned==worker)) agreement(s),
              if(s.status==ShiftStatus.completed && !employer && s.assigned==worker && !s.submitted)
                TextButton(onPressed:()=>setState((){if(s.submitHours())notifyRole(true,'${s.title}: hours submitted');}),child:const Text('Submit hours')),
              if(s.end!=null && (employer || s.assigned==worker))Text('${s.submitted?"Hours submitted":"Time worked"} • ${s.end!.difference(s.start!)} • ${s.clockSources.join(" → ")}'),
              if(employer && s.submitted && !s.paymentReview)
                FilledButton(onPressed:()=>setState((){if(s.agree())notifyRole(false,'${s.title}: hours agreed');}),child:const Text('Agree and pay')),
              if(s.paymentReview)Text('Payment review • ${s.grossEstimateCents==null?"Rate needed":euro(s.grossEstimateCents!)} • No money sent'),

              if (!employer && s.status == ShiftStatus.assigned && s.assigned == worker)
                TextButton(onPressed: () => setState(() {
                  s.applicants.remove(s.assigned);
                  s.assigned = null;
                  s.status = s.applicants.isEmpty ? ShiftStatus.open : ShiftStatus.applied;
                  notifyRole(true, '${s.title}: shift declined');
                }), child: const Text('Decline shift')),
            ],
          )));
        },
      )),
    ])))),
  );
  }
}
