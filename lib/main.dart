import 'package:flutter/material.dart';

import 'data/repository.dart';
import 'models/models.dart';
import 'rules/rules.dart';
import 'screens/customer_view.dart';
import 'screens/landing_page.dart';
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

/// Holds app state: loaded customers, selected customer, selected page.
class PwrlensShell extends StatefulWidget {
  const PwrlensShell({super.key});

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

  @override
  void initState() {
    super.initState();
    _load();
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
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}
