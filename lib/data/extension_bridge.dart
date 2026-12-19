// Sends a message to the PWRlens Chrome extension and waits for its reply.
// The web build talks to Chrome; other platforms (and `flutter test`)
// get a stub that returns null, so tests still run on the Dart VM.
export 'extension_bridge_stub.dart' if (dart.library.js_interop) 'extension_bridge_web.dart';
