import 'dart:async';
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
      if (u != null)
        bookmarks = collection.snapshots().listen((s) {
          if (mounted && user?.uid == u.uid)
            setState(() => saved = s.docs.map((d) => d.id).toSet());
        }, onError: (_) {
          if (mounted) setState(() => syncError = true);
        });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && user == null) login();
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

  void login() => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => Login(widget.auth));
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
                        FilledButton.icon(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.check),
                            label: const Text('Done'))
                      ])))));
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final night = c.brightness == Brightness.dark;
    final list = shifts
        .where((j) =>
            j.startsAt.isAfter(DateTime.now()) &&
            (tab == 0 || saved.contains(j.id)) &&
            j.matches(search.text))
        .toList();
    return Scaffold(
        bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) {
              if (i == 1 && user == null) {
                login();
                return;
              }
              setState(() {
                tab = i;
                search.clear();
              });
            },
            destinations: const [
              NavigationDestination(
                  icon: Icon(Icons.search_rounded), label: 'Shifts'),
              NavigationDestination(
                  icon: Icon(Icons.bookmark_border_rounded), label: 'Saved')
            ]),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Column(children: [
                      Padding(
                          padding: const EdgeInsets.fromLTRB(18, 6, 8, 6),
                          child: Row(children: [
                            Icon(Icons.work_rounded, color: c.primary),
                            const SizedBox(width: 8),
                            const Expanded(
                                child: Text('JobApp',
                                    style: TextStyle(
                                        fontSize: 23,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: -1))),
                            IconButton(
                                tooltip: night ? 'Light mode' : 'Dark mode',
                                onPressed: () => widget.toggle(!night),
                                icon: Icon(night
                                    ? Icons.light_mode_outlined
                                    : Icons.dark_mode_outlined)),
                            if (user == null)
                              TextButton(
                                  onPressed: login, child: const Text('Log in'))
                            else
                              PopupMenuButton<String>(
                                  tooltip: 'Account',
                                  icon:
                                      const Icon(Icons.account_circle_outlined),
                                  itemBuilder: (_) => [
                                        PopupMenuItem(
                                            enabled: false,
                                            child: Text(user?.email ?? '')),
                                        const PopupMenuItem(
                                            value: 'out',
                                            child: Text('Log out'))
                                      ],
                                  onSelected: (_) async {
                                    await widget.auth!.signOut();
                                    if (mounted) {
                                      setState(() => tab = 0);
                                      login();
                                    }
                                  })
                          ])),
                      Expanded(
                          child: RefreshIndicator(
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
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Container(
                                                padding:
                                                    const EdgeInsets.all(18),
                                                decoration: BoxDecoration(
                                                    borderRadius:
                                                        BorderRadius.circular(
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
                                                          tab == 0
                                                              ? 'Quick Shifts'
                                                              : 'Saved shifts',
                                                          style:
                                                              const TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontSize: 26,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w800,
                                                                  letterSpacing:
                                                                      -.8)),
                                                      const SizedBox(
                                                          height: 14),
                                                      TextField(
                                                          controller: search,
                                                          onChanged: (_) =>
                                                              setState(() {}),
                                                          decoration: InputDecoration(
                                                              hintText:
                                                                  'Shift title, company or city',
                                                              filled: true,
                                                              fillColor:
                                                                  c.surface,
                                                              prefixIcon: const Icon(
                                                                  Icons.search),
                                                              enabledBorder: OutlineInputBorder(
                                                                  borderSide: night
                                                                      ? BorderSide(
                                                                          color: c
                                                                              .outlineVariant)
                                                                      : BorderSide
                                                                          .none,
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                          14)),
                                                              suffixIcon: search
                                                                      .text
                                                                      .isEmpty
                                                                  ? null
                                                                  : IconButton(
                                                                      icon: const Icon(
                                                                          Icons.close),
                                                                      onPressed: () => setState(search.clear))))
                                                    ])),
                                            if (list.isNotEmpty)
                                              Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 16),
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
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 24,
                                                      vertical: 48),
                                                  child: Column(children: [
                                                    Icon(
                                                        tab == 0
                                                            ? Icons
                                                                .event_available_outlined
                                                            : Icons
                                                                .bookmark_border_rounded,
                                                        size: 54,
                                                        color: c.primary),
                                                    const SizedBox(height: 18),
                                                    Text(
                                                        search.text
                                                                .trim()
                                                                .isNotEmpty
                                                            ? 'No matching shifts'
                                                            : tab == 1
                                                                ? 'No saved shifts'
                                                                : 'No shifts yet',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleLarge
                                                            ?.copyWith(
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold)),
                                                    const SizedBox(height: 8),
                                                    Text(
                                                        search.text
                                                                .trim()
                                                                .isNotEmpty
                                                            ? 'Try a different city or shift title.'
                                                            : tab == 1
                                                                ? 'Bookmark an open shift to see it here.'
                                                                : 'New Quick Shifts will appear here as soon as they’re posted.',
                                                        textAlign:
                                                            TextAlign.center,
                                                        style: TextStyle(
                                                            color: c
                                                                .onSurfaceVariant,
                                                            height: 1.5)),
                                                    if (tab == 0 &&
                                                        search.text.isEmpty)
                                                      TextButton.icon(
                                                          onPressed: refresh,
                                                          icon: const Icon(
                                                              Icons.refresh),
                                                          label: const Text(
                                                              'Refresh'))
                                                  ]))
                                          ]);
                                    final j = list[i - 1];
                                    final marked = saved.contains(j.id);
                                    return Card(
                                        color: c.surface,
                                        elevation: 0,
                                        margin:
                                            const EdgeInsets.only(bottom: 12),
                                        clipBehavior: Clip.antiAlias,
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(20),
                                            side: BorderSide(
                                                color: c.outlineVariant
                                                    .withValues(alpha: .5))),
                                        child: InkWell(
                                            onTap: () => details(j),
                                            child: Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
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
                                                                    color: c
                                                                        .onPrimaryContainer,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .bold))),
                                                        const SizedBox(
                                                            width: 10),
                                                        Expanded(
                                                            child: Text(
                                                                j.company,
                                                                maxLines: 2,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: TextStyle(
                                                                    color: c
                                                                        .onSurfaceVariant,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600))),
                                                        IconButton(
                                                            tooltip: marked
                                                                ? 'Remove bookmark'
                                                                : 'Save shift',
                                                            onPressed: () =>
                                                                save(j, marked),
                                                            icon: Icon(
                                                                marked
                                                                    ? Icons
                                                                        .bookmark
                                                                    : Icons
                                                                        .bookmark_outline,
                                                                color:
                                                                    c.primary))
                                                      ]),
                                                      const SizedBox(height: 6),
                                                      Text(j.title,
                                                          style:
                                                              const TextStyle(
                                                                  fontSize: 18,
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
                                                            color: c.primary),
                                                        const SizedBox(
                                                            width: 4),
                                                        Expanded(
                                                            child: Text(
                                                                j.location,
                                                                style: TextStyle(
                                                                    color: c
                                                                        .onSurfaceVariant))),
                                                        Text(j.schedule,
                                                            style: TextStyle(
                                                                color:
                                                                    c.primary,
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600))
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
  final email = TextEditingController(), password = TextEditingController();
  bool create = false, busy = false, hide = true;
  String? error;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final mail = email.text.trim(), pass = password.text;
    if (!mail.contains('@') || pass.length < 6) {
      setState(() =>
          error = 'Enter your email and a password of at least 6 characters.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (create) {
        await widget.auth!
            .createUserWithEmailAndPassword(email: mail, password: pass);
      } else {
        await widget.auth!
            .signInWithEmailAndPassword(email: mail, password: pass);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted)
        setState(() {
          busy = false;
          error = e is FirebaseAuthException
              ? e.message
              : 'Sign-in unavailable. Try again later.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          24, 0, 24, MediaQuery.viewInsetsOf(context).bottom + 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(create ? 'Create your account' : 'Log in to JobApp',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        const Text('Save shifts and find them on any device.'),
        const SizedBox(height: 18),
        if (widget.auth == null)
          const Text(
              'Sign-in is unavailable on this build. You can still browse shifts.')
        else ...[
          TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Email')),
          const SizedBox(height: 12),
          TextField(
              controller: password,
              obscureText: hide,
              autocorrect: false,
              enableSuggestions: false,
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                  labelText: 'Password',
                  suffixIcon: IconButton(
                      onPressed: () => setState(() => hide = !hide),
                      icon: Icon(hide
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined)))),
          if (error != null)
            Text(error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          const SizedBox(height: 14),
          FilledButton(
              onPressed: busy ? null : submit,
              child: Text(busy
                  ? 'Please wait…'
                  : create
                      ? 'Create account'
                      : 'Log in')),
          TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                        create = !create;
                        error = null;
                      }),
              child: Text(
                  create ? 'Already registered? Log in' : 'Create account'))
        ],
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Browse shifts as guest'))
      ]));
}
