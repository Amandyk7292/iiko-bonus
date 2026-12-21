part of '../main.dart';

class ReferralScreen extends StatefulWidget {
  const ReferralScreen({required this.api, super.key});
  final BulkaApiClient api;
  @override
  State<ReferralScreen> createState() => _ReferralScreenState();
}

class _ReferralScreenState extends State<ReferralScreen> {
  late Future<Map<String, dynamic>> _referral;
  @override
  void initState() {
    super.initState();
    _referral = widget.api.getReferral();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _inviteMilk,
    body: SafeArea(
      top: false,
      child: FutureBuilder<Map<String, dynamic>>(
        future: _referral,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Column(
              children: [
                _InviteHeader(),
                Expanded(child: Center(child: BulkaLoading())),
              ],
            );
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Column(
              children: [
                const _InviteHeader(),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'referral_load_error'.tr,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            FilledButton(
                              onPressed: () {
                                final request = widget.api.getReferral();
                                setState(() {
                                  _referral = request;
                                });
                              },
                              child: Text('referral_retry'.tr),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          }
          final referral = snapshot.data!;
          final url = _asString(referral['url']);
          final enabled = referral['enabled'] == true && url.isNotEmpty;
          final deviceReason = _asString(referral['deviceReason']);
          final code = PendingReferral.displayCode(_asString(referral['code']));
          final minimum = _asDouble(referral['min_first_order']);
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: enabled
                            ? const LinearGradient(
                                colors: [Color(0xffffdd7b), _inviteGold],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              )
                            : null,
                        image: enabled
                            ? const DecorationImage(
                                image: AssetImage(
                                  'assets/brand/loyalty_background.jpg',
                                ),
                                fit: BoxFit.cover,
                                opacity: .15,
                              )
                            : null,
                      ),
                      child: Column(
                        children: [
                          const _InviteHeader(),
                          if (enabled) ...[
                            SizedBox(
                              height: 119,
                              width: 212,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  for (final star in const [
                                    (4.0, 57.0, 21.0),
                                    (36.0, 22.0, 10.0),
                                    (171.0, 16.0, 19.0),
                                    (190.0, 85.0, 12.0),
                                  ])
                                    Positioned(
                                      left: star.$1,
                                      top: star.$2,
                                      child: CustomPaint(
                                        size: Size.square(star.$3),
                                        painter: const _InviteSpark(),
                                      ),
                                    ),
                                  Image.asset(
                                    'assets/brand/referral_buns.webp',
                                    height: 103,
                                    excludeFromSemantics: true,
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                              ),
                              child: IntrinsicHeight(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _ReferralMetric(
                                        amount: _asDouble(
                                          referral['reward_referrer'],
                                        ),
                                        label: 'referral_bonus_you'.tr,
                                        hero: true,
                                      ),
                                    ),
                                    const VerticalDivider(
                                      width: 1,
                                      thickness: 1,
                                      color: Color(0x55653200),
                                    ),
                                    Expanded(
                                      child: _ReferralMetric(
                                        amount: _asDouble(
                                          referral['reward_friend'],
                                        ),
                                        label: 'referral_bonus_friend'.tr,
                                        hero: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 34),
                            Container(
                              height: 32,
                              decoration: const BoxDecoration(
                                color: _inviteMilk,
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(32),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (enabled) ...[
                            Text('referral_send_title'.tr, style: _inviteTitle),
                            const SizedBox(height: 17),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: _InviteAction(
                                    label: 'WhatsApp',
                                    color: const Color(0xffe3f5e6),
                                    icon: SvgPicture.asset(
                                      'assets/brand/whatsapp.svg',
                                      width: 30,
                                    ),
                                    onTap: (ctx) =>
                                        _share(ctx, url, whatsApp: true),
                                  ),
                                ),
                                Expanded(
                                  child: _InviteAction(
                                    label: 'referral_link_short'.tr,
                                    tooltip: 'referral_copy_link'.tr,
                                    color: Colors.white,
                                    icon: const Icon(
                                      Icons.link_outlined,
                                      size: 26,
                                    ),
                                    onTap: (ctx) => _copy(
                                      ctx,
                                      url,
                                      'referral_link_copied'.tr,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: _InviteAction(
                                    label: 'referral_share_short'.tr,
                                    tooltip: 'referral_share_link'.tr,
                                    color: _inviteGold,
                                    icon: const Icon(
                                      Icons.ios_share_rounded,
                                      size: 23,
                                    ),
                                    onTap: (ctx) => _share(ctx, url),
                                  ),
                                ),
                              ],
                            ),
                            if (code.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  17,
                                  10,
                                  10,
                                  10,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xfffff3d8),
                                  border: Border.all(
                                    color: const Color(0xffe9c481),
                                  ),
                                  borderRadius: BorderRadius.circular(17),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'reg_invite_code_compact'.tr,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: _inviteMuted,
                                            ),
                                          ),
                                          Text(
                                            code,
                                            style: _inviteTitle.copyWith(
                                              letterSpacing: 1.3,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Material(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      child: IconButton(
                                        tooltip: 'referral_copy_code'.tr,
                                        icon: const Icon(
                                          Icons.copy_rounded,
                                          size: 20,
                                        ),
                                        onPressed: () => _copy(
                                          context,
                                          code,
                                          'referral_code_copied'.tr,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 17),
                            Text(
                              'referral_how_it_works'.tr,
                              style: const TextStyle(
                                fontSize: 13.5,
                                height: 1.5,
                                color: _inviteMuted,
                              ),
                            ),
                            if (minimum > 0)
                              Text(
                                'referral_minimum'.trArgs({
                                  'amount': '${formatMoney(minimum)} ₸',
                                }),
                              ),
                          ] else ...[
                            Text(
                              (deviceReason == 'shared_device'
                                      ? 'referral_device_claimed'
                                      : deviceReason == 'missing_device'
                                      ? 'referral_device_missing'
                                      : 'referral_disabled')
                                  .tr,
                            ),
                            if (deviceReason == 'missing_device')
                              TextButton(
                                onPressed: () {
                                  setState(
                                    () => _referral = widget.api.getReferral(),
                                  );
                                },
                                child: Text('referral_retry'.tr),
                              ),
                          ],
                          const SizedBox(height: 14),
                          _ReferralHistory(api: widget.api),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  Future<void> _copy(BuildContext context, String value, String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } catch (_) {
      message = 'referral_share_error'.tr;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(bulkaSnackBar(content: Text(message)));
  }

  Future<void> _share(
    BuildContext context,
    String url, {
    bool whatsApp = false,
  }) async {
    final text = '${'referral_share_message'.tr}\n$url';
    try {
      if (whatsApp) {
        final uri = Uri.parse(
          'https://wa.me/?text=${Uri.encodeComponent(text)}',
        );
        if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
      } else {
        final box = context.findRenderObject() as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            text: text,
            sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
          ),
        );
        return;
      }
    } catch (_) {
      /* Show a localized failure below. */
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(bulkaSnackBar(content: Text('referral_share_error'.tr)));
  }
}

const _inviteMilk = Color(0xfffcf7ef);
const _inviteGold = Color(0xffffb300);
const _inviteMuted = Color(0xff785d4e);
const _inviteInk = Color(0xff4c2514);
const _inviteTitle = TextStyle(
  color: _inviteInk,
  fontSize: 18,
  fontWeight: FontWeight.w700,
  letterSpacing: -.5,
);

class _InviteHeader extends StatelessWidget {
  const _InviteHeader({this.back});
  final VoidCallback? back;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      10,
      11 + MediaQuery.paddingOf(context).top,
      10,
      11,
    ),
    child: Row(
      children: [
        BackButton(color: _inviteInk,onPressed:back),
        Expanded(
          child: Text(
            'rewards_invite_friend'.tr,
            textAlign: TextAlign.center,
            style: _inviteTitle,
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );
}

class _InviteSpark extends CustomPainter {
  const _InviteSpark();
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 24);
    c.drawPath(
      Path()
        ..moveTo(12, 0)
        ..quadraticBezierTo(13, 11, 24, 12)
        ..quadraticBezierTo(13, 13, 12, 24)
        ..quadraticBezierTo(11, 13, 0, 12)
        ..quadraticBezierTo(11, 11, 12, 0),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_InviteSpark oldDelegate) => false;
}

class _InviteAction extends StatelessWidget {
  const _InviteAction({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.tooltip,
  });
  final String label;
  final String? tooltip;
  final Widget icon;
  final Color color;
  final ValueChanged<BuildContext> onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip ?? label,
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => onTap(context),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(19),
            ),
            child: IconTheme(
              data: const IconThemeData(color: _inviteInk),
              child: icon,
            ),
          ),
          const SizedBox(height: 9),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _inviteInk,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ReferralMetric extends StatelessWidget {
  const _ReferralMetric({
    this.value,
    this.amount,
    required this.label,
    this.hero = false,
  });
  final String? value;
  final double? amount;
  final String label;
  final bool hero;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value ??
              '${amount! % 1 == 0 ? formatGroupedNumber(amount!) : formatMoney(amount!)} ₸',
          style: _inviteTitle.copyWith(fontSize: hero ? 26 : 22),
        ),
      ),
      Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: hero ? 14 : 12,
          color: hero ? _inviteInk : _inviteMuted,
        ),
      ),
    ],
  );
}

class _ReferralHistory extends StatefulWidget {
  const _ReferralHistory({required this.api});
  final BulkaApiClient api;
  @override
  State<_ReferralHistory> createState() => _ReferralHistoryState();
}

class _ReferralHistoryState extends State<_ReferralHistory> {
  Map<String, dynamic>? _history;
  final List<Map<String, dynamic>> _items = [];
  bool _loading = false;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final data = await widget.api.getReferralHistory(
        offset: refresh ? 0 : _items.length,
      );
      if (!mounted) return;
      setState(() {
        _history = data;
        if (refresh) _items.clear();
        _items.addAll(
          (data['items'] is List ? data['items'] as List : []).map(_asMap),
        );
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(child: Text('referral_history'.tr, style: _inviteTitle)),
          if (_history != null)
            IconButton(
              onPressed: _loading ? null : () => _load(refresh: true),
              tooltip: 'referral_refresh'.tr,
              icon: const Icon(Icons.refresh_rounded, size: 20),
            ),
        ],
      ),
      const SizedBox(height: 8),
      if (_history != null) ...[
        DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _ReferralMetric(
                          value: '${_history!['registered'] ?? 0}',
                          label: 'referral_registered_count'.tr,
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: Color(0xffeee3d5),
                      ),
                      Expanded(
                        child: _ReferralMetric(
                          value: '${_history!['purchased'] ?? 0}',
                          label: 'referral_purchased_count'.tr,
                        ),
                      ),
                      const VerticalDivider(
                        width: 1,
                        thickness: 1,
                        color: Color(0xffeee3d5),
                      ),
                      Expanded(
                        child: _ReferralMetric(
                          value:
                              '${formatMoney(_asDouble(_history!['earned']))} ₸',
                          label: 'referral_earned_total'.tr,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_asDouble(_history!['reversed']) > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    'referral_reversed_total'.trArgs({
                      'amount':
                          '${formatMoney(_asDouble(_history!['reversed']))} ₸',
                    }),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (_items.isEmpty && !_loading)
          Padding(
            padding: const EdgeInsets.only(top: 13),
            child: Text(
              'referral_empty'.tr,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: _inviteMuted),
            ),
          ),
        if (_asDouble(_history!['debt']) > 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'referral_debt'.trArgs({
                'amount': formatMoney(_asDouble(_history!['debt'])),
              }),
            ),
          ),
        ..._items.map(
          (item) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'referral_friend_number'.trArgs({
                    'number': '${item['number']}',
                  }),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('referral_status_${_asString(item['status'])}'.tr),
                if (item['purchased'] == true) Text('referral_purchased'.tr),
                if (_asDouble(item['reward']) > 0)
                  Text(
                    'referral_your_reward'.trArgs({
                      'amount': formatMoney(_asDouble(item['reward'])),
                    }),
                  ),
              ],
            ),
          ),
        ),
      ],
      if (_failed) ...[
        Text('referral_load_error'.tr),
        TextButton(
          onPressed: _loading ? null : () => _load(),
          child: Text('referral_retry'.tr),
        ),
      ],
      if (_loading) const Center(child: BulkaLoading()),
      if (!_loading &&
          !_failed &&
          _history != null &&
          _items.length < _asDouble(_history!['registered']))
        TextButton(onPressed: () => _load(), child: Text('referral_more'.tr)),
    ],
  );
}

class _ReferralRegistrationField extends StatefulWidget {
  const _ReferralRegistrationField();
  @override
  State<_ReferralRegistrationField> createState() =>
      _ReferralRegistrationFieldState();
}

class _ReferralRegistrationFieldState
    extends State<_ReferralRegistrationField> {
  final _controller = TextEditingController();
  bool _edited = false;
  @override
  void initState() {
    super.initState();
    PendingReferral.read().then((code) {
      if (mounted && !_edited) {
        _controller.text = PendingReferral.displayCode(code ?? '');
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    key: const ValueKey('registration-referral-code'),
    controller: _controller,
    textCapitalization: TextCapitalization.characters,
    autocorrect: false,
    maxLength: 14,
    decoration: InputDecoration(
      labelText: 'reg_invite_code_compact'.tr,
      counterText: '',
    ),
    onChanged: (value) {
      _edited = true;
      unawaited(PendingReferral.set(value));
    },
  );
}
