import 'dart:js_interop';
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

class PlayBoard extends StatefulWidget {
  final Future<String> Function(String) reply;
  const PlayBoard(
    this.reply, {
    super.key,
    this.entering = false,
    this.backRequest = 0,
  });
  final bool entering;
  final int backRequest;
  @override
  State<PlayBoard> createState() => _Board();
}

class _Board extends State<PlayBoard> {
  web.HTMLIFrameElement? frame;
  late final JSFunction listener = ((web.MessageEvent event) {
    if (frame == null ||
        event.origin != web.window.location.origin ||
        event.source != frame!.contentWindow) {
      return;
    }
    final data = event.data.dartify();
    if (data is String && data.startsWith('play:')) respond(data.substring(5));
  }).toJS;
  Future<void> respond(String data) async {
    final message = await widget.reply(data);
    if (mounted && message.isNotEmpty) {
      frame?.contentWindow?.postMessage(
        message.toJS,
        web.window.location.origin.toJS,
      );
    }
  }

  @override
  void initState() {
    super.initState();
    web.window.addEventListener('message', listener);
  }

  @override
  void didUpdateWidget(PlayBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backRequest != widget.backRequest) {
      frame?.contentWindow?.postMessage(
        'play-back'.toJS,
        web.window.location.origin.toJS,
      );
    }
    frame?.style.pointerEvents = widget.entering ? 'none' : 'auto';
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'iframe',
    onElementCreated: (element) {
      frame = (element as web.HTMLIFrameElement)
        ..title = 'Bulka Игры'
        ..style.border = '0'
        ..src = '/assets/assets/brand/play02.html?v=arena43';
      frame!.style.pointerEvents = widget.entering ? 'none' : 'auto';
    },
  );
}


