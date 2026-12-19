import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

/// chrome.runtime.sendMessage(extensionId, message, callback) from the web app.
/// Returns the extension's reply as JSON-style maps, or null if Chrome or the
/// extension isn't there, or nothing came back before [timeout].
Future<Map<String, dynamic>?> sendToExtension(
  String extensionId,
  Map<String, Object?> message, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final chrome = web.window.getProperty<JSAny?>('chrome'.toJS);
  if (chrome.isUndefinedOrNull) return null;
  final runtime = (chrome as JSObject).getProperty<JSAny?>('runtime'.toJS);
  if (runtime.isUndefinedOrNull) return null;
  final runtimeObj = runtime as JSObject;
  if (!runtimeObj.has('sendMessage')) return null; // extension not installed / not allowed

  final completer = Completer<Map<String, dynamic>?>();
  void finish(Map<String, dynamic>? value) {
    if (!completer.isCompleted) completer.complete(value);
  }

  final callback = ((JSAny? response) {
    try {
      final dart = response?.dartify();
      // Round-trip through JSON so nested maps become Map<String, dynamic>.
      finish(dart is Map ? jsonDecode(jsonEncode(dart)) as Map<String, dynamic> : null);
    } catch (_) {
      finish(null);
    }
  }).toJS;

  try {
    runtimeObj.callMethod<JSAny?>('sendMessage'.toJS, extensionId.toJS, message.jsify(), callback);
  } catch (_) {
    return null;
  }
  return completer.future.timeout(timeout, onTimeout: () => null);
}
