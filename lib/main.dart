import 'package:flutter/material.dart';

void main() => runApp(const L3App());

class L3App extends StatelessWidget {
  const L3App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'L3+', theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
    home: const Marketplace(),
  );
}

enum ShiftStatus { open, applied, assigned, accepted, working, completed, cancelled }

class Shift {
  Shift(this.title, this.location, this.country, this.contact);
  String title, location, country, contact;
  bool verified = false;
  ShiftStatus status = ShiftStatus.open;
  DateTime? start, end;
}

class Marketplace extends StatefulWidget {
  const Marketplace({super.key});
  @override
  State<Marketplace> createState() => _MarketplaceState();
}

class _MarketplaceState extends State<Marketplace> {
  bool employer = false;
  final profiles = <bool, List<String>>{};
  Future<void> editProfile() async {
    final role = employer;
    final old = profiles[role] ?? ['', '', '', ''];
    final fields = List.generate(4, (i) => TextEditingController(text: old[i]));
    final key = GlobalKey<FormState>();
    final result = await showDialog<List<String>>(context: context, builder: (ctx) => AlertDialog(
      title: Text(role ? 'Company profile' : 'Employee profile'),
      content: Form(key: key, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
        children: List.generate(4, (i) => TextFormField(controller: fields[i],
          decoration: InputDecoration(labelText: [role ? 'Company name' : 'Full name', 'City', 'Country', 'Contact number'][i]),
          keyboardType: i == 3 ? TextInputType.phone : TextInputType.text,
          validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
        )),
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (key.currentState!.validate()) Navigator.pop(ctx, fields.map((f) => f.text.trim()).toList());
        }, child: const Text('Save profile'))],
    ));
    await Future<void>.delayed(const Duration(milliseconds: 350));
    for (final f in fields) { f.dispose(); }
    if (mounted && result != null) setState(() => profiles[role] = result);
  }
  final shifts = <Shift>[];
  Future<void> addShift([Shift? existing]) async {
    final initial = existing == null ? ['', '', 'Germany', ''] : [existing.title, existing.location, existing.country, existing.contact];
    final values = List.generate(4, (i) => TextEditingController(text: initial[i]));
    final form = GlobalKey<FormState>();
    final shift = await showDialog<Shift>(context: context, builder: (ctx) => AlertDialog(
      title: Text(existing == null ? 'Post a shift' : 'Edit shift'),
      content: Form(key: form, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
        children: List.generate(4, (i) => TextFormField(controller: values[i],
          decoration: InputDecoration(labelText: ['Job title', 'City / location', 'Country', 'Business contact number'][i]),
          keyboardType: i == 3 ? TextInputType.phone : TextInputType.text,
          validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
        )),
      ))),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(ctx, Shift(values[0].text.trim(), values[1].text.trim(), values[2].text.trim(), values[3].text.trim()));
          }
        }, child: Text(existing == null ? 'Post' : 'Save shift'))],
    ));
    await Future<void>.delayed(const Duration(milliseconds: 350));
    for (final c in values) { c.dispose(); }
    if (mounted && shift != null) setState(() {
      if (existing == null) {
        shifts.add(shift);
      } else {
        existing.title = shift.title;
        existing.location = shift.location;
        existing.country = shift.country;
        existing.contact = shift.contact;
      }
    });
  }
  Widget? action(Shift s) {
    String? label;
    VoidCallback? change;
    if (employer && s.status == ShiftStatus.applied) {
      label = 'Assign'; change = () => s.status = ShiftStatus.assigned;
    } else if (!employer) {
      switch (s.status) {
        case ShiftStatus.open:
          label = 'Apply'; change = () => s.status = ShiftStatus.applied; break;
        case ShiftStatus.assigned:
          label = 'Accept shift'; change = () => s.status = ShiftStatus.accepted; break;
        case ShiftStatus.accepted:
          label = 'Clock in'; change = () { s.start = DateTime.now(); s.status = ShiftStatus.working; }; break;
        case ShiftStatus.working:
          label = 'Clock out'; change = () { s.end = DateTime.now(); s.status = ShiftStatus.completed; }; break;
        default: break;
      }
    }
    final callback = change;
    return label == null || callback == null ? null : FilledButton(onPressed: () => setState(callback), child: Text(label));
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('L3+')),
    floatingActionButton: employer ? FloatingActionButton.extended(onPressed: () => addShift(), icon: const Icon(Icons.add), label: const Text('Post shift')) : null,
    body: SafeArea(child: Column(children: [
      const Padding(padding: EdgeInsets.all(8), child: Text('Local demo • no live accounts or bookings')),
      SegmentedButton<bool>(segments: const [
        ButtonSegment(value: false, label: Text('Employee'), icon: Icon(Icons.person)),
        ButtonSegment(value: true, label: Text('Employer'), icon: Icon(Icons.business)),
      ], selected: {employer}, onSelectionChanged: (v) => setState(() => employer = v.first)),
      ListTile(
        leading: Icon(employer ? Icons.business : Icons.person),
        title: Text(profiles[employer]?[0] ?? 'Create profile'),
        subtitle: Text(profiles[employer] == null ? 'Set up your profile' : profiles[employer]!.skip(1).join(' • ')),
        trailing: const Icon(Icons.edit),
        onTap: editProfile,
      ),
      Expanded(child: shifts.isEmpty ? const Center(child: Text('No shifts yet.')) : ListView.builder(
        padding: const EdgeInsets.all(16), itemCount: shifts.length, itemBuilder: (context, i) {
          final s = shifts[i];
          return Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.title, style: Theme.of(context).textTheme.titleLarge),
              Text('${s.location}, ${s.country}'),
              Text('Contact: ${s.contact}'),
              Text('Status: ${s.status.name}'),
              if (employer && [ShiftStatus.assigned, ShiftStatus.accepted, ShiftStatus.working, ShiftStatus.completed].contains(s.status)) Text('Assigned employee: ${profiles[false]?[0] ?? "Demo employee"}'),
              if (s.start != null) Text('Clock in: ${s.start!.toLocal()}'),
              if (s.end != null) Text('Worked: ${s.end!.difference(s.start!).inMinutes} minutes'),
              if (action(s) != null) action(s)!,
              if (employer && s.status == ShiftStatus.open)
                Wrap(children: [
                  TextButton(onPressed: () => addShift(s), child: const Text('Edit shift')),
                  TextButton(onPressed: () => setState(() => s.status = ShiftStatus.cancelled), child: const Text('Cancel shift')),
                ]),
              if (s.status == ShiftStatus.completed)
                Text(s.verified ? 'Hours verified' : 'Hours awaiting verification'),
              if (employer && s.status == ShiftStatus.completed && !s.verified)
                TextButton(onPressed: () => setState(() => s.verified = true), child: const Text('Verify hours')),
              if ((employer && s.status == ShiftStatus.applied) ||
                  (!employer && s.status == ShiftStatus.assigned))
                TextButton(onPressed: () => setState(() => s.status = ShiftStatus.open),
                  child: Text(employer ? 'Reject application' : 'Decline shift')),
            ],
          )));
        },
      )),
    ])),
  );
}
