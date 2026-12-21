part of '../main.dart';

Widget _lineMark(bool selected) => Container(
  width: 20,
  height: 20,
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    color: selected ? _textDark : Colors.white,
    border: Border.all(color: selected ? _textDark : const Color(0xffdecebc)),
  ),
  child: selected
      ? const Icon(Icons.check_rounded, color: Colors.white, size: 15)
      : null,
);

class _LineSheet extends StatelessWidget {
  const _LineSheet(
    this.title,
    this.rows,
    this.action,
    this.confirm, {
    this.tools,
  });
  final String title, action;
  final List<Widget> rows;
  final Widget? tools;

  final VoidCallback? confirm;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    child: SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .84,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xffe6dcd1),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: _pickupBold.copyWith(fontSize: 21),
                    ),
                  ),
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: _pickupTint,
                      foregroundColor: _textDark,
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(children: [...rows, if (tools != null) tools!]),
                ),
              ),
              const SizedBox(height: 16),
              GradientButton(
                key: const ValueKey('pickup-confirm-choice'),
                height: 54,
                borderRadius: 13,
                shadows: const [],
                borderColor: Colors.transparent,
                gradient: const LinearGradient(
                  colors: [Color(0xffffc638), Color(0xffffc638)],
                ),
                onPressed: confirm,
                child: Text(action, style: _pickupBold.copyWith(fontSize: 15)),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _lineRow({
  Key? key,
  required String title,
  String? sub,
  Widget? leading,
  required bool checked,
  required VoidCallback? tap,
}) => Column(
  children: [
    Semantics(
      selected: checked,
      child: InkWell(
        key: key,
        onTap: tap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Row(
            children: [
              if (leading != null) ...[leading, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: _pickupBold.copyWith(
                        color: checked ? const Color(0xffa74b00) : _textDark,
                        fontSize: leading == null ? 16 : 14,
                      ),
                    ),
                    if (sub != null) Text(sub, style: _pickupCaption),
                  ],
                ),
              ),
              _lineMark(checked),
            ],
          ),
        ),
      ),
    ),
    _pickupDivider,
  ],
);

class _PaymentLines extends StatefulWidget {
  const _PaymentLines(this.data);
  final _CheckoutCardPicker data;
  @override
  State<_PaymentLines> createState() => _PaymentLinesState();
}

class _PaymentLinesState extends State<_PaymentLines> {
  String? pending;
  @override
  Widget build(BuildContext context) {
    final d = widget.data, a = d.personalAccount;
    final wallet = a?['enabled'] == true, cards = d.cardsAvailable == true;
    final selected =
        pending ??
        (d.personalAccountSelected
            ? 'personal-account'
            : d.hostedCardPayment
            ? 'hosted-card'
            : d.newCardSelected
            ? 'new-card'
            : d.selectedId);
    void finish(String id) => Navigator.of(context).pop(id);
    final ids = <String>{};
    Widget item(
      String id,
      String key,
      Widget icon,
      String title,
      String? sub, {
      bool enabled = true,
    }) {
      if (enabled) ids.add(id);
      return _lineRow(
        key: ValueKey('checkout-$key'),
        title: title,
        sub: sub,
        leading: Container(
          width: 48,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _pickupTint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: icon,
        ),
        checked: enabled && selected == id,
        tap: enabled ? () => setState(() => pending = id) : null,
      );
    }

    final rows = <Widget>[
      if (wallet)
        item(
          'personal-account',
          'personal-account',
          const Icon(Icons.account_balance_wallet_outlined),
          _accountText('title'),
          a?['blocked'] == true
              ? _accountText('blocked')
              : _accountMoney(_asDouble(a?['balance'])),
          enabled: a?['blocked'] != true,
        ),
      if (d.personalAccountError != null)
        TextButton(
          onPressed: () => finish('retry-account'),
          child: Text(_accountText('unavailable') + ' · ' + 'retry_btn'.tr),
        ),
      if (d.cardsAvailable == false ||
          d.cardsError != null && d.methods.isEmpty)
        TextButton(
          onPressed: () => finish('retry-cards'),
          child: Text(
            (d.cardsError ?? 'checkout_forte_unavailable'.tr) +
                ' · ' +
                'retry_btn'.tr,
          ),
        ),
      if (d.personalAccountLoading ||
          d.cardsAvailable == null ||
          d.cardsLoading && d.methods.isEmpty)
        const BulkaLoading.wide(),
      if (cards && d.hostedCardPayment)
        item(
          'hosted-card',
          'hosted-payment-choice',
          const Icon(Icons.credit_card_outlined),
          'checkout_card_payment'.tr,
          null,
        ),
      if (cards && !d.hostedCardPayment) ...[
        for (final m in d.methods)
          item(
            m['id'].toString(),
            'saved-card-${m['id']}',
            _CheckoutCardBrand(brand: _asString(m['brand']).toUpperCase()),
            '•••• ${m['lastFour']}',
            [
              _asString(m['brand']).toUpperCase(),
              if (m['isDefault'] == true) 'payment_methods_default'.tr,
            ].where((x) => x.isNotEmpty).join(' · '),
          ),
        if (d.newCardAvailable)
          item(
            'new-card',
            'new-card',
            const Icon(Icons.credit_card_outlined),
            AppLang.current == 'kk' ? 'Басқа карта' : 'Другая карта',
            AppLang.current == 'kk' ? 'Сақталмайды' : 'Без сохранения',
          ),
        if (d.methods.length >= _maximumSavedPaymentMethods)
          const _CheckoutSavedCardsLimitNotice(key: ValueKey('checkout-saved-cards-limit')),
      ],
    ];
    return _LineSheet(
      'checkout_payment_title'.tr,
      rows,
      AppLang.current == 'kk' ? 'Таңдау' : 'Выбрать',
      selected != null && ids.contains(selected)
          ? () => finish(selected)
          : null,
      tools: Wrap(
        alignment: WrapAlignment.center,
        children: [
          if (wallet && a?['blocked'] != true && a?['canTopUp'] != false)
            TextButton.icon(
              key: const ValueKey('checkout-personal-account-topup'),
              onPressed: () => finish('topup'),
              icon: const Icon(Icons.add, size: 17),
              label: Text(
                AppLang.current == 'kk' ? 'Толықтыру' : 'Пополнить счёт',
                style: _pickupBold.copyWith(fontSize: 12),
              ),
            ),
          if (cards &&
              !d.hostedCardPayment &&
              d.methods.length < _maximumSavedPaymentMethods)
            TextButton.icon(
              key: const ValueKey('checkout-add-saved-card'),
              onPressed: () => finish('add'),
              icon: const Icon(Icons.credit_card_outlined, size: 17),
              label: Text(
                AppLang.current == 'kk' ? 'Карта қосу' : 'Добавить карту',
                style: _pickupBold.copyWith(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}
