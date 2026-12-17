part of '../main.dart';

// The wheels edit wall-clock components. Translate to a UTC instant only when
// the customer has selected both the day and time.
const _giftZones = <int, String>{
  5: 'Астана',
  3: 'Москва',
  4: 'Дубай',
  6: 'Бишкек',
  0: 'UTC',
};
DateTime _giftWallNow(int zone) =>
    DateTime.now().toUtc().add(Duration(hours: zone));
String _giftZoneName(int offset) =>
    offset == 0 ? 'UTC (GMT)' : '${_giftZones[offset]} (GMT+$offset)';
String _giftNumber(int n) => n.toString().padLeft(2, '0');
String _giftClock(DateTime value) =>
    '${_giftNumber(value.hour)}:${_giftNumber(value.minute)}';
String _giftMonth(int month) => _st(
  'января февраля марта апреля мая июня июля августа сентября октября ноября декабря',
  'қаңтар ақпан наурыз сәуір мамыр маусым шілде тамыз қыркүйек қазан қараша желтоқсан',
).split(' ')[month - 1];
String _giftDay(DateTime date) => _st(
  '${date.day} ${_giftMonth(date.month)} ${date.year} г.',
  '${date.year} ж. ${date.day} ${_giftMonth(date.month)}',
);

class _GiftWheels extends StatefulWidget {
  const _GiftWheels(this.value, this.zone, {required this.time});
  final DateTime value;
  final int zone;
  final bool time;
  @override
  State<_GiftWheels> createState() => _GiftWheelsState();
}

class _GiftWheelsState extends State<_GiftWheels> {
  late final DateTime now = _giftWallNow(widget.zone);
  late final first = DateTime.utc(now.year, now.month, now.day);
  late final last = first.add(const Duration(days: 365));
  late final start = widget.value.isBefore(first) ? first : widget.value;
  late int year = start.year,
      month = start.month,
      day = start.day,
      hour = start.hour,
      minute = start.minute;
  int get count => DateTime.utc(year, month + 1, 0).day;
  DateTime get value => DateTime.utc(year, month, day, hour, minute);
  late final wheels = [
    for (final initial
        in widget.time
            ? [hour, minute]
            : [day - 1, month - 1, year - first.year])
      FixedExtentScrollController(initialItem: initial),
  ];
  @override
  void dispose() {
    for (final wheel in wheels) {
      wheel.dispose();
    }
    super.dispose();
  }

  Widget wheel(
    int column,
    int length,
    String Function(int) title,
    ValueChanged<int> change, {
    int flex = 1,
  }) => Expanded(
    flex: flex,
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(
        context,
      ).copyWith(dragDevices: ui.PointerDeviceKind.values.toSet()),
      child: CupertinoPicker(
        itemExtent: 34,
        diameterRatio: 1.22,
        squeeze: 1.12,
        scrollController: wheels[column],
        selectionOverlay: null,
        onSelectedItemChanged: (i) {
          setState(() {
            change(i);
            if (!widget.time && day > count) {
              day = count;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && wheels.first.hasClients)
                  wheels.first.jumpToItem(day - 1);
              });
            }
          });
        },
        children: [
          for (int i = 0; i < length; i++)
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  title(i),
                  style: _giftBody.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final date = DateTime.utc(year, month, day);
    final valid = widget.time
        ? value.isAfter(_giftWallNow(widget.zone))
        : !date.isBefore(first) && !date.isAfter(last);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 195,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                height: 34,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: const Color(0xffffebbe),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: widget.time ? 76 : 34,
                ),
                child: Row(
                  children: widget.time
                      ? [
                          wheel(0, 24, _giftNumber, (n) => hour = n),
                          wheel(1, 60, _giftNumber, (n) => minute = n),
                        ]
                      : [
                          wheel(
                            0,
                            count,
                            (i) => '${i + 1}',
                            (n) => day = n + 1,
                            flex: 3,
                          ),
                          wheel(
                            1,
                            12,
                            (i) {
                              final m = _giftMonth(i + 1);
                              return m[0].toUpperCase() + m.substring(1);
                            },
                            (n) => month = n + 1,
                            flex: 6,
                          ),
                          wheel(
                            2,
                            last.year - first.year + 1,
                            (i) => '${first.year + i}',
                            (i) => year = first.year + i,
                            flex: 4,
                          ),
                        ],
                ),
              ),
            ],
          ),
        ),
        if (!valid)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              widget.time
                  ? 'gift_future_time'.tr
                  : _st(
                      'Выберите дату в ближайшие 365 дней.',
                      'Келесі 365 күн ішінде күн таңдаңыз.',
                    ),
              style: _giftCaption,
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: _GiftActionButton(
            _st('Выбрать', 'Таңдау'),
            valid ? () => Navigator.pop(context, value) : null,
          ),
        ),
      ],
    );
  }
}
