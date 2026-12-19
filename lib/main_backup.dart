// import 'dart:async';
// import 'dart:js_interop';
// import 'dart:js_interop_unsafe';
// import 'package:firebase_core/firebase_core.dart';
// import 'package:firebase_database/firebase_database.dart';
// import 'package:flutter/material.dart';
// import 'package:package_info_plus/package_info_plus.dart';
// import 'package:web/web.dart' as web;
// import 'package:shared_preferences/shared_preferences.dart';
// import 'data/customer_source.dart';
// import 'data/event_catalog.dart';
// import 'data/repository.dart';
// import 'models/models.dart';
// import 'rules/rules.dart';
// import 'screens/customer_view.dart';
// import 'screens/landing_page.dart';
// import 'screens/loading_screen.dart';
// import 'theme.dart';
// import 'widgets/top_bar.dart';
//
// const String kVersionDatabaseUrl =
//     'https://pwrlens-35ba7-default-rtdb.firebaseio.com/';
//
// Future<void> main() async {
//   WidgetsFlutterBinding.ensureInitialized();
//   await Firebase.initializeApp(
//     options: const FirebaseOptions(
//       apiKey: 'AIzaSyD_wHlv9MeYFmOusMzPFo13oEFIU3GU3uQ',
//       authDomain: 'pwrlens-35ba7.firebaseapp.com',
//       databaseURL: 'https://pwrlens-35ba7-default-rtdb.firebaseio.com',
//       projectId: 'pwrlens-35ba7',
//       storageBucket: 'pwrlens-35ba7.firebasestorage.app',
//       messagingSenderId: '812940582518',
//       appId: '1:812940582518:web:2d85aadb1188f0df19c957',
//     ),
//   );
//   final info = await PackageInfo.fromPlatform();
//   runApp(PwrlensApp(appVersion: info.version));
// }
//
// class PwrlensApp extends StatelessWidget {
//   final String appVersion;
//
//   const PwrlensApp({super.key, required this.appVersion});
//
//   @override
//   Widget build(BuildContext context) => MaterialApp(
//     title: 'PWRlens',
//     debugShowCheckedModeBanner: false,
//     theme: buildTheme(),
//     home: PwrlensShell(appVersion: appVersion),
//   );
// }
//
// /// Holds app state: loaded customers, the lookup in progress,
// /// the selected customer and the selected page.
// class PwrlensShell extends StatefulWidget {
//   final String appVersion;
//
//   const PwrlensShell({super.key, required this.appVersion});
//
//   @override
//   State<PwrlensShell> createState() => _PwrlensShellState();
// }
//
// class _PwrlensShellState extends State<PwrlensShell> {
//   final _repo = CustomerRepository();
//   final _search = TextEditingController();
//   final _searchFocus = FocusNode();
//
//   /// Where customer data comes from after a search.
//   /// SCRAPER: change this to `ScraperCustomerSource()` once it's written
//   /// (see lib/data/customer_source.dart). Nothing else needs to change.
//   late final CustomerSource _source = DemoCustomerSource(_repo);
//
//   bool _starting = true; // loading the demo file at launch
//   String? _startError;
//
//   // A lookup in progress (loading screen) or one that failed (error screen).
//   String? _lookupEmail;
//   String _lookupMessage = '';
//   String? _lookupError;
//   int _lookupId = 0; // ignores results of a lookup that was cancelled or replaced
//
//   CustomerRecord? _current;
//   List<SystemPage> _pages = const [];
//   String _pageId = 'overview';
//
//
//   String? _latestVersion;
//   StreamSubscription<DatabaseEvent>? _versionSubscription;
//
//
//
//
//
//   void _listenToVersion() {
//     final versionRef = FirebaseDatabase.instanceFor(
//       app: Firebase.app(),
//       databaseURL: kVersionDatabaseUrl,
//     ).ref('version');
//
//     _versionSubscription = versionRef.onValue.listen((DatabaseEvent event) {
//       final rawValue = event.snapshot.value;
//       if (rawValue != null && mounted) {
//         setState(() {
//           _latestVersion = rawValue.toString().trim();
//         });
//       }
//     });
//   }
//
//   bool _isAdmin = false;
//
//   Future<void> _loadAdminPreference() async {
//     try {
//       final savedAdmin = web.window.localStorage.getItem('isAdmin') == 'true';
//       if (mounted) {
//         setState(() => _isAdmin = savedAdmin);
//       }
//     } catch (e) {
//       debugPrint('[DEBUG] Failed to load isAdmin preference: $e');
//     }
//   }
//
//   Future<void> _setAdminMode(bool value) async {
//     if (mounted) {
//       setState(() => _isAdmin = value);
//     }
//     debugPrint('[DEBUG] _isAdmin set to $_isAdmin; extensionId=$_extensionId');
//     try {
//       web.window.localStorage.setItem('isAdmin', value.toString());
//     } catch (e) {
//       debugPrint('[DEBUG] Failed to save isAdmin preference: $e');
//     }
//   }
//
//   String get _extensionId => _isAdmin
//       ? 'nlkdgjlljgneifmnfkikbkbmcalkegcb'
//       : 'hfkpjnopighnlbaiglfjmhijbpapkjdg';
//
//   Future<void> _searchViaExtension(String query) async {
//     final id = ++_lookupId;
//     final String extensionId = _extensionId;
//     debugPrint('[DEBUG] Sending search to extension ($extensionId): $query');
//
//     _searchFocus.unfocus();
//     setState(() {
//       _lookupEmail = query;
//       _lookupError = null;
//       _lookupMessage = 'Connecting to PWRtools extension…';
//       _current = null;
//       _pages = const [];
//     });
//
//     try {
//       final chrome = web.window.getProperty('chrome'.toJS);
//       if (chrome.isUndefinedOrNull) {
//         debugPrint('[DEBUG] Error: chrome object is undefined or null.');
//         if (mounted && id == _lookupId) {
//           setState(() => _lookupError = 'Chrome extension API is not available in this browser.');
//         }
//         return;
//       }
//
//       final runtime = (chrome as JSObject).getProperty('runtime'.toJS);
//       if (runtime.isUndefinedOrNull) {
//         debugPrint('[DEBUG] Error: chrome.runtime is undefined or null.');
//         if (mounted && id == _lookupId) {
//           setState(() => _lookupError = 'Chrome runtime is not available.');
//         }
//         return;
//       }
//
//       if (mounted && id == _lookupId) {
//         setState(() => _lookupMessage = 'Searching PWRtools & scraping customer data…');
//       }
//
//       final completer = Completer<dynamic>();
//       final callback = ((JSAny? response) {
//         try {
//           final dynamic dartResp = response?.dartify();
//           debugPrint('[DEBUG] Response from extension: $dartResp');
//           if (!completer.isCompleted) {
//             completer.complete(dartResp);
//           }
//         } catch (e) {
//           debugPrint('[DEBUG] Error parsing extension response: $e');
//           if (!completer.isCompleted) {
//             completer.complete(null);
//           }
//         }
//       }).toJS;
//
//       (runtime as JSObject).callMethod(
//         'sendMessage'.toJS,
//         extensionId.toJS,
//         {'action': 'searchByEmail', 'email': query}.jsify()!,
//         callback,
//       );
//
//       final result = await completer.future.timeout(
//         const Duration(seconds: 65),
//         onTimeout: () {
//           debugPrint('[DEBUG] Extension search timed out after 65 seconds.');
//           return null;
//         },
//       );
//
//
//       if (!mounted || id != _lookupId) return;
//       debugPrint('[DEBUG] Final extension search result: $result');
//
//       if (result == null) {
//         setState(() {
//           _lookupError = 'No response or timed out while waiting for the PWRlens extension.';
//         });
//         return;
//       }
//       if (result is Map && result['success'] == false) {
//         setState(() {
//           _lookupError = (result['error'] ?? 'Could not find customer in PWRtools.').toString();
//         });
//         return;
//       }
//
//       if (result is Map && result['success'] == true) {
//         final Map<dynamic, dynamic> rawContact =
//             (result['contact'] as Map?) ?? const {};
//         final String email = (rawContact['email'] ?? query).toString().trim();
//         final String fullName = (rawContact['fullName'] ??
//             '${rawContact['firstName'] ?? ''} ${rawContact['lastName'] ?? ''}')
//             .toString()
//             .trim();
//         final String phone = (rawContact['phone'] ?? '').toString().trim();
//         final String address = (rawContact['address'] ?? '').toString().trim();
//
//         if (_repo.all.isEmpty) {
//           setState(() {
//             _lookupError = 'No base system record loaded to display scraped contact info.';
//           });
//           return;
//         }
//
//         final CustomerRecord base = _repo.all.first;
//         final CustomerInfo updatedCustomer = CustomerInfo.fromJson({
//           'fullName': fullName.isNotEmpty ? fullName : email,
//           'email': email,
//           'location': address.isNotEmpty ? address : base.customer.location,
//           'phone': phone.isNotEmpty ? phone : base.customer.phone,
//           'timeZone': base.customer.timeZone,
//           'timeZoneAbbrev': base.customer.timeZoneAbbrev,
//           'utcOffsetHours': base.customer.utcOffsetHours,
//           'demoLocalTime': base.customer.demoLocalTime,
//         });
//
//         final CustomerRecord rec = CustomerRecord(
//           customer: updatedCustomer,
//           system: base.system,
//         );
//
//         _showCustomer(rec);
//         return;
//       }
//
//     } catch (e) {
//       debugPrint('[DEBUG] Exception in _searchViaExtension: $e');
//       if (mounted && id == _lookupId) {
//         setState(() => _lookupError = 'Something went wrong while pulling the data: $e');
//       }
//     }
//   }
//
//
//   List<int> _parseVersionParts(String version) {
//     final core = version.trim().split('+').first;
//     return core.split('.').map((e) => int.tryParse(e) ?? 0).toList();
//   }
//
//
//   bool _isUpToDate(String local, String remote) {
//     try {
//       final localParts = _parseVersionParts(local);
//       final remoteParts = _parseVersionParts(remote);
//
//       final maxLen = localParts.length > remoteParts.length
//           ? localParts.length
//           : remoteParts.length;
//
//       for (var i = 0; i < maxLen; i++) {
//         final l = i < localParts.length ? localParts[i] : 0;
//         final r = i < remoteParts.length ? remoteParts[i] : 0;
//         if (l > r) return true;
//         if (l < r) return false;
//       }
//       return true;
//     } catch (_) {
//       return local.trim() == remote.trim();
//     }
//   }
//
//   void _reloadWebApp() {
//     web.window.location.reload();
//   }
//
//   @override
//   void initState() {
//     super.initState();
//     _load();
//     _loadAdminPreference();
//     _listenToVersion();
//   }
//
//   Future<void> _load() async {
//     try {
//       await _repo.loadDemo();
//       await EventCatalog.load();
//     } catch (e) {
//       _startError = 'Could not load customer data: $e';
//     }
//     if (mounted) setState(() => _starting = false);
//   }
//
//   @override
//   void dispose() {
//     _versionSubscription?.cancel();
//     _search.dispose();
//     _searchFocus.dispose();
//     super.dispose();
//   }
//
//   bool get _isLoading => _lookupEmail != null && _lookupError == null;
//
//   void _goHome() => setState(() {
//         _lookupId++; // cancels any lookup still running
//         _lookupEmail = null;
//         _lookupError = null;
//         _current = null;
//         _pages = const [];
//         _search.clear();
//       });
//
//   /// Search pressed: show the loading screen, fetch, then open the customer.
//   Future<void> _lookup(String email) async {
//     final id = ++_lookupId;
//     _searchFocus.unfocus();
//     setState(() {
//       _lookupEmail = email;
//       _lookupError = null;
//       _lookupMessage = 'Starting…';
//       _current = null;
//       _pages = const [];
//     });
//
//     try {
//       final rec = await _source.fetchByEmail(
//         email,
//         onProgress: (msg) {
//           if (mounted && id == _lookupId) setState(() => _lookupMessage = msg);
//         },
//       );
//       if (!mounted || id != _lookupId) return; // cancelled or replaced
//       _showCustomer(rec);
//     } on CustomerNotFound catch (e) {
//       if (!mounted || id != _lookupId) return;
//       setState(() => _lookupError = '$e. Check the spelling, or search by the email on the PWRfleet account.');
//     } catch (e) {
//       if (!mounted || id != _lookupId) return;
//       setState(() => _lookupError = 'Something went wrong while pulling the data: $e');
//     }
//   }
//
//   void _showCustomer(CustomerRecord rec) => setState(() {
//         _lookupEmail = null;
//         _lookupError = null;
//         _current = rec;
//         _pages = buildPages(rec);
//         _pageId = 'overview';
//         _search.text = rec.customer.email;
//       });
//
//   /// "Try the demo customer": fill the search box so the result list opens.
//   void _tryDemo() {
//     if (_repo.all.isEmpty) return;
//     _searchFocus.unfocus();
//     _showCustomer(_repo.all.first);
//   }
//
//   @override
//   Widget build(BuildContext context) {
//     final errors = _pages.fold<int>(0, (a, p) => a + p.count(RowStatus.error));
//     final warnings = _pages.fold<int>(0, (a, p) => a + p.count(RowStatus.warn));
//
//     Widget body;
//     if (_starting) {
//       body = const Center(child: CircularProgressIndicator());
//     } else if (_startError != null) {
//       body = Center(child: Text(_startError!, style: const TextStyle(color: PwrColors.redInk)));
//     } else if (_lookupError != null) {
//       body = LookupErrorScreen(
//         email: _lookupEmail ?? '',
//         message: _lookupError!,
//         onRetry: () => _lookup(_lookupEmail ?? _search.text),
//         onHome: _goHome,
//       );
//     } else if (_isLoading) {
//       body = LoadingScreen(email: _lookupEmail!, message: _lookupMessage, onCancel: _goHome);
//     } else if (_current == null) {
//       body = LandingPage(onTryDemo: _tryDemo);
//     } else {
//       body = CustomerView(
//         record: _current!,
//         pages: _pages,
//         pageId: _pageId,
//         onSelectPage: (id) => setState(() => _pageId = id),
//       );
//     }
//
//     return Scaffold(
//       body: SafeArea(
//         child: Column(
//           children: [
//             TopBar(
//               repo: _repo,
//               searchController: _search,
//               searchFocus: _searchFocus,
//               onHome: _goHome,
//               // Picking a result or pressing Search both go through the loading screen.
//               onOpenCustomer: (rec) => _lookup(rec.customer.email),
//               onSearchEmail: _searchViaExtension,
//               current: _current,
//               errors: errors,
//               warnings: warnings,
//               currentVersion: widget.appVersion,
//               latestVersion: _latestVersion,
//               isOutdated: _latestVersion != null &&
//                   _latestVersion!.isNotEmpty &&
//                   !_isUpToDate(widget.appVersion, _latestVersion!),
//               onReloadApp: _reloadWebApp,
//               isAdmin: _isAdmin,
//               onSetAdmin: _setAdminMode,
//             ),
//             Expanded(
//               child: AnimatedSwitcher(
//                 duration: const Duration(milliseconds: 200),
//                 child: KeyedSubtree(
//                   key: ValueKey(_isLoading ? 'loading' : (_lookupError != null ? 'error' : (_current == null ? 'home' : 'customer'))),
//                   child: body,
//                 ),
//               ),
//             ),
//           ],
//         ),
//       ),
//     );
//   }
// }
