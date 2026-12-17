part of '../main.dart';

const _authControlBackground = Color(0xFFF0E9DF);

InputDecoration _authInputDecoration({
  Widget? animatedLabel,
  bool outlined = false,
  required BuildContext context,
  required String label,
  String? prefix,
  String? error,
  IconData? icon,
}) {
  final colors = context.bulkaColors;
  OutlineInputBorder outline(BorderSide side) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(outlined ? 30 : BulkaRadii.pill),
    borderSide: side,
  );
  final restingBorder = outline(
    error != null
        ? BorderSide(color: colors.danger)
        : outlined
        ? const BorderSide(color: Color(0xFFE7D9C7))
        : BorderSide.none,
  );
  return _inputDecoration(
    animatedLabel: animatedLabel,
    context: context,
    label: label,
    prefix: prefix,
    error: error,
  ).copyWith(
    fillColor: _authControlBackground,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    prefixIcon: icon == null ? null : Icon(icon, size: 18),
    prefixIconColor: colors.mutedText,
    border: restingBorder,
    enabledBorder: restingBorder,
    disabledBorder: restingBorder,
    focusedBorder: outline(
      BorderSide(
        color: error != null
            ? colors.danger
            : outlined
            ? const Color(0xFFCE8A09)
            : colors.brandBrown,
      ),
    ),
  );
}

Widget _webFieldLabel(String text) => ExcludeSemantics(
  child: Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 14,
        color: _loginMuted,
        fontWeight: FontWeight.w500,
      ),
    ),
  ),
);

InputDecoration _webCredentialDecoration({
  required BuildContext context,
  required String label,
  String? prefix,
  String? error,
  IconData? icon,
}) {
  const border = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(30)),
    borderSide: BorderSide(color: Color(0xFFE7D9C7)),
  );
  return _authInputDecoration(
    context: context,
    label: label,
    prefix: prefix,
    error: error,
    icon: icon,
  ).copyWith(
    filled: true,
    fillColor: Colors.white,
    enabledBorder: border,
    border: border,
    floatingLabelBehavior: FloatingLabelBehavior.never,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    prefixIconConstraints: const BoxConstraints(minHeight: 52, minWidth: 48),
  );
}

class _AuthSubmitButton extends StatelessWidget {
  const _AuthSubmitButton({
    required this.text,
    required this.onPressed,
    required this.loading,
    this.prominent = false,
    this.patterned = false,
  });

  final String text;
  final VoidCallback? onPressed;
  final bool loading;
  final bool prominent;
  final bool patterned;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style:
          FilledButton.styleFrom(
            backgroundColor: prominent
                ? const Color(0xFFFFB300)
                : colors.brandBrown,
            foregroundColor: prominent ? _loginText : Colors.white,
            disabledBackgroundColor: prominent
                ? const Color(0xFFFFE3A6)
                : _authControlBackground,
            disabledForegroundColor: prominent ? _loginMuted : colors.mutedText,
            minimumSize: Size(0, prominent ? 52 : 46),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: const StadiumBorder(),
            elevation: 0,
            overlayColor: Colors.white,
            textStyle: const TextStyle(
              fontFamily: _headingFont,
              fontWeight: FontWeight.w700,
            ),
          ).copyWith(
            backgroundBuilder: patterned && onPressed != null && !loading
                ? _bulkaPrimaryButtonBackground
                : (context, states, child) => child!,
          ),
      child: loading
          ? SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.mutedText,
                semanticsLabel: text,
              ),
            )
          : patterned
          ? Row(
              children: [
                const SizedBox(width: 22),
                Expanded(
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                const Icon(Icons.arrow_forward_rounded, size: 22),
              ],
            )
          : Text(text, textAlign: TextAlign.center),
    );
  }
}

class _AuthStepHeader extends StatelessWidget {
  const _AuthStepHeader({this.step, required this.title, this.subtitle});

  final String? step;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (step != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _authControlBackground,
              borderRadius: BorderRadius.circular(BulkaRadii.pill),
            ),
            child: Text(
              step!,
              style: TextStyle(
                fontFamily: _headingFont,
                color: colors.brandBrown,
                fontSize: BulkaTypeScale.caption,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        Text(
          title,
          style: TextStyle(
            fontFamily: _headingFont,
            color: colors.brandBrown,
            fontSize: BulkaTypeScale.titleLarge,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            style: TextStyle(
              color: colors.mutedText,
              fontSize: BulkaTypeScale.body,
              height: 1.45,
            ),
          ),
        ],
      ],
    );
  }
}

const _authErrorRed = Color(0xFF982A24);

class _InlineAlert extends StatelessWidget {
  const _InlineAlert({required this.message, required this.icon});

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    const errorColor = _authErrorRed;
    return Semantics(
      liveRegion: true,
      label: message,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: errorColor.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(BulkaRadii.control),
            border: Border.all(color: errorColor.withValues(alpha: 0.38)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: errorColor, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: errorColor,
                    fontSize: BulkaTypeScale.bodySmall,
                    height: 1.35,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
