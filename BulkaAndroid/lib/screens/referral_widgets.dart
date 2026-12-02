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
    backgroundColor: _storefrontBackground,
    appBar: AppBar(
      backgroundColor: _storefrontBackground,
      title: Text('rewards_invite_friend'.tr),
    ),
    body: FutureBuilder<Map<String, dynamic>>(
      future: _referral,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError || snapshot.data == null) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('referral_load_error'.tr, textAlign: TextAlign.center),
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
          );
        }
        final referral = snapshot.data!;
        final url = _asString(referral['url']);
        final enabled = referral['enabled'] == true && url.isNotEmpty;
        final deviceReason = _asString(referral['deviceReason']);
        final code = PendingReferral.displayCode(_asString(referral['code']));
        final minimum = _asDouble(referral['min_first_order']);
        final colors = context.bulkaColors;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                if (enabled) ...[
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEAC7),
                      borderRadius: BorderRadius.circular(BulkaRadii.card),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Image.asset(
                              'assets/brand/referral_gift.webp',
                              width: 76,
                              height: 64,
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'referral_both_earn'.tr,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _ReferralMetric(
                                value:
                                    '${formatMoney(_asDouble(referral['reward_referrer']))} ₸',
                                label: 'referral_bonus_you'.tr,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _ReferralMetric(
                                value:
                                    '${formatMoney(_asDouble(referral['reward_friend']))} ₸',
                                label: 'referral_bonus_friend'.tr,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'referral_how_it_works'.tr,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (minimum > 0) ...[
                          const SizedBox(height: 4),
                          Text(
                            'referral_minimum'.trArgs({
                              'amount': '${formatMoney(minimum)} ₸',
                            }),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _ReferralPanel(
                    child: Column(
                      children: [
                        _ReferralCopyRow(
                          icon: Icons.link_outlined,
                          label: 'referral_your_link'.tr,
                          value: url,
                          tooltip: 'referral_copy_link'.tr,
                          confirmation: 'referral_link_copied'.tr,
                        ),
                        if (code.isNotEmpty) ...[
                          Divider(
                            height: 1,
                            indent: 14,
                            endIndent: 14,
                            color: colors.cardBorder,
                          ),
                          _ReferralCopyRow(
                            icon: Icons.badge_outlined,
                            label: 'reg_invite_code_compact'.tr,
                            value: code,
                            tooltip: 'referral_copy_code'.tr,
                            confirmation: 'referral_code_copied'.tr,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ReferralShareButton(url: url),
                ] else ...[
                  _ReferralPanel(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        (deviceReason == 'shared_device'
                                ? 'referral_device_claimed'
                                : deviceReason == 'missing_device'
                                ? 'referral_device_missing'
                                : 'referral_disabled')
                            .tr,
                      ),
                    ),
                  ),
                  if (deviceReason == 'missing_device')
                    TextButton(
                      onPressed: () {
                        final request = widget.api.getReferral();
                        setState(() => _referral = request);
                      },
                      child: Text('referral_retry'.tr),
                    ),
                ],
                const SizedBox(height: 20),
                _ReferralHistory(api: widget.api),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ReferralPanel extends StatelessWidget {
  const _ReferralPanel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.bulkaColors.surfaceCream,
      borderRadius: BorderRadius.circular(BulkaRadii.card),
    ),
    child: child,
  );
}

class _ReferralMetric extends StatelessWidget {
  const _ReferralMetric({required this.value, required this.label});
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: Theme.of(context).textTheme.titleLarge),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _ReferralCopyRow extends StatelessWidget {
  const _ReferralCopyRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.tooltip,
    required this.confirmation,
  });
  final IconData icon;
  final String label;
  final String value;
  final String tooltip;
  final String confirmation;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          Icon(icon, size: 20, color: colors.brandBrown),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: colors.mutedText),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: tooltip,
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(bulkaSnackBar(content: Text(confirmation)));
              }
            },
          ),
        ],
      ),
    );
  }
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
          Expanded(
            child: Text(
              'referral_history'.tr,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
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
        _ReferralPanel(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _ReferralMetric(
                        value: '${_history!['registered'] ?? 0}',
                        label: 'referral_registered_count'.tr,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReferralMetric(
                        value: '${_history!['purchased'] ?? 0}',
                        label: 'referral_purchased_count'.tr,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ReferralMetric(
                        value:
                            '${formatMoney(_asDouble(_history!['earned']))} ₸',
                        label: 'referral_earned_total'.tr,
                      ),
                    ),
                  ],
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
                if (_items.isEmpty && !_loading) ...[
                  Divider(height: 24, color: context.bulkaColors.cardBorder),
                  Text(
                    'referral_empty'.tr,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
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
      if (_loading) const Center(child: CircularProgressIndicator()),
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

class _ReferralShareButton extends StatelessWidget {
  const _ReferralShareButton({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    icon: const Icon(Icons.ios_share_rounded, size: 20),
    onPressed: url.isEmpty
        ? null
        : () async {
            final box = context.findRenderObject() as RenderBox?;
            try {
              await SharePlus.instance.share(
                ShareParams(
                  text: '${'referral_share_message'.tr}\n$url',
                  sharePositionOrigin: box == null
                      ? null
                      : box.localToGlobal(Offset.zero) & box.size,
                ),
              );
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  bulkaSnackBar(content: Text('referral_share_error'.tr)),
                );
              }
            }
          },
    label: Text('referral_share_link'.tr),
  );
}
