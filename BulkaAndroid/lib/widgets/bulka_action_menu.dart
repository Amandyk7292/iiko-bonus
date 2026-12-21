part of '../main.dart';

class BulkaMenuAction {
  const BulkaMenuAction(
    this.value,
    this.label,
    this.icon, {
    this.destructive = false,
    this.selected = false,
  });
  final String value, label;
  final IconData icon;
  final bool destructive, selected;
}

/// Shared action menu for customers and staff. Flutter owns focus, scrolling,
/// keyboard selection, barrier dismissal and the menu route.
class BulkaActionMenu extends StatelessWidget {
  const BulkaActionMenu({
    super.key,
    required this.actions,
    required this.onSelected,
    this.tooltip,
    this.enabled = true,
    this.icon = Icons.more_horiz_rounded,
    this.caption,
    this.buttonColor,
  });
  final List<BulkaMenuAction> actions;
  final ValueChanged<String> onSelected;
  final Color? buttonColor;
  final String? tooltip, caption;
  final bool enabled;
  final IconData icon;
  static const _ink = Color(0xff512510);
  static const _gold = Color(0xffffefc9);
  static const _danger = Color(0xffb73428);
  static const _style = TextStyle(
    fontFamily: _descriptionFont,
    fontSize: 14,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  @override
  Widget build(BuildContext context) {
    final active = enabled && actions.isNotEmpty;
    final tip = tooltip ?? MaterialLocalizations.of(context).showMenuTooltip;
    void open() => unawaited(_open(context));
    if (caption != null) {
      return Tooltip(
        message: tip,
        child: TextButton.icon(
          onPressed: active ? open : null,
          style: TextButton.styleFrom(
            backgroundColor: _gold,
            foregroundColor: _ink,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            minimumSize: const Size(48, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
          icon: Icon(icon, size: 19),
          label: Text(caption!, style: _style),
        ),
      );
    }
    return IconButton(
      tooltip: tip,
      onPressed: active ? open : null,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
      icon: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: buttonColor ?? _gold,
        ),
        child: SizedBox.square(
          dimension: 39,
          child: Icon(
            icon,
            size: 21,
            color: active ? _ink : const Color(0xffa78a71),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final trigger = context.findRenderObject()! as RenderBox;
    final anchor =
        trigger.localToGlobal(Offset.zero, ancestor: overlay) & trigger.size;
    final safe = MediaQuery.paddingOf(context);
    final scale = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    final width = min(
      max(245.0, scale.scale(245)).clamp(245.0, 330.0),
      max(0.0, overlay.size.width - safe.horizontal - 16),
    );
    if (width < 100) return;
    final heights = <double>[];
    for (final action in actions) {
      final text = TextPainter(
        text: TextSpan(text: action.label, style: _style),
        textScaler: scale,
        textDirection: direction,
      )..layout(maxWidth: width - 87);
      heights.add(max(54.0, text.height.ceilToDouble() + 18));
      text.dispose();
    }
    const gap = 10.0;
    final above = anchor.top - safe.top - gap - 8;
    final below = overlay.size.height - safe.bottom - anchor.bottom - gap - 8;
    final height = heights.fold(16.0, (a, b) => a + b);
    final upwards = height > below && above > below;
    final available = upwards ? above : below;
    final pointed = available >= min(height, 100);
    final visible = pointed ? min(available, height) : height;
    final top = upwards ? anchor.top - gap - visible : anchor.bottom + gap;
    final left = (anchor.center.dx - width + 32).clamp(
      safe.left + 8,
      overlay.size.width - safe.right - width - 8 + .001,
    );
    final position = RelativeRect.fromLTRB(
      left,
      top,
      overlay.size.width - left - width,
      0,
    );
    final chosen = await showMenu<String>(
      context: context,
      position: position,
      shape: _BulkaMenuShape(anchor.center.dx - left, upwards, pointed),
      menuPadding: const EdgeInsets.symmetric(vertical: 8),
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shadowColor: const Color(0x60512911),
      elevation: 7,
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints.tightFor(
        width: width,
      ).copyWith(maxHeight: pointed ? available : double.infinity),
      popUpAnimationStyle: BulkaMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : null,
      items: [
        for (final (i, action) in actions.indexed)
          PopupMenuItem<String>(
            value: action.value,
            height: heights[i],
            padding: EdgeInsets.zero,
            child: _row(action, i, heights[i]),
          ),
      ],
    );
    if (context.mounted && chosen != null) onSelected(chosen);
  }

  Widget _row(BulkaMenuAction action, int index, double height) {
    final color = action.destructive ? _danger : _ink;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (index > 0)
            const PositionedDirectional(
              start: 66,
              end: 20,
              top: 0,
              child: Divider(height: 1, thickness: 1, color: Color(0xfff3e8db)),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 21),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: action.destructive
                        ? const Color(0xffffe9e4)
                        : action.selected
                        ? const Color(0xffffb300)
                        : _gold,
                  ),
                  child: SizedBox.square(
                    dimension: 34,
                    child: Icon(
                      action.selected ? Icons.check_rounded : action.icon,
                      color: color,
                      size: 20,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Semantics(
                    selected: action.selected ? true : null,
                    child: Text(
                      action.label,
                      style: _style.copyWith(color: color),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BulkaMenuShape extends RoundedRectangleBorder {
  const _BulkaMenuShape(this.tip, this.upwards, this.pointed)
    : super(borderRadius: const BorderRadius.all(Radius.circular(24)));
  final double tip;
  final bool upwards, pointed;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final body = super.getOuterPath(rect, textDirection: textDirection);
    if (!pointed || rect.width < 68 || rect.height < 40) return body;
    final x = rect.left + tip.clamp(32.0, rect.width - 32);
    final y = upwards ? rect.bottom : rect.top;
    final d = upwards ? 1.0 : -1.0;
    final pointer = Path()
      ..moveTo(x - 11, y - d)
      ..lineTo(x - 2.5, y + 7 * d)
      ..quadraticBezierTo(x, y + 9.5 * d, x + 2.5, y + 7 * d)
      ..lineTo(x + 11, y - d)
      ..close();
    return Path.combine(PathOperation.union, body, pointer);
  }

  @override
  bool operator ==(Object other) =>
      other is _BulkaMenuShape &&
      other.tip == tip &&
      other.upwards == upwards &&
      other.pointed == pointed;
  @override
  int get hashCode => Object.hash(tip, upwards, pointed);
}
