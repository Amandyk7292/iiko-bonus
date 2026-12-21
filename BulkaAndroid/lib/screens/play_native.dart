import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
  final controller = WebViewController();
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(PlayBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backRequest != widget.backRequest) {
      controller.runJavaScript('window.requestGameExit()');
    }
  }

  Future<void> load() async {
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.addJavaScriptChannel(
      'BulkaPlay',
      onMessageReceived: (msg) async {
        final response = await widget.reply(msg.message);
        if (mounted && response.isNotEmpty)
          await controller.runJavaScript('window.receivePlay($response)');
      },
    );
    await controller.loadFlutterAsset('assets/brand/play02.html');
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: controller);
}
