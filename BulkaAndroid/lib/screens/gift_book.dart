part of '../main.dart';

typedef _GiftContact = (String, String);

String? _giftPhone(String raw) {
  if (RegExp(r'[^\d() +.\s-]').hasMatch(raw)) return null;
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 10) return '+7$digits';
  if (digits.length == 11 && (digits.startsWith('7') || digits.startsWith('8')))
    return '+7${digits.substring(1)}';
  return null;
}

String _giftPhoneLabel(String value) => value.length != 12
    ? value
    : '+7 ${value.substring(2, 5)}-${value.substring(5, 8)}-${value.substring(8, 10)}-${value.substring(10)}';

// Parse only names and phone numbers from a file explicitly selected on the device.
Iterable<_GiftContact> _giftVcards(String text) sync* {
  String name = '';
  final numbers = <String>[];
  for (final row
      in text.replaceAll(RegExp(r'\r?\n[ \t]'), '').split(RegExp(r'\r?\n'))) {
    final sep = row.indexOf(':');
    if (sep < 0) continue;
    final key = row
        .substring(0, sep)
        .split(';')
        .first
        .split('.')
        .last
        .toUpperCase();
    final value = row.substring(sep + 1).trim();
    if (key == 'FN') name = value.replaceAll(r'\,', ',');
    if (key == 'TEL')
      numbers.add(
        value.replaceFirst(RegExp('^tel:', caseSensitive: false), ''),
      );
    if (key == 'END' && value.toUpperCase() == 'VCARD') {
      for (final number in numbers) {
        yield (name, number);
      }
      name = '';
      numbers.clear();
    }
  }
}

class _GiftBook extends StatefulWidget {
  const _GiftBook(this.contacts);
  final List<_GiftContact> contacts;
  @override
  State<_GiftBook> createState() => _GiftBookState();
}

class _GiftBookState extends State<_GiftBook> {
  final _query = TextEditingController();
  bool _reading = false;
  String? _error;
  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _choose(_GiftContact record) => Navigator.pop(context, record);

  Future<void> _read({required bool device}) async {
    if (_reading) return;
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      Iterable<_GiftContact> results;
      if (device) {
        results = await gift_contacts.select();
      } else {
        final file = await file_selector.openFile(
          acceptedTypeGroups: const [
            file_selector.XTypeGroup(
              label: 'vCard',
              extensions: ['vcf', 'vcard'],
              mimeTypes: ['text/vcard', 'text/x-vcard'],
              uniformTypeIdentifiers: ['public.vcard'],
            ),
          ],
        );
        if (file == null) return;
        if (await file.length() > 2000000) throw const FormatException();
        results = _giftVcards(await file.readAsString());
      }
      if (!mounted) return;
      final valid = <String, String>{};
      for (final (name, number) in results) {
        final value = _giftPhone(number);
        if (value != null)
          valid[value] = name.trim().characters.take(160).toString();
      }
      if (valid.isEmpty) {
        _error = _st(
          'Не нашли номер с кодом +7. Введите номер вручную.',
          '+7 коды бар нөмір табылмады. Нөмірді қолмен енгізіңіз.',
        );
        return;
      }
      _query.clear();
      widget.contacts.removeWhere((c) => valid.containsKey(c.$2));
      widget.contacts.addAll(valid.entries.map((e) => (e.value, e.key)));
      widget.contacts.sort(
        (a, b) => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()),
      );
      if (valid.length == 1) _choose((valid.values.first, valid.keys.first));
    } catch (_) {
      _error = _st(
        'Контакт не выбран. Можно ввести номер вручную.',
        'Контакт таңдалмады. Нөмірді қолмен енгізуге болады.',
      );
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim();
    final typed = _giftPhone(q);
    final digits = q.replaceAll(RegExp(r'\D'), '');
    final people = widget.contacts
        .where(
          (c) =>
              q.isEmpty ||
              c.$1.toLowerCase().contains(q.toLowerCase()) ||
              (digits.isNotEmpty && c.$2.contains(digits)) ||
              c.$2 == typed,
        )
        .toList();
    String letter(int i) => people[i].$1.isEmpty
        ? '#'
        : people[i].$1.characters.first.toUpperCase();
    return Scaffold(
      backgroundColor: _giftSurface,
      body: SafeArea(
        child: Column(
          children: [
            _GiftHeader(
              _st('телефонная книга', 'телефон кітапшасы'),
              back: () => Navigator.pop(context),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: TextField(
                controller: _query,
                style: _giftBody,
                cursorColor: _giftInk,
                keyboardType: widget.contacts.isEmpty
                    ? TextInputType.phone
                    : TextInputType.text,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (typed != null) _choose(('', typed));
                },
                onChanged: (_) => setState(() => _error = null),
                decoration: _giftUnderline(
                  widget.contacts.isEmpty
                      ? _st(
                          'введите номер телефона',
                          'телефон нөмірін енгізіңіз',
                        )
                      : _st(
                          'введите имя или номер',
                          'атын немесе нөмірін енгізіңіз',
                        ),
                  suffix: q.isEmpty
                      ? const Icon(
                          Icons.search_rounded,
                          size: 21,
                          color: _giftHint,
                        )
                      : IconButton(
                          onPressed: () => setState(_query.clear),
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: _giftHint,
                          ),
                        ),
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
                itemCount: people.length + 1,
                itemBuilder: (_, i) {
                  if (i == 0)
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (typed != null)
                          _GiftLine(
                            _giftPhoneLabel(typed),
                            () => _choose(('', typed)),
                            icon: Icons.check_rounded,
                          )
                        else if (q.isNotEmpty && people.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Text(
                              _st(
                                'Введите номер в формате +7 700 000 00 00',
                                'Нөмір пішімі +7 700 000 00 00',
                              ),
                              style: _giftCaption,
                            ),
                          ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(_error!, style: _giftCaption),
                          ),
                        if (_reading)
                          const LinearProgressIndicator(color: _giftInk)
                        else if (q.isEmpty) ...[
                          if (gift_contacts.available)
                            _GiftLine(
                              _st(
                                'Выбрать из контактов',
                                'Контактілерден таңдау',
                              ),
                              () => _read(device: true),
                              icon: Icons.person_outline_rounded,
                            ),
                          _GiftLine(
                            _st(
                              'Открыть контакт из файла .vcf',
                              'Контактіні .vcf файлынан ашу',
                            ),
                            () => _read(device: false),
                            icon: Icons.add_rounded,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              _st(
                                'Список остаётся на устройстве. Bulka получит данные выбранного получателя при оплате.',
                                'Тізім құрылғыда қалады. Төлем кезінде Bulka таңдалған алушының деректерін алады.',
                              ),
                              style: _giftCaption,
                            ),
                          ),
                        ],
                      ],
                    );
                  final j = i - 1;
                  final (name, number) = people[j];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (j == 0 || letter(j) != letter(j - 1))
                        Padding(
                          padding: const EdgeInsets.only(top: 20, bottom: 8),
                          child: Text(
                            letter(j),
                            style: _giftHeading.copyWith(fontSize: 24),
                          ),
                        ),
                      InkWell(
                        onTap: () => _choose(people[j]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 17,
                                backgroundColor: const Color(0xffffebbe),
                                child: Text(letter(j), style: _giftBody),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (name.isNotEmpty)
                                      Text(
                                        name,
                                        style: _giftBody,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    Text(
                                      _giftPhoneLabel(number),
                                      style: _giftCaption.copyWith(
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (typed != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: _GiftActionButton(
                  _st('Выбрать', 'Таңдау'),
                  () => _choose(('', typed)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
