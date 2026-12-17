part of '../main.dart';

class _CheckoutSteps extends StatelessWidget {
  const _CheckoutSteps({
    required this.addressComplete,
    required this.timeComplete,
  });

  final bool addressComplete;
  final bool timeComplete;

  @override
  Widget build(BuildContext context) {
    // Selecting a card or an account does not confirm an actual payment.
    final completed = [addressComplete, timeComplete, false];
    final firstPending = completed.indexWhere((value) => !value);
    final activeIndex = firstPending < 0 ? completed.length - 1 : firstPending;
    final labels = [
      'checkout_step_address'.tr,
      'checkout_step_time'.tr,
      'checkout_step_payment'.tr,
    ];
    final colors = context.bulkaColors;
    return Semantics(
      key: const ValueKey('checkout-steps'),
      container: true,
      label: labels.join(' → '),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(BulkaRadii.card),
          border: Border.all(
            color: colors.cardBorder,
            width: BulkaStrokes.hairline,
          ),
          boxShadow: BulkaShadows.card,
        ),
        child: Row(
          children: [
            for (var index = 0; index < labels.length; index++) ...[
              Expanded(
                child: _CheckoutStepItem(
                  index: index,
                  label: labels[index],
                  completed: completed[index],
                  active: index == activeIndex,
                ),
              ),
              if (index < labels.length - 1)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.mutedText,
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckoutStepItem extends StatelessWidget {
  const _CheckoutStepItem({
    required this.index,
    required this.label,
    required this.completed,
    required this.active,
  });

  final int index;
  final String label;
  final bool completed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = context.bulkaColors;
    final emphasized = completed || active;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          key: ValueKey('checkout-step-${index + 1}'),
          duration: BulkaMotion.duration(context, BulkaMotion.fast),
          width: 30,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: completed
                ? colors.brandBrown
                : active
                ? colors.brandGold
                : colors.disabledSurface,
            border: Border.all(
              color: emphasized ? colors.brandBrown : colors.cardBorder,
              width: BulkaStrokes.hairline,
            ),
          ),
          child: completed
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
              : Text(
                  '${index + 1}',
                  style: TextStyle(
                    color: emphasized ? colors.brandBrown : colors.mutedText,
                    fontFamily: _headingFont,
                    fontSize: BulkaTypeScale.caption,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: emphasized ? colors.brandBrown : colors.mutedText,
            fontSize: BulkaTypeScale.caption,
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _CheckoutTimeSheet extends StatefulWidget {
  final bool lines; const _CheckoutTimeSheet({this.lines=false,required this.slots, this.selectedValue});

  final List<_PickupSlot> slots;
  final String? selectedValue;

  @override
  State<_CheckoutTimeSheet> createState() => _CheckoutTimeSheetState();
}

class _CheckoutTimeSheetState extends State<_CheckoutTimeSheet> {
  late int _index;
  late final FixedExtentScrollController _controller;

  @override
  void initState() {
    super.initState();
    final selected = widget.slots.indexWhere(
      (slot) => slot.value == widget.selectedValue,
    );
    _index = selected < 0 ? 0 : selected;
    _controller = FixedExtentScrollController(initialItem: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if(widget.lines)return _LineSheet('checkout_choose_time'.tr,[
      for(var i=0;i<widget.slots.length;i++)_lineRow(title:widget.slots[i].label,checked:i==_index,tap:()=>setState(()=>_index=i)),
    ],'continue_btn'.tr,()=>Navigator.pop(context,widget.slots[_index]));
    return Container(
      height: min(MediaQuery.sizeOf(context).height * 0.68, 570),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        18 + BulkaLayout.safeBottomInset(context),
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(BulkaRadii.sheet),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: _almond,
              borderRadius: BorderRadius.circular(BulkaRadii.small),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'checkout_choose_time'.tr,
            style: const TextStyle(
              fontFamily: _headingFont,
              fontSize: BulkaTypeScale.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: ListWheelScrollView.useDelegate(
              controller: _controller,
              itemExtent: 64,
              diameterRatio: 2.4,
              perspective: 0.002,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (index) => setState(() => _index = index),
              childDelegate: ListWheelChildBuilderDelegate(
                childCount: widget.slots.length,
                builder: (context, index) {
                  final selected = index == _index;
                  final slot = widget.slots[index];
                  return AnimatedContainer(
                    duration: BulkaMotion.duration(context, BulkaMotion.fast),
                    alignment: Alignment.center,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: selected
                          ? const Color(0xFFF2F2F4)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(BulkaRadii.control),
                    ),
                    child: Text(
                      slot.label,
                      style: TextStyle(
                        color: selected
                            ? _textDark
                            : _textDark.withValues(alpha: 0.28),
                        fontSize: selected ? 20 : 17,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          const Divider(height: 1),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: GradientButton(
              onPressed: () => Navigator.pop(context, widget.slots[_index]),
              child: Text(
                'continue_btn'.tr,
                style: const TextStyle(
                  fontFamily: _headingFont,
                  color: Colors.white,
                  fontSize: BulkaTypeScale.body,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckoutLabel extends StatelessWidget {
  const _CheckoutLabel(this.text, {this.required = false});

  final String text;
  final bool required;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: text,
        children: [
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: _errorRed, fontFamily: _descriptionFont),
            ),
        ],
      ),
      style: const TextStyle(
        fontFamily: _headingFont,
        fontSize: BulkaTypeScale.body,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _CheckoutField extends StatelessWidget {
  const _CheckoutField({
    required this.label,
    required this.icon,
    required this.onTap,
    this.loading = false,
    this.readOnly = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool loading;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: readOnly ? const Color(0xFFF7F5F4) : Colors.white,
      borderRadius: BorderRadius.circular(BulkaRadii.control),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(BulkaRadii.control),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 62),
          child: Ink(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(BulkaRadii.control),
              border: Border.all(
                color: context.bulkaColors.cardBorder,
                width: BulkaStrokes.hairline,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: BulkaTypeScale.body),
                  ),
                ),
                const SizedBox(width: 12),
                if (loading)
                  const SizedBox(
                    key: ValueKey('checkout-field-loading'),
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.2),
                  )
                else
                  Icon(icon, color: _textDark.withValues(alpha: 0.72)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
