import 'dart:convert';
import '../core/orientation_policy.dart';
import 'package:flutter/material.dart';
import 'play_native.dart' if (dart.library.js_interop) 'play_web.dart';

class PlayView extends StatefulWidget {
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>) send;
  const PlayView({
    super.key,
    required this.send,
    this.entering = false,
    required this.language,
  });
  final String language;
  final bool entering;
  @override
  State<PlayView> createState() => _PlayViewState();
}

class _PlayViewState extends State<PlayView> {
  bool playing = false;
  int backRequest = 0;
  String get language => widget.language;
  @override
  void dispose() {
    if (playing) BulkaOrientationPolicy.instance.setPlaying(false);
    super.dispose();
  }

  Future<String> respond(String raw) async {
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data['action'] == 'roundVisibility') {
      if (mounted) {
        setState(() => playing = data['active'] == true);
        BulkaOrientationPolicy.instance.setPlaying(playing);
      }
      return '';
    }
    final seq = data.remove('seq');
    try {
      final result = await widget.send(data);
      return jsonEncode({
        'seq': seq,
        'lang': language,
        'data': result['result'],
      });
    } catch (_) {
      return jsonEncode({
        'seq': seq,
        'lang': language,
        'error': language == 'kk'
            ? 'Әрекет орындалмады. Интернет байланысын тексеріп, деректерді жаңартыңыз.'
            : 'Не удалось выполнить действие. Проверьте соединение и обновите данные.',
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    canPop: !playing,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && playing) setState(() => backRequest++);
    },
    child: Scaffold(
      backgroundColor: const Color(0xfff8f4ec),
      body: SafeArea(
        left: !playing,
        right: !playing,
        top: !playing,
        bottom: !playing,
        child: Column(
          children: [
            Offstage(
              offstage: playing,
              child: const Align(
                alignment: Alignment.centerLeft,
                child: BackButton(),
              ),
            ),
            Expanded(
              child: PlayBoard(
                respond,
                entering: widget.entering,
                backRequest: backRequest,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
