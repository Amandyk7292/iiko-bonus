part of '../main.dart';

bool _launchPresented = false;

extension _LaunchOffer on _HomeScreenState {
  Future<void> _checkLaunchOffer() async {
    if (_launchPresented || !mounted || !_feedVisible) return;
    try {
      final data = await widget.api
          ._get('/api/guest/launch-popup')
          .timeout(const Duration(seconds: 6));
      if (!mounted || data['popup'] is! Map || !_feedVisible) return;
      final p = _asMap(data['popup']);
      final prefs = await SharedPreferences.getInstance();
      final key = 'bulka_launch_offer_v1';
      final day = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 5))
          .toIso8601String()
          .substring(0, 10);
      final stamp = '${p['id']}:${p['frequency'] == 'daily' ? day : 'once'}';
      if (p['frequency'] != 'always' && prefs.getString(key) == stamp) return;
      if (!mounted || !_feedVisible) return;
      final photo = NetworkImage(
        optimizedNetworkImageUrl(
          p['image'] as String,
          pixelWidth: 900,
          pixelHeight: 1125,
        ),
      );
      bool failed = false;
      await precacheImage(
        photo,
        context,
        onError: (_, __) {
          failed = true;
        },
      ).timeout(const Duration(seconds: 6));
      if (failed) return;
      for (int n = 0; n < 40; n++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (!mounted || !_feedVisible || _launchPresented) return;
        if (!widget.restoringProfile &&
            ModalRoute.of(context)?.isCurrent == true &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed)
          break;
        if (n == 39) return;
      }
      if (!mounted || _launchPresented || !_feedVisible) return;
      if (p['end'] != null && DateTime.now().millisecondsSinceEpoch >= p['end'])
        return;
      final kk = AppLang.current == 'kk';
      String field(String k) =>
          (kk && (p['kk'][k] as String).isNotEmpty ? p['kk'][k] : p['ru'][k])
              as String;
      final accent = Color(
        0xff000000 + int.parse((p['color'] as String).substring(1), radix: 16),
      );
      _launchPresented = true;
      final sheet = showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 440),
        builder: (ctx) => Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(ctx).height * .91,
          ),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 7, 14, 15),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 11),
                    decoration: BoxDecoration(
                      color: const Color(0xffdedbd6),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(19),
                        child: AspectRatio(
                          aspectRatio: 4 / 5,
                          child: Image(image: photo, fit: BoxFit.cover),
                        ),
                      ),
                      if (field('badge').isNotEmpty)
                        Positioned(
                          left: 14,
                          bottom: 14,
                          right: 14,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                field('badge'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 19,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        top: 7,
                        right: 7,
                        child: IconButton.filled(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black87,
                          ),
                          tooltip: MaterialLocalizations.of(
                            ctx,
                          ).closeButtonTooltip,
                          onPressed: () => Navigator.pop(ctx, false),
                          icon: const Icon(Icons.close),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    field('title'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Color(0xff37251c),
                    ),
                  ),
                  if (field('text').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        field('text'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xff705e52),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                      ),
                      onPressed: () => Navigator.pop(ctx, true),
                      child: Text(
                        field('button'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      unawaited(prefs.setString(key, stamp));
      if (await sheet != true || !mounted) return;
      switch (p['action']) {
        case 'link':
          final url = p['url'] as String;
          final uri = Uri.tryParse(url);
          final id = uri != null && uri.origin == 'https://bulka.com.kz' &&
                  !uri.hasQuery && !uri.hasFragment
              ? productIdFromClientUri(uri)
              : null;
          if (id != null && widget.onOfferProduct != null) {
            widget.onOfferProduct!(id);
          } else {
            await _openHomeBanner(url);
          }
          break;
        case 'pickup':
        case 'delivery':
          await _openBakeryLocations(p['action'] as String);
          break;
        case 'menu':
          widget.onOpenNotificationTab?.call(1);
          break;
      }
    } catch (_) {
      // A promotion must never block the home screen.
    }
  }
}
