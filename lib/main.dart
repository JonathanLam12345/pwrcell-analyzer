import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:web/web.dart' as web;
import 'package:shared_preferences/shared_preferences.dart';
import 'data/customer_source.dart';
import 'data/event_catalog.dart';
import 'data/repository.dart';
import 'models/models.dart';
import 'rules/rules.dart';
import 'screens/customer_view.dart';
import 'screens/landing_page.dart';
import 'screens/loading_screen.dart';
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

/// Holds app state: loaded customers, the lookup in progress,
/// the selected customer and the selected page.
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

  /// Where customer data comes from after a search: the demo customer's
  /// email uses the bundled demo data, every other email asks the Chrome
  /// extension to read PWRtools (see lib/data/customer_source.dart).
  late final CustomerSource _source = RoutedCustomerSource(
    demo: DemoCustomerSource(_repo),
    live: ScraperCustomerSource(extensionId: () => _extensionId),
  );

  bool _starting = true; // loading the demo file at launch
  String? _startError;

  // A lookup in progress (loading screen) or one that failed (error screen).
  String? _lookupEmail;
  String _lookupMessage = '';
  String? _lookupError;
  int _lookupId = 0; // ignores results of a lookup that was cancelled or replaced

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
    try {
      final savedAdmin = web.window.localStorage.getItem('isAdmin') == 'true';
      if (mounted) {
        setState(() => _isAdmin = savedAdmin);
      }
    } catch (e) {
      debugPrint('[DEBUG] Failed to load isAdmin preference: $e');
    }
  }

  Future<void> _setAdminMode(bool value) async {
    if (mounted) {
      setState(() => _isAdmin = value);
    }
    debugPrint('[DEBUG] _isAdmin set to $_isAdmin; extensionId=$_extensionId');
    try {
      web.window.localStorage.setItem('isAdmin', value.toString());
    } catch (e) {
      debugPrint('[DEBUG] Failed to save isAdmin preference: $e');
    }
  }


  String get _extensionId => _isAdmin
      ? 'dojgbdnjdnigdmcjllnkihdaldjmoicd'
      : 'hfkpjnopighnlbaiglfjmhijbpapkjdg';

  Future<void> _searchViaExtension(String query) async {
    final String extensionId = _extensionId;
    debugPrint('[DEBUG] Sending search to extension ($extensionId): $query');

    try {
      final chrome = web.window.getProperty('chrome'.toJS);
      if (chrome.isUndefinedOrNull) {
        debugPrint('[DEBUG] Error: chrome object is undefined or null.');
        return;
      }

      final runtime = (chrome as JSObject).getProperty('runtime'.toJS);
      if (runtime.isUndefinedOrNull) {
        debugPrint('[DEBUG] Error: chrome.runtime is undefined or null.');
        return;
      }

      final completer = Completer<dynamic>();

      final callback = ((JSAny? response) {
        try {
          final dynamic dartResp = response?.dartify();
          debugPrint('[DEBUG] Response from extension: $dartResp');
          if (!completer.isCompleted) {
            completer.complete(dartResp);
          }
        } catch (e) {
          debugPrint('[DEBUG] Error parsing extension response: $e');
          if (!completer.isCompleted) {
            completer.complete(null);
          }
        }
      }).toJS;

      (runtime as JSObject).callMethod(
        'sendMessage'.toJS,
        extensionId.toJS,
        {'action': 'searchByEmail', 'email': query}.jsify()!,
        callback,
      );

      final result = await completer.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          debugPrint('[DEBUG] Extension search timed out after 5 seconds.');
          return null;
        },
      );

      if (!mounted) return;
      debugPrint('[DEBUG] Final extension search result: $result');
    } catch (e) {
      debugPrint('[DEBUG] Exception in _searchViaExtension: $e');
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
      await EventCatalog.load();
    } catch (e) {
      _startError = 'Could not load customer data: $e';
    }
    if (mounted) setState(() => _starting = false);
  }

  @override
  void dispose() {
    _versionSubscription?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  bool get _isLoading => _lookupEmail != null && _lookupError == null;

  void _goHome() => setState(() {
        _lookupId++; // cancels any lookup still running
        _lookupEmail = null;
        _lookupError = null;
        _current = null;
        _pages = const [];
        _search.clear();
      });

  /// Search pressed: show the loading screen, fetch, then open the customer.
  Future<void> _lookup(String email) async {
    final id = ++_lookupId;
    _searchFocus.unfocus();
    setState(() {
      _lookupEmail = email;
      _lookupError = null;
      _lookupMessage = 'Starting…';
      _current = null;
      _pages = const [];
    });

    try {
      final rec = await _source.fetchByEmail(
        email,
        onProgress: (msg) {
          if (mounted && id == _lookupId) setState(() => _lookupMessage = msg);
        },
      );
      if (!mounted || id != _lookupId) return; // cancelled or replaced
      _showCustomer(rec);
    } on CustomerNotFound catch (e) {
      if (!mounted || id != _lookupId) return;
      setState(() => _lookupError = '$e. Check the spelling, or search by the email on the PWRfleet account.');
    } catch (e) {
      if (!mounted || id != _lookupId) return;
      setState(() => _lookupError = 'Something went wrong while pulling the data: $e');
    }
  }

  void _showCustomer(CustomerRecord rec) => setState(() {
        _lookupEmail = null;
        _lookupError = null;
        _current = rec;
        _pages = buildPages(rec);
        _pageId = 'overview';
        _search.text = rec.customer.email;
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
    if (_starting) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_startError != null) {
      body = Center(child: Text(_startError!, style: const TextStyle(color: PwrColors.redInk)));
    } else if (_lookupError != null) {
      body = LookupErrorScreen(
        email: _lookupEmail ?? '',
        message: _lookupError!,
        onRetry: () => _lookup(_lookupEmail ?? _search.text),
        onHome: _goHome,
      );
    } else if (_isLoading) {
      body = LoadingScreen(email: _lookupEmail!, message: _lookupMessage, onCancel: _goHome);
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
              // Picking a result or pressing Search both go through the loading screen.
              onOpenCustomer: (rec) => _lookup(rec.customer.email),
              onSearchEmail: _lookup,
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
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey(_isLoading ? 'loading' : (_lookupError != null ? 'error' : (_current == null ? 'home' : 'customer'))),
                  child: body,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
