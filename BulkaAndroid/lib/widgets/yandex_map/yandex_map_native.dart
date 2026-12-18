import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'yandex_map_types.dart';

class YandexMapView extends StatefulWidget {
  const YandexMapView({
    required this.controller,
    required this.center,
    required this.selectedPoint,
    required this.zoom,
    required this.branches,
    required this.semanticLabel,
    required this.unavailableLabel,
    this.cityLabel,
    this.onCityTap,
    this.onLocateTap,
    this.viewerLocation,
    this.onBranchTap,
    this.directoryMode = false,
    this.trackingPoints = const [],
    this.overlayControls = false,
    this.language = 'ru',
    this.onTap,
    this.onCameraChanged,
    this.interactive = true,
    super.key,
  });

  final YandexMapController controller;
  final LatLng center;
  final LatLng? selectedPoint;
  final double zoom;
  final List<YandexMapBranch> branches;
  final String semanticLabel;
  final String unavailableLabel;
  final YandexMapTap? onTap;
  final YandexCameraChanged? onCameraChanged;
  final bool interactive;
  final String? cityLabel;
  final VoidCallback? onCityTap;
  final VoidCallback? onLocateTap;
  final LatLng? viewerLocation;
  final bool directoryMode;
  final List<YandexTrackingPoint> trackingPoints;
  final bool overlayControls;
  final String language;
  final ValueChanged<String>? onBranchTap;

  @override
  State<YandexMapView> createState() => _YandexMapViewState();
}

class _YandexMapViewState extends State<YandexMapView> {
  static const _directoryBackground = Color(0xFFF5EEE2);
  static final _mapGestures = <Factory<OneSequenceGestureRecognizer>>{
    Factory<EagerGestureRecognizer>(EagerGestureRecognizer.new),
  };

  WebViewController? _webController;
  bool _ready = false;

  Uri get _uri {
    final mode = widget.trackingPoints.isNotEmpty
        ? 'tracking'
        : widget.directoryMode
        ? 'directory'
        : 'customer';
    return Uri.parse(yandexMapUrl).replace(
      queryParameters: {
        'lang': widget.language,
        'mode': mode,
        if (mode == 'directory') 'prepare': '1',
      },
    );
  }

  Color get _background =>
      widget.directoryMode ? _directoryBackground : Colors.white;

  @override
  void initState() {
    super.initState();
    try {
      _webController = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(_background)
        ..addJavaScriptChannel(
          'BulkaMap',
          onMessageReceived: (message) => _receive(message.message),
        )
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageStarted: (_) => _ready = false,
            onNavigationRequest: (request) =>
                request.url.startsWith(yandexMapUrl)
                ? NavigationDecision.navigate
                : NavigationDecision.prevent,
          ),
        )
        ..loadRequest(_uri);
    } catch (_) {
      _webController = null;
    }
    widget.controller.addListener(_sendCommand);
  }

  @override
  void didUpdateWidget(covariant YandexMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.directoryMode != widget.directoryMode) {
      _webController?.setBackgroundColor(_background);
    }
    if (oldWidget.language != widget.language ||
        oldWidget.directoryMode != widget.directoryMode ||
        oldWidget.trackingPoints.isEmpty != widget.trackingPoints.isEmpty) {
      _ready = false;
      _webController?.loadRequest(_uri);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_sendCommand);
      widget.controller.addListener(_sendCommand);
    }
    _sendState();
  }

  void _receive(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return;
    final payload = Map<String, dynamic>.from(decoded);
    if (payload['type'] == 'ready') {
      _ready = true;
      _sendState();
    }
    if (payload['type'] == 'city') widget.onCityTap?.call();
    if (payload['type'] == 'locate') widget.onLocateTap?.call();
    if (payload['type'] == 'branch' && payload['id'] is String) {
      widget.onBranchTap?.call(payload['id'] as String);
    }
    if (payload['type'] == 'point') {
      final latitude = (payload['latitude'] as num?)?.toDouble();
      final longitude = (payload['longitude'] as num?)?.toDouble();
      if (latitude != null && longitude != null) {
        widget.onTap?.call(LatLng(latitude, longitude));
      }
    }
    if (payload['type'] == 'camera') {
      final latitude = (payload['latitude'] as num?)?.toDouble();
      final longitude = (payload['longitude'] as num?)?.toDouble();
      final zoom = (payload['zoom'] as num?)?.toDouble();
      if (latitude != null && longitude != null && zoom != null) {
        widget.onCameraChanged?.call(LatLng(latitude, longitude), zoom);
      }
    }
  }

  Map<String, Object?> _statePayload() => {
    'type': 'state',
    'cityLabel': widget.cityLabel,
    if (widget.directoryMode) ...{
      'showLocate': widget.onLocateTap != null,
      'viewerLocation': widget.viewerLocation == null
          ? null
          : [widget.viewerLocation!.latitude, widget.viewerLocation!.longitude],
      'reduceMotion': MediaQuery.maybeOf(context)?.disableAnimations ?? false,
    },
    'mode': widget.trackingPoints.isNotEmpty
        ? 'tracking'
        : widget.directoryMode
        ? 'directory'
        : widget.interactive
        ? 'customer'
        : 'preview',
    // Native Flutter draws accessible map controls above the WebView. Hide
    // the HTML controls to prevent duplicated zoom/location buttons.
    'showControls': widget.directoryMode || (widget.trackingPoints.isNotEmpty && !widget.overlayControls),
    'trackingPoints': widget.trackingPoints
        .map((point) => point.toPayload())
        .toList(),
    'center': [widget.center.latitude, widget.center.longitude],
    'selected': widget.selectedPoint == null
        ? null
        : [widget.selectedPoint!.latitude, widget.selectedPoint!.longitude],
    'zoom': widget.zoom,
    'branches': widget.branches.map((branch) => branch.toPayload()).toList(),
  };

  Future<void> _post(Map<String, Object?> payload) async {
    final controller = _webController;
    if (controller == null) return;
    final encoded = jsonEncode(jsonEncode(payload));
    await controller.runJavaScript(
      'window.postMessage($encoded, window.location.origin);',
    );
  }

  void _sendState() {
    if (_ready) _post(_statePayload());
  }

  void _sendCommand() {
    final command = widget.controller.command;
    if (_ready && command != null) {
      _post({'type': command.type, ...command.payload});
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_sendCommand);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _webController;
    if (controller != null) {
      return Semantics(
        label: widget.semanticLabel,
        child: IgnorePointer(
          ignoring: widget.directoryMode && !widget.interactive,
          child: WebViewWidget(
            controller: controller,
            gestureRecognizers:
                widget.interactive &&
                    (widget.directoryMode || widget.trackingPoints.isNotEmpty)
                ? _mapGestures
                : const {},
          ),
        ),
      );
    }
    return Material(
      key: const ValueKey('yandex-map-fallback'),
      color: _background,
      child: Column(
        children: [
          if (widget.cityLabel != null)
            TextButton(
              onPressed: widget.onCityTap,
              child: Text(widget.cityLabel!),
            ),
          Expanded(
            child: InkWell(
              onTap: widget.interactive
                  ? () => widget.onTap?.call(widget.center)
                  : null,
              child: Semantics(
                label: widget.unavailableLabel,
                child: Center(
                  child: Icon(
                    Icons.map_outlined,
                    size: 42,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
