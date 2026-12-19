/// Not running in Chrome: there is no extension to talk to.
Future<Map<String, dynamic>?> sendToExtension(
  String extensionId,
  Map<String, Object?> message, {
  Duration timeout = const Duration(seconds: 5),
}) async =>
    null;
