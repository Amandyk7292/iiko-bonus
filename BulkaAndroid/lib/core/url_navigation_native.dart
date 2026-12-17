void navigateCurrentWindow(Uri uri) {
  throw UnsupportedError('Current-window navigation is available only on web.');
}

bool giftCloseRequested(String? id) => false;
void rememberGiftClose(String? id) {}

class BrowserCheckoutTab {
  static BrowserCheckoutTab? open(String title) => null;

  bool navigateOrder(Uri uri, String nonce) => false;
  bool get orderClosed => false;
  void clearSignal() {}
  bool navigate(Uri uri) => false;

  bool get closed => false;
  void close() {}
}

void updateDocumentLanguage(String languageCode) {}

void updateDocumentTitle(String title) {}

Uri currentClientUri() => Uri.base;

Stream<Uri> clientPopStateUris() => const Stream<Uri>.empty();

void pushClientUri(Uri uri) {}

void replaceClientUri(Uri uri) {}

void popClientHistory() {}

void useClientHistory() {}
