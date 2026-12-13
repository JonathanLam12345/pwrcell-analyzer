import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:web/web.dart' as web;
import 'package:shared_preferences/shared_preferences.dart';
import 'data/repository.dart';
import 'models/models.dart';
import 'rules/rules.dart';
import 'screens/customer_view.dart';
import 'screens/landing_page.dart';
import 'theme.dart';
import 'widgets/top_bar.dart';

const String kVersionDatabaseUrl =
    'https://pwrlens-35ba7-default-rtdb.firebaseio.com/';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: const FirebaseOptions(
      apiKey: 'AIzaSyD_wHlv9MeYFmOusMzPFo13oEFIU3GU3uQ',
      authDomain: 'pwrlens-35ba7.firebaseapp.com',
      databaseURL: 'https://pwrlens-35ba7-default-rtdb.firebaseio.com',
      projectId: 'pwrlens-35ba7',
      storageBucket: 'pwrlens-35ba7.firebasestorage.app',
      messagingSenderId: '812940582518',
      appId: '1:812940582518:web:2d85aadb1188f0df19c957',
    ),
  );
  final info = await PackageInfo.fromPlatform();
  runApp(PwrlensApp(appVersion: info.version));
}

class PwrlensApp extends StatelessWidget {
  final String appVersion;

  const PwrlensApp({super.key, required this.appVersion});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PWRlens',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: PwrlensShell(appVersion: appVersion),
  );
}

/// Holds app state: loaded customers, selected customer, selected page.
class PwrlensShell extends StatefulWidget {
  final String appVersion;

  const PwrlensShell({super.key, required this.appVersion});

  @override
  State<PwrlensShell> createState() => _PwrlensShellState();
}

class _PwrlensShellState extends State<PwrlensShell> {
  final _repo = CustomerRepository();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  bool _loading = true;
  String? _loadError;
  CustomerRecord? _current;
  List<SystemPage> _pages = const [];
  String _pageId = 'overview';


  String? _latestVersion;
  StreamSubscription<DatabaseEvent>? _versionSubscription;





  void _listenToVersion() {
    final versionRef = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: kVersionDatabaseUrl,
    ).ref('version');

    _versionSubscription = versionRef.onValue.listen((DatabaseEvent event) {
      final rawValue = event.snapshot.value;
      if (rawValue != null && mounted) {
        setState(() {
          _latestVersion = rawValue.toString().trim();
        });
      }
    });
  }

  bool _isAdmin = false;

  Future<void> _loadAdminPreference() async {
    final prefs = await SharedPreferences.getInstance();
    final savedAdmin = prefs.getBool('isAdmin') ?? false;
    if (mounted) {
      setState(() => _isAdmin = savedAdmin);
    }
  }

  Future<void> _setAdminMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isAdmin', value);
    if (mounted) {
      setState(() => _isAdmin = value);
    }
  }


  List<int> _parseVersionParts(String version) {
    final core = version.trim().split('+').first;
    return core.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  }


  bool _isUpToDate(String local, String remote) {
    try {
      final localParts = _parseVersionParts(local);
      final remoteParts = _parseVersionParts(remote);

      final maxLen = localParts.length > remoteParts.length
          ? localParts.length
          : remoteParts.length;

      for (var i = 0; i < maxLen; i++) {
        final l = i < localParts.length ? localParts[i] : 0;
        final r = i < remoteParts.length ? remoteParts[i] : 0;
        if (l > r) return true;
        if (l < r) return false;
      }
      return true;
    } catch (_) {
      return local.trim() == remote.trim();
    }
  }

  void _reloadWebApp() {
    web.window.location.reload();
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadAdminPreference();
    _listenToVersion();
  }

  Future<void> _load() async {
    try {
      await _repo.loadDemo();
    } catch (e) {
      _loadError = 'Could not load customer data: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _versionSubscription?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _goHome() => setState(() {
        _current = null;
        _pages = const [];
        _search.clear();
      });

  void _openCustomer(CustomerRecord rec) => setState(() {
        _current = rec;
        _pages = buildPages(rec);
        _pageId = 'overview';
        _search.text = rec.customer.email;
        _searchFocus.unfocus();
      });

  /// "Try the demo customer": fill the search box so the result list opens.
  void _tryDemo() {
    if (_repo.all.isEmpty) return;
    final email = _repo.all.first.customer.email;
    _searchFocus.requestFocus();
    _search.value = TextEditingValue(text: email, selection: TextSelection.collapsed(offset: email.length));
  }

  @override
  Widget build(BuildContext context) {
    final errors = _pages.fold<int>(0, (a, p) => a + p.count(RowStatus.error));
    final warnings = _pages.fold<int>(0, (a, p) => a + p.count(RowStatus.warn));

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_loadError != null) {
      body = Center(child: Text(_loadError!, style: const TextStyle(color: PwrColors.redInk)));
    } else if (_current == null) {
      body = LandingPage(onTryDemo: _tryDemo);
    } else {
      body = CustomerView(
        record: _current!,
        pages: _pages,
        pageId: _pageId,
        onSelectPage: (id) => setState(() => _pageId = id),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [

            TopBar(
              repo: _repo,
              searchController: _search,
              searchFocus: _searchFocus,
              onHome: _goHome,
              onOpenCustomer: _openCustomer,
              current: _current,
              errors: errors,
              warnings: warnings,
              currentVersion: widget.appVersion,
              latestVersion: _latestVersion,
              isOutdated: _latestVersion != null &&
                  _latestVersion!.isNotEmpty &&
                  !_isUpToDate(widget.appVersion, _latestVersion!),
              onReloadApp: _reloadWebApp,
              isAdmin: _isAdmin,
              onSetAdmin: _setAdminMode,
            ),

            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
