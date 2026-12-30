import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'jobs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  FirebaseAuth? auth;
  try {
    await Firebase.initializeApp(
        options: const FirebaseOptions(
            apiKey: String.fromEnvironment('FB_KEY'),
            appId: String.fromEnvironment('FB_APP'),
            messagingSenderId: '1067705764179',
            projectId: 'l3pl-marketplace-7c924'));
    auth = FirebaseAuth.instance;
  } catch (_) {}
  runApp(JobApp(prefs: prefs, auth: auth));
}

class JobApp extends StatefulWidget {
  const JobApp(
      {super.key, required this.prefs, this.auth, this.fetch = loadJobs});
  final SharedPreferences prefs;
  final FirebaseAuth? auth;
  final Future<List<Job>> Function() fetch;
  @override
  State<JobApp> createState() => _App();
}

class _App extends State<JobApp> {
  late bool? dark = widget.prefs.getBool('night');
  ThemeData theme(Brightness b) {
    final night = b == Brightness.dark;
    final colors =
        ColorScheme.fromSeed(seedColor: const Color(0xff1456ea), brightness: b)
            .copyWith(
                primary: Color(night ? 0xffa4c7ff : 0xff124fd4),
                surfaceContainer: night ? Colors.black : null,
                surfaceContainerLow: night ? Colors.black : null,
                surfaceContainerHigh: night ? Colors.black : null,
                surfaceContainerHighest: night ? Colors.black : null,
                surfaceTint: night ? Colors.transparent : null,
                surface: Color(night ? 0xff000000 : 0xffffffff));
    return ThemeData(
        colorScheme: colors,
        scaffoldBackgroundColor: Color(night ? 0xff000000 : 0xfff1f5fc),
        inputDecorationTheme: const InputDecorationTheme(
            border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(16)))));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'JobApp',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: dark == null
          ? ThemeMode.system
          : dark!
              ? ThemeMode.dark
              : ThemeMode.light,
      home: Feed(widget.auth, widget.fetch, (value) {
        setState(() => dark = value);
        widget.prefs.setBool('night', value);
      }));
}

class Feed extends StatefulWidget {
  const Feed(this.auth, this.fetch, this.toggle, {super.key});
  final FirebaseAuth? auth;
  final Future<List<Job>> Function() fetch;
  final ValueChanged<bool> toggle;
  @override
  State<Feed> createState() => _Feed();
}

class _Feed extends State<Feed> {
  StreamSubscription<User?>? session;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? bookmarks;
  User? user;
  final search = TextEditingController();
  List<Job> shifts = [];
  Set<String> saved = {};
  bool loading = false, failed = false, syncError = false;
  int tab = 0;
  CollectionReference<Map<String, dynamic>> get collection =>
      FirebaseFirestore.instance
          .collection('workers')
          .doc(user!.uid)
          .collection('savedShifts');
  @override
  void initState() {
    super.initState();
    refresh();
    user = widget.auth?.currentUser;
    session = widget.auth?.authStateChanges().listen((u) {
      bookmarks?.cancel();
      setState(() {
        user = u;
        saved = {};
        syncError = false;
      });
      if (u != null) {
        FirebaseFirestore.instance.collection('users').doc(u.uid).set({
          'displayName': u.displayName ?? '',
          'updatedAt': FieldValue.serverTimestamp()
        }, SetOptions(merge: true)).catchError((Object e) {
          if (mounted)
            ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Profile could not sync.')));
        });
      }
      if (u != null)
        bookmarks = collection.snapshots().listen((s) {
          if (mounted && user?.uid == u.uid)
            setState(() => saved = s.docs.map((d) => d.id).toSet());
        }, onError: (_) {
          if (mounted) setState(() => syncError = true);
        });
    });
  }

  @override
  void dispose() {
    search.dispose();
    session?.cancel();
    bookmarks?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (loading) return;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final result = await widget.fetch();
      if (mounted) setState(() => shifts = result);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void login() =>
      showDialog(context: context, builder: (_) => Login(widget.auth));
  bool accepting = false;
  Future<void> accept(Job j) async {
    if (user == null) {
      login();
      return;
    }
    if (accepting) return;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
                title: const Text('Confirm shift'),
                content: Text(
                    '${j.title} at ${j.company}\n${j.schedule} · ${j.location}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Confirm'))
                ]));
    if (confirmed != true || !mounted || user == null || accepting) return;
    setState(() => accepting = true);
    try {
      final db = FirebaseFirestore.instance;
      final ref = db.collection('publicQuickShifts').doc(j.id);
      final target = db
          .collection('users')
          .doc(user!.uid)
          .collection('schedule')
          .doc(j.id);
      await db.runTransaction((tx) async {
        final data = (await tx.get(ref)).data();
        final current = data == null ? null : Job.read(j.id, data);
        if (current == null ||
            current.startsAt != j.startsAt ||
            current.title != j.title ||
            current.company != j.company ||
            current.location != j.location ||
            current.details != j.details) throw StateError('Shift changed');
        tx.set(target, data!);
        tx.update(ref, {'status': 'filled'});
      });
      if (mounted)
        setState(() {
          tab = 1;
          search.clear();
          shifts.removeWhere((s) => s.id == j.id);
        });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Shift could not be confirmed. Refresh and check availability.')));
    } finally {
      if (mounted) setState(() => accepting = false);
    }
  }

  Widget schedule() {
    if (user == null)
      return const Center(child: Text('Log in to view your schedule.'));
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        key: ValueKey(user!.uid),
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(user!.uid)
            .collection('schedule')
            .where('startsAt', isGreaterThan: Timestamp.now())
            .orderBy('startsAt')
            .snapshots(),
        builder: (_, s) {
          if (s.hasError)
            return const Center(child: Text('Unable to load your schedule.'));
          if (!s.hasData)
            return const Center(child: CircularProgressIndicator());
          final upcoming = s.data!.docs
              .map((d) => Job.read(d.id, d.data()))
              .whereType<Job>();
          return ListView(padding: const EdgeInsets.all(20), children: [
            Text('Upcoming shifts',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 24),
            if (upcoming.isEmpty) const Text('No upcoming shifts.'),
            for (final j in upcoming)
              ListTile(
                  leading: const Icon(Icons.event_available),
                  title: Text(j.title),
                  subtitle: Text('${j.company} · ${j.location}\n${j.schedule}'),
                  onTap: () => details(j))
          ]);
        });
  }

  Widget profile() => ListView(padding: const EdgeInsets.all(20), children: [
        Text('Your profile', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 20),
        if (user == null)
          const Text('Log in to manage your profile and saved shifts.')
        else ...[
          ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(user!.displayName ?? 'Worker'),
              subtitle: Text(user!.email ?? '')),
          ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Log out'),
              onTap: () async {
                await widget.auth!.signOut();
                if (mounted) setState(() => tab = 0);
              }),
          const Divider(),
          Text('Saved shifts', style: Theme.of(context).textTheme.titleLarge),
          if (!shifts.any((j) => saved.contains(j.id)))
            const Text('No saved shifts available.'),
          for (final j in shifts.where((j) => saved.contains(j.id)))
            ListTile(
                title: Text(j.title),
                subtitle: Text(j.schedule),
                onTap: () => details(j),
                trailing: IconButton(
                    onPressed: () => save(j, true),
                    icon: const Icon(Icons.bookmark)))
        ]
      ]);

  Future<void> save(Job job, bool marked) async {
    if (user == null) {
      login();
      return;
    }
    try {
      final doc = collection.doc(job.id);
      if (marked) {
        await doc.delete();
      } else {
        await doc.set({'savedAt': FieldValue.serverTimestamp()});
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Could not update saved shifts. Try again.')));
    }
  }

  void details(Job j) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
          child: FractionallySizedBox(
              heightFactor: .84,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 14),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                            child: ListView(children: [
                          Text(j.company,
                              style: TextStyle(
                                  color: Theme.of(ctx).colorScheme.primary,
                                  fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          Text(j.title,
                              style: Theme.of(ctx)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 12),
                          Text([j.location, j.schedule].join('  ·  ')),
                          const Divider(height: 36),
                          SelectableText(j.details,
                              style: const TextStyle(height: 1.55)),
                          const SizedBox(height: 18)
                        ])),
                        if (tab != 1)
                          FilledButton.icon(
                              onPressed: accepting
                                  ? null
                                  : () {
                                      Navigator.pop(ctx);
                                      accept(j);
                                    },
                              icon: const Icon(Icons.event_available),
                              label: const Text('Accept shift'))
                      ])))));
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final night = c.brightness == Brightness.dark;
    final list = shifts
        .where(
            (j) => j.startsAt.isAfter(DateTime.now()) && j.matches(search.text))
        .toList();
    return Scaffold(
        bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) {
              setState(() {
                tab = i;
                search.clear();
              });
            },
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.search), label: 'Available Shifts'),
              NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  label: 'My Schedule'),
              NavigationDestination(
                  icon: Icon(Icons.person_outline), label: 'Profile')
            ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(18, 6, 8, 6),
                          child: Row(children: [
                            const Spacer(),
                            IconButton(
                                tooltip: night ? 'Light mode' : 'Dark mode',
                                onPressed: () => widget.toggle(!night),
                                icon: Icon(night
                                    ? Icons.light_mode_outlined
                                    : Icons.dark_mode_outlined)),
                            if (user == null)
                              TextButton.icon(
                                  onPressed: login,
                                  icon: Icon(Icons.error_outline,
                                      color: c.error, size: 19),
                                  label: const Text('Log in'))
                          ])),
                      Expanded(
                          child: tab == 2
                              ? profile()
                              : tab == 1
                                  ? schedule()
                                  : RefreshIndicator(
                                      onRefresh: refresh,
                                      child: ListView.builder(
                                          key: ValueKey(tab),
                                          physics:
                                              const AlwaysScrollableScrollPhysics(),
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 16),
                                          itemCount: list.length + 1,
                                          itemBuilder: (_, i) {
                                            if (i == 0)
                                              return Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment
                                                          .stretch,
                                                  children: [
                                                    Container(
                                                        padding:
                                                            const EdgeInsets.all(
                                                                18),
                                                        decoration: BoxDecoration(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        24),
                                                            gradient: night
                                                                ? null
                                                                : const LinearGradient(
                                                                    colors: [
                                                                        Color(
                                                                            0xff103db5),
                                                                        Color(
                                                                            0xff1974ed)
                                                                      ],
                                                                    end: Alignment
                                                                        .bottomRight)),
                                                        child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Text(
                                                                  'Quick Shifts',
                                                                  style: const TextStyle(
                                                                      color: Colors
                                                                          .white,
                                                                      fontSize:
                                                                          26,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w800,
                                                                      letterSpacing:
                                                                          -.8)),
                                                              const SizedBox(
                                                                  height: 14),
                                                              TextField(
                                                                  controller:
                                                                      search,
                                                                  onChanged: (_) =>
                                                                      setState(
                                                                          () {}),
                                                                  decoration: InputDecoration(
                                                                      hintText:
                                                                          'Shift title, company or city',
                                                                      filled:
                                                                          true,
                                                                      fillColor: c
                                                                          .surface,
                                                                      prefixIcon:
                                                                          const Icon(Icons
                                                                              .search),
                                                                      enabledBorder: OutlineInputBorder(
                                                                          borderSide: night
                                                                              ? BorderSide(
                                                                                  color: c
                                                                                      .outlineVariant)
                                                                              : BorderSide
                                                                                  .none,
                                                                          borderRadius: BorderRadius.circular(
                                                                              14)),
                                                                      suffixIcon: search
                                                                              .text
                                                                              .isEmpty
                                                                          ? null
                                                                          : IconButton(
                                                                              icon: const Icon(Icons.close),
                                                                              onPressed: () => setState(search.clear))))
                                                            ])),
                                                    if (list.isNotEmpty)
                                                      Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  vertical: 16),
                                                          child: Text(
                                                              '${list.length} upcoming',
                                                              style: TextStyle(
                                                                  color: c
                                                                      .onSurfaceVariant))),
                                                    if (syncError)
                                                      const Text(
                                                          'Saved shifts could not sync.'),
                                                    if (loading)
                                                      const LinearProgressIndicator(),
                                                    if (failed)
                                                      TextButton(
                                                          onPressed: refresh,
                                                          child: const Text(
                                                              'Could not refresh shifts. Retry')),
                                                    if (list.isEmpty &&
                                                        !loading &&
                                                        !failed)
                                                      Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                                  horizontal:
                                                                      24,
                                                                  vertical: 48),
                                                          child:
                                                              Column(children: [
                                                            Icon(
                                                                tab == 0
                                                                    ? Icons
                                                                        .event_available_outlined
                                                                    : Icons
                                                                        .bookmark_border_rounded,
                                                                size: 54,
                                                                color:
                                                                    c.primary),
                                                            const SizedBox(
                                                                height: 18),
                                                            Text(
                                                                search.text
                                                                        .trim()
                                                                        .isNotEmpty
                                                                    ? 'No matching shifts'
                                                                    : tab == 1
                                                                        ? 'No saved shifts'
                                                                        : 'No shifts yet',
                                                                textAlign:
                                                                    TextAlign
                                                                        .center,
                                                                style: Theme.of(
                                                                        context)
                                                                    .textTheme
                                                                    .titleLarge
                                                                    ?.copyWith(
                                                                        fontWeight:
                                                                            FontWeight.bold)),
                                                            const SizedBox(
                                                                height: 8),
                                                            Text(
                                                                search.text
                                                                        .trim()
                                                                        .isNotEmpty
                                                                    ? 'Try a different city or shift title.'
                                                                    : tab == 1
                                                                        ? 'Bookmark an open shift to see it here.'
                                                                        : 'New Quick Shifts will appear here as soon as they’re posted.',
                                                                textAlign:
                                                                    TextAlign
                                                                        .center,
                                                                style: TextStyle(
                                                                    color: c
                                                                        .onSurfaceVariant,
                                                                    height:
                                                                        1.5)),
                                                            if (tab == 0 &&
                                                                search.text
                                                                    .isEmpty)
                                                              TextButton.icon(
                                                                  onPressed:
                                                                      refresh,
                                                                  icon: const Icon(
                                                                      Icons
                                                                          .refresh),
                                                                  label: const Text(
                                                                      'Refresh'))
                                                          ]))
                                                  ]);
                                            final j = list[i - 1];
                                            final marked = saved.contains(j.id);
                                            return Card(
                                                color: c.surface,
                                                elevation: 0,
                                                margin: const EdgeInsets.only(
                                                    bottom: 12),
                                                clipBehavior: Clip.antiAlias,
                                                shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            20),
                                                    side: BorderSide(
                                                        color: c.outlineVariant
                                                            .withValues(
                                                                alpha: .5))),
                                                child: InkWell(
                                                    onTap: () => details(j),
                                                    child: Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .fromLTRB(
                                                                16, 12, 12, 16),
                                                        child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Row(children: [
                                                                CircleAvatar(
                                                                    radius: 18,
                                                                    backgroundColor: c
                                                                        .primaryContainer,
                                                                    child: Text(
                                                                        j
                                                                            .company
                                                                            .characters
                                                                            .first
                                                                            .toUpperCase(),
                                                                        style: TextStyle(
                                                                            color:
                                                                                c.onPrimaryContainer,
                                                                            fontWeight: FontWeight.bold))),
                                                                const SizedBox(
                                                                    width: 10),
                                                                Expanded(
                                                                    child: Text(
                                                                        j
                                                                            .company,
                                                                        maxLines:
                                                                            2,
                                                                        overflow:
                                                                            TextOverflow
                                                                                .ellipsis,
                                                                        style: TextStyle(
                                                                            color:
                                                                                c.onSurfaceVariant,
                                                                            fontWeight: FontWeight.w600))),
                                                                IconButton(
                                                                    tooltip: marked
                                                                        ? 'Remove bookmark'
                                                                        : 'Save shift',
                                                                    onPressed:
                                                                        () => save(
                                                                            j,
                                                                            marked),
                                                                    icon: Icon(
                                                                        marked
                                                                            ? Icons
                                                                                .bookmark
                                                                            : Icons
                                                                                .bookmark_outline,
                                                                        color: c
                                                                            .primary))
                                                              ]),
                                                              const SizedBox(
                                                                  height: 6),
                                                              Text(j.title,
                                                                  style: const TextStyle(
                                                                      fontSize:
                                                                          18,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w800,
                                                                      height:
                                                                          1.25)),
                                                              const SizedBox(
                                                                  height: 14),
                                                              Row(children: [
                                                                Icon(
                                                                    Icons
                                                                        .place_outlined,
                                                                    size: 17,
                                                                    color: c
                                                                        .primary),
                                                                const SizedBox(
                                                                    width: 4),
                                                                Expanded(
                                                                    child: Text(
                                                                        j
                                                                            .location,
                                                                        style: TextStyle(
                                                                            color:
                                                                                c.onSurfaceVariant))),
                                                                Text(j.schedule,
                                                                    style: TextStyle(
                                                                        color: c
                                                                            .primary,
                                                                        fontSize:
                                                                            12,
                                                                        fontWeight:
                                                                            FontWeight.w600))
                                                              ])
                                                            ]))));
                                          })))
                    ])))));
  }
}

class Login extends StatefulWidget {
  const Login(this.auth, {super.key});
  final FirebaseAuth? auth;
  @override
  State<Login> createState() => _Login();
}

class _Login extends State<Login> {
  static Future<void>? init;
  static const googleId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  bool emailMode = false, register = false;
  final email = TextEditingController(), password = TextEditingController();
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> emailLogin() async {
    if (busy) return;
    final address = email.text.trim(), secret = password.text;
    if (!address.contains('@') || secret.length < 6) {
      setState(() =>
          message = 'Enter an email and a password of at least 6 characters.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      if (register) {
        await widget.auth!
            .createUserWithEmailAndPassword(email: address, password: secret);
      } else {
        await widget.auth!
            .signInWithEmailAndPassword(email: address, password: secret);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          message = e is FirebaseAuthException
              ? e.message
              : 'Unable to connect. Please try again.';
        });
    }
  }

  bool busy = false;
  String? message;
  Future<void> signIn() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final auth = widget.auth!;
      if (kIsWeb) {
        await auth.signInWithPopup(GoogleAuthProvider());
      } else {
        final google = GoogleSignIn.instance;
        await (init ??= google.initialize(serverClientId: googleId));
        final account = await google.authenticate();
        await auth.signInWithCredential(GoogleAuthProvider.credential(
            idToken: account.authentication.idToken));
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          if (e is! GoogleSignInException ||
              e.code != GoogleSignInExceptionCode.canceled)
            message = 'Google sign-in is unavailable. Please try again.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          scrollable: true,
          title: Text(register ? 'Create account' : 'Log in',
              textAlign: TextAlign.center),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Access your schedule and accept shifts.',
                textAlign: TextAlign.center),
            const SizedBox(height: 20),
            if (emailMode) ...[
              TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Email')),
              const SizedBox(height: 12),
              TextField(
                  controller: password,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  onSubmitted: (_) => emailLogin(),
                  decoration: const InputDecoration(labelText: 'Password')),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: busy ? null : emailLogin,
                  child:
                      Text(register ? 'Create account' : 'Log in with email')),
              TextButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            register = !register;
                            message = null;
                          }),
                  child: Text(
                      register ? 'Use existing account' : 'Create account')),
            ] else ...[
              OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xff1f1f1f),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12)),
                  onPressed:
                      busy || (!kIsWeb && googleId.isEmpty) ? null : signIn,
                  icon: Image.asset('assets/google.png', width: 20, height: 20),
                  label: const Text('Sign in with Google')),
              if (!kIsWeb && googleId.isEmpty)
                const Text('Google sign-in is not enabled yet.',
                    textAlign: TextAlign.center),
              FilledButton(
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            emailMode = true;
                            message = null;
                          }),
                  child: const Text('Continue with email')),
            ],
            if (busy) const LinearProgressIndicator(),
            if (message != null) Text(message!)
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'))
          ]);
}
