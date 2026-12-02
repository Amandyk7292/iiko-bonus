part of '../main.dart';

const _authControlBackground = Color(0xFFF0E9DF);

class _AuthLoginMethodSelector extends StatelessWidget {
  const _AuthLoginMethodSelector({
    required this.admin,
    required this.enabled,
    required this.onChanged,
  });

  final bool admin;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _authControlBackground,
        borderRadius: BorderRadius.circular(BulkaRadii.pill),
      ),
      child: Row(
        children: [
          for (final adminMethod in [false, true]) ...[
            if (adminMethod) const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                button: true,
                selected: admin == adminMethod,
                inMutuallyExclusiveGroup: true,
                child: TextButton(
                  key: ValueKey(
                    adminMethod ? 'auth-method-password' : 'auth-method-phone',
                  ),
                  onPressed: enabled
                      ? () {
                          if (admin != adminMethod) onChanged(adminMethod);
                        }
                      : null,
                  style: TextButton.styleFrom(
                    backgroundColor: admin == adminMethod
                        ? colors.brandBrown
                        : Colors.transparent,
                    disabledBackgroundColor: admin == adminMethod
                        ? _authControlBackground
                        : Colors.transparent,
                    foregroundColor: admin == adminMethod
                        ? Colors.white
                        : colors.brandBrown,
                    disabledForegroundColor: colors.mutedText,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    textStyle: const TextStyle(
                      fontFamily: _headingFont,
                      fontSize: BulkaTypeScale.bodySmall,
                      fontWeight: FontWeight.w700,
                    ),
                    shape: const StadiumBorder(),
                  ),
                  child: Text(
                    (adminMethod ? 'auth_method_password' : 'auth_method_phone')
                        .tr,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

InputDecoration _authInputDecoration({
  required BuildContext context,
  required String label,
  String? prefix,
  String? error,
  IconData? icon,
}) {
  final colors = context.bulkaColors;
  OutlineInputBorder outline(BorderSide side) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(BulkaRadii.pill),
    borderSide: side,
  );
  final restingBorder = outline(
    error == null ? BorderSide.none : BorderSide(color: colors.danger),
  );
  return _inputDecoration(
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
      BorderSide(color: error == null ? colors.brandBrown : colors.danger),
    ),
  );
}

class _AuthSubmitButton extends StatelessWidget {
  const _AuthSubmitButton({
    required this.text,
    required this.onPressed,
    required this.loading,
  });

  final String text;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: colors.brandBrown,
        foregroundColor: Colors.white,
        disabledBackgroundColor: _authControlBackground,
        disabledForegroundColor: colors.mutedText,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: const StadiumBorder(),
        elevation: 0,
        overlayColor: Colors.white,
        textStyle: const TextStyle(
          fontFamily: _headingFont,
          fontWeight: FontWeight.w700,
        ),
      ).copyWith(backgroundBuilder: (context, states, child) => child!),
      child: loading
          ? SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colors.mutedText,
                semanticsLabel: text,
              ),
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
    return Semantics(
      liveRegion: true,
      label: message,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: _authErrorRed.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(BulkaRadii.control),
            border: Border.all(color: _authErrorRed.withValues(alpha: 0.38)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: _authErrorRed, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(
                    color: _authErrorRed,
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
