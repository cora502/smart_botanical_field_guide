import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Listens for `window.postMessage` hotspot tap events from `<model-viewer>` on Web.
VoidCallback listenForWebHotspotMessages(
  void Function(String hotspotIdOrIndex) onHotspotTap,
) {
  final listener = ((web.Event event) {
    if (!event.isA<web.MessageEvent>()) return;
    final msgEvent = event as web.MessageEvent;
    final data = msgEvent.data;
    if (data == null) return;

    if (data.isA<JSString>()) {
      final raw = (data as JSString).toDart;
      const prefix = 'kandawgyi-hotspot:';
      if (raw.startsWith(prefix)) {
        onHotspotTap(raw.substring(prefix.length));
      }
      return;
    }

    if (data.isA<JSObject>()) {
      final obj = data as JSObject;
      final typeVal = obj['type'];
      if (typeVal != null &&
          typeVal.isA<JSString>() &&
          (typeVal as JSString).toDart == 'kandawgyi-hotspot') {
        final idVal = obj['hotspotId'];
        if (idVal != null && idVal.isA<JSString>()) {
          onHotspotTap((idVal as JSString).toDart);
        }
      }
    }
  }).toJS;

  web.window.addEventListener('message', listener);
  return () {
    web.window.removeEventListener('message', listener);
  };
}
