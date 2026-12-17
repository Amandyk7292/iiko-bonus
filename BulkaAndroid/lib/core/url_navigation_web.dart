import 'dart:ui_web' as ui_web;
import 'package:web/web.dart' as web;

void navigateCurrentWindow(Uri uri) {
  web.window.location.assign(uri.toString());
}

bool giftCloseRequested(String? id) {
  if (id == null || id.isEmpty) return false;
  try {
    return web.window.localStorage.getItem('bulka.gift.close') == id;
  } catch (_) {
    return false;
  }
}

void rememberGiftClose(String? id) {
  if (id == null || id.isEmpty) return;
  try {
    web.window.localStorage.setItem('bulka.gift.close', id);
  } catch (_) {}
}

class BrowserCheckoutTab {
  BrowserCheckoutTab._(this._window);

  final web.Window _window;

  static BrowserCheckoutTab? open(String title) {
    final popup = web.window.open('about:blank', '_blank');
    if (popup == null) return null;
    popup.opener = null;
    popup.document.title = title;
    popup.document.body?.textContent = title;
    return BrowserCheckoutTab._(popup);
  }

  String? _key;
  DateTime? _left;
  bool navigateOrder(Uri uri, String nonce) {
    if (uri.path != '/payments/forte-widget' ||
        uri.origin != web.window.location.origin)
      return navigate(uri);
    try {
      _key = 'bulka.cart.signal.$nonce';
      web.window.localStorage.setItem(_key!, 'launch');
      return navigate(uri.replace(fragment: '${uri.fragment}&bulkaTab=$nonce'));
    } catch (_) {
      _key = null;
      return navigate(uri);
    }
  }

  bool get orderClosed {
    if (_key == null) return false;
    try {
      final state = web.window.localStorage.getItem(_key!);
      if (state == 'cancel') return true;
      if (state != 'left' || !closed) {
        _left = null;
        return false;
      }
      _left ??= DateTime.now();
      return DateTime.now().difference(_left!).inMilliseconds >= 900;
    } catch (_) {
      return false;
    }
  }

  void clearSignal() {
    try {
      if (_key != null) web.window.localStorage.removeItem(_key!);
    } catch (_) {}
    _key = null;
  }

  bool navigate(Uri uri) {
    if (_window.closed) return false;
    try {
      _window.location.replace(uri.toString());
      return true;
    } catch (_) {
      return false;
    }
  }

  bool get closed => _window.closed;
  void close() => _window.close();
}

void updateDocumentLanguage(String languageCode) {
  web.document.documentElement?.setAttribute('lang', languageCode);
}

void updateDocumentTitle(String title) {
  web.document.title = title;
}

Uri currentClientUri() => Uri.parse(web.window.location.href);

Stream<Uri> clientPopStateUris() {
  return web.window.onPopState.map((_) => currentClientUri());
}

void pushClientUri(Uri uri) {
  web.window.history.pushState(null, '', uri.toString());
}

void replaceClientUri(Uri uri) {
  web.window.history.replaceState(null, '', uri.toString());
}

void popClientHistory() {
  web.window.history.back();
}

// Client routes already handle popstate. Flutter's single-entry history
// would insert a duplicate entry and discard Forward after each Back.
void useClientHistory() {
  ui_web.urlStrategy = null;
}
