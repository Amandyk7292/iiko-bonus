import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

final _challengePattern = RegExp(r'^[a-f0-9]{32}\.\d{10}\.[a-f0-9]{64}$');

Future<int?> solveSmsChallenge(String challenge) async {
  if (!_challengePattern.hasMatch(challenge)) return null;
  if (kIsWeb) return _solve(challenge);
  return compute(_solve, challenge, debugLabel: 'bulka-sms-challenge');
}

Future<int?> _solve(String challenge) async {
  final stopwatch = Stopwatch()..start();
  for (var counter = 0; counter < 1048576; counter++) {
    final digest = sha256.convert(utf8.encode('$challenge:$counter')).bytes;
    if (digest[0] == 0 && digest[1] == 0) return counter;
    if (counter % 2048 == 2047) {
      if (stopwatch.elapsed >= const Duration(seconds: 15)) return null;
      if (kIsWeb) await Future<void>.delayed(Duration.zero);
    }
  }
  return null;
}
