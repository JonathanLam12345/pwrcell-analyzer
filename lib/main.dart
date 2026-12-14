import 'package:flutter/material.dart';

import 'data/customer_source.dart';
import 'data/repository.dart';
import 'models/models.dart';
import 'rules/rules.dart';
import 'screens/customer_view.dart';
import 'screens/landing_page.dart';
import 'screens/loading_screen.dart';
import 'theme.dart';
import 'widgets/top_bar.dart';

void main() => runApp(const PwrlensApp());

class PwrlensApp extends StatelessWidget {
  const PwrlensApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'PWRlens',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const PwrlensShell(),
      );
}

/// Holds app state: loaded customers, the lookup in progress,
/// the selected customer and the selected page.
class PwrlensShell extends StatefulWidget {
  const PwrlensShell({super.key});

  @override
  State<PwrlensShell> createState() => _PwrlensShellState();
}

class _PwrlensShellState extends State<PwrlensShell> {
  final _repo = CustomerRepository();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// Where customer data comes from after a search.
  /// SCRAPER: change this to `ScraperCustomerSource()` once it's written
  /// (see lib/data/customer_source.dart). Nothing else needs to change.
  late final CustomerSource _source = DemoCustomerSource(_repo);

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await _repo.loadDemo();
    } catch (e) {
      _startError = 'Could not load customer data: $e';
    }
    if (mounted) setState(() => _starting = false);
  }

  @override
  void dispose() {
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
