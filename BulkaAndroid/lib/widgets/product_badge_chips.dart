part of '../main.dart';

class ProductBadgeChips extends StatelessWidget {
  const ProductBadgeChips({
    required this.badges,
    this.animateHits = true,
    super.key,
  });
  final List<Map<String, dynamic>> badges;
  final bool animateHits;
  static const horizontalPadding = 8.0;
  static const _hitShape = BorderRadius.all(Radius.circular(20));

  static bool isHit(Map<String, dynamic> badge) =>
      !ProductPhotoSticker.isSticker(badge) &&
      '${badge['label'] ?? ''}'.trim().toLowerCase() == 'хит';

  static const textStyle = TextStyle(
    fontFamily: _descriptionFont,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 4,
    runSpacing: 4,
    children: badges
        .where((badge) => !ProductPhotoSticker.isSticker(badge))
        .take(3)
        .map((badge) {
          Color color(String key, Color fallback) {
            final value = '${badge[key] ?? ''}';
            return RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)
                ? Color(0xFF000000 | int.parse(value.substring(1), radix: 16))
                : fallback;
          }

          final hit = isHit(badge);
          final background = color('background', const Color(0xFF782B0E));
          final label = Text(
            '${badge['label'] ?? ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyle.copyWith(color: color('foreground', Colors.white)),
          );
          final chip = Container(
            padding: const EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: background,
              borderRadius: hit ? _hitShape : BorderRadius.circular(10),
              gradient: hit
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.alphaBlend(const Color(0x1FFFDE9C), background),
                        background,
                        Color.alphaBlend(const Color(0x30000000), background),
                      ],
                    )
                  : null,
            ),
            child: label,
          );
          if (!hit) return chip;
          final outlined = DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: const BoxDecoration(
              borderRadius: _hitShape,
              border: Border.fromBorderSide(
                BorderSide(color: Color(0xBFFFCC70), width: 0.8),
              ),
            ),
            child: chip,
          );
          return animateHits && !BulkaMotion.reduced(context)
              ? _CoinTurn(
                  key: const ValueKey('product-hit-sheen'),
                  child: outlined,
                )
              : outlined;
        })
        .toList(),
  );
}

class _CoinTurn extends StatefulWidget {
  const _CoinTurn({super.key, required this.child});
  final Widget child;
  @override
  State<_CoinTurn> createState() => _CoinTurnState();
}

class _CoinTurnState extends State<_CoinTurn>
    with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1540),
  );
  bool _started = false;
  void _firstPaint() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _clock.forward();
    });
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      painter: _CoinStart(_firstPaint),
      child: AnimatedBuilder(
        animation: _clock,
        child: widget.child,
        builder: (_, child) {
          final ms = _clock.value * 1540;
          final turn = Curves.easeInOut.transform((ms / 1050).clamp(0.0, 1.0));
          final shine = Curves.easeInOut.transform(
            ((ms - 620) / 920).clamp(0.0, 1.0),
          );
          final x = 4 * shine - 2;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, -1 / 220)
              ..rotateY(turn == 1 ? 0 : turn * 2 * pi),
            child: ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment(x - 1, -.36),
                end: Alignment(x + 1, .36),
                colors: [
                  Colors.transparent,
                  Colors.white.withValues(alpha: .6 * sin(pi * shine)),
                  Colors.transparent,
                ],
                stops: const [.28, .5, .72],
              ).createShader(rect),
              child: child,
            ),
          );
        },
      ),
    ),
  );
}

class _CoinStart extends CustomPainter {
  const _CoinStart(this.start);
  final VoidCallback start;
  @override
  void paint(Canvas canvas, Size size) {
    if (!size.isEmpty) start();
  }

  @override
  bool shouldRepaint(_CoinStart old) => old.start != start;
}

class ProductPhotoSticker extends StatelessWidget {
  const ProductPhotoSticker({required this.badges, this.size = 52, super.key});
  final List<Map<String, dynamic>> badges;
  final double size;

  static bool isSticker(Map<String, dynamic> badge) =>
      '${badge['imageUrl'] ?? ''}'.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final stickers = badges.where(isSticker);
    if (stickers.isEmpty) return const SizedBox.shrink();
    final sticker = stickers.first;
    final url = '${sticker['imageUrl']}'.trim();
    if (Uri.tryParse(url)?.scheme != 'https') return const SizedBox.shrink();
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final extent = min(size, constraints.maxWidth);
          return Align(
            alignment: Alignment.topLeft,
            widthFactor: 1,
            heightFactor: 1,
            child: SizedBox.square(
              dimension: extent,
              child: _NetworkImage(
                key: ValueKey('product-sticker-${sticker['id'] ?? url}'),
                url: url,
                fit: BoxFit.contain,
                semanticLabel: '${sticker['label'] ?? ''}',
                loadingPlaceholder: const SizedBox.shrink(),
                errorPlaceholder: const SizedBox.shrink(),
                animate: false,
                loadedBuilder: BulkaMotion.reduced(context)
                    ? null
                    : (image) => _CoinTurn(child: image),
              ),
            ),
          );
        },
      ),
    );
  }
}
