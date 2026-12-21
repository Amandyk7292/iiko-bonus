import 'package:web/web.dart' as web;

import 'browser_form_factor_classifier.dart';

bool browserIsPhone() {
  final nav = web.window.navigator;
  return nav.maxTouchPoints > 0 &&
      RegExp(
        'iPhone|iPod|Android.*Mobile',
        caseSensitive: false,
      ).hasMatch(nav.userAgent);
}

bool browserIsTablet() {
  final navigator = web.window.navigator;
  return browserUserAgentLooksLikeTablet(
    userAgent: navigator.userAgent,
    platformName: navigator.platform,
    maxTouchPoints: navigator.maxTouchPoints,
  );
}
