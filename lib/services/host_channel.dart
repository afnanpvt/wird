import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The app's own line to its Android side (MainActivity.kt): links that open
/// the app, and telling the home screen widgets to redraw.
class HostChannel {
  static const _channel = MethodChannel('wird/host');

  /// Calls [onLink] with the link that opened the app, if there was one, and
  /// with every link that arrives while it is open.
  static Future<void> listen(ValueChanged<Uri> onLink) async {
    Future<void> take() async {
      final uri = Uri.tryParse(await _invoke<String>('takeLink') ?? '');
      if (uri != null && uri.scheme == 'wird') onLink(uri);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'linkWaiting') await take();
    });
    await take();
  }

  static Future<void> refreshWidgets() => _invoke<void>('refreshWidgets');

  static Future<T?> _invoke<T>(String method) async {
    try {
      return await _channel.invokeMethod<T>(method);
    } on MissingPluginException {
      return null; // Not on Android.
    } on PlatformException catch (e) {
      debugPrint('$method failed: $e');
      return null;
    }
  }
}
