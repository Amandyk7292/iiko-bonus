part of '../main.dart';

class _FamilyPanel extends StatelessWidget {
  const _FamilyPanel({required this.child, this.padding = 16});
  final Widget child;
  final double padding;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      gradient: BulkaButtonSurface.ivoryGradient,
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: context.bulkaColors.cardBorder,
        width: BulkaStrokes.hairline,
      ),
      boxShadow: BulkaButtonSurface.softShadow,
    ),
    child: child,
  );
}

class _FamilyAvatar extends StatelessWidget {
  const _FamilyAvatar({required this.name, this.child = false});
  final String name;
  final bool child;
  static const double size = 44;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(8),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(17),
      gradient: child
          ? BulkaButtonSurface.goldGradient
          : BulkaButtonSurface.ivoryGradient,
      border: Border.all(
        color: const Color(0xFFE2C995),
        width: BulkaStrokes.hairline,
      ),
      boxShadow: BulkaButtonSurface.softShadow,
    ),
    child: child
        ? Icon(
            Icons.face_rounded,
            size: size * 0.56,
            color: context.bulkaColors.brandBrown,
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              name.trim().isEmpty
                  ? 'B'
                  : name.trim().characters.first.toUpperCase(),
              style: TextStyle(
                fontFamily: _headingFont,
                fontSize: size * 0.42,
                color: context.bulkaColors.brandBrown,
              ),
            ),
          ),
  );
}

class _FamilyOverviewBonus extends StatelessWidget {
  const _FamilyOverviewBonus({required this.balance, this.owner});

  final double balance;
  final String? owner;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF4B2514);
    return Container(
      constraints: const BoxConstraints(minHeight: 180),
      alignment: Alignment.center,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 10, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(23),
        gradient: const LinearGradient(
          colors: [Color(0xFFFFD975), Color(0xFFFFB300)],
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 57,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    BulkaNavIcon(
                      kind: BulkaNavIconKind.family,
                      size: 20,
                      color: context.bulkaColors.brandBrown,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _familyText('sharedBonus'),
                        style: const TextStyle(fontSize: 12, color: ink),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text.rich(
                    TextSpan(
                      text: formatGroupedNumber(balance),
                      children: [
                        TextSpan(
                          text: ' ${_familyText('bonusUnit')}',
                          style: const TextStyle(fontSize: 17),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: _headingFont,
                      fontSize: 29,
                      letterSpacing: -1.1,
                      color: ink,
                    ),
                  ),
                ),
                if (owner?.isNotEmpty == true) ...[
                  const SizedBox(height: 8),
                  Text(
                    owner!,
                    style: const TextStyle(fontSize: 12, color: ink),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            flex: 43,
            child: Image.asset(
              'assets/brand/family_overview.webp',
              height: 154,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _FamilyBonusHero extends StatelessWidget {
  const _FamilyBonusHero({required this.balance});
  final double balance;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: Container(
      decoration: const BoxDecoration(
        gradient: _bulkaGlassGradient,
        image: DecorationImage(
          image: AssetImage('assets/brand/loyalty_background.jpg'),
          fit: BoxFit.cover,
          opacity: 0.4,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BulkaNavIcon(
                kind: BulkaNavIconKind.family,
                size: 22,
                color: context.bulkaColors.brandBrown,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _familyText('sharedBonus'),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${formatGroupedNumber(balance)} ${_familyText('bonusUnit')}',
            style: const TextStyle(
              fontFamily: _headingFont,
              fontSize: 30,
              height: 1.15,
            ),
          ),
        ],
      ),
    ),
  );
}

class _FamilyRoleChip extends StatelessWidget {
  const _FamilyRoleChip(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: context.bulkaColors.brandGold.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, color: context.bulkaColors.brandBrown),
    ),
  );
}

class _FamilyAllowance extends StatelessWidget {
  const _FamilyAllowance({required this.remaining, required this.limit});
  final double remaining;
  final double limit;
  @override
  Widget build(BuildContext context) => _FamilyPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              size: 20,
              color: context.bulkaColors.brandBrown,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _familyText('remainingShort'),
                style: const TextStyle(fontSize: 12),
              ),
            ),
            Text(
              '${formatMoney(remaining)} ₸',
              style: const TextStyle(fontFamily: _headingFont, fontSize: 18),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: limit > 0 ? (remaining / limit).clamp(0, 1) : 0,
            minHeight: 5,
            color: context.bulkaColors.brandGold,
            backgroundColor: context.bulkaColors.disabledSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${_familyText('dailyLimit')}: ${formatMoney(limit)} ₸',
          style: TextStyle(fontSize: 11, color: context.bulkaColors.mutedText),
        ),
      ],
    ),
  );
}

Color _familyCanvas(BuildContext context) => _storefrontBackground;
