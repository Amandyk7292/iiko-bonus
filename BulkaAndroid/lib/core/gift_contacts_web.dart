import 'package:web/web.dart' as web;
import 'dart:js_interop';

@JS('navigator.contacts')
external _Book? get _contacts;

extension type _Book(JSObject _) implements JSObject {
  external JSPromise<JSArray<_Entry>> select(
    JSArray<JSString> fields,
    JSObject options,
  );
}
extension type _Entry(JSObject _) implements JSObject {
  external JSArray<JSString>? get name;
  external JSArray<JSString>? get tel;
}

bool get available => _contacts != null;

// The browser prompts for permission and only returns the contact chosen by the user.
Future<List<(String, String)>> select() async {
  final entries = await _contacts!
      .select(
        ['name'.toJS, 'tel'.toJS].toJS,
        <String, bool>{'multiple': false}.jsify() as JSObject,
      )
      .toDart;
  return [
    for (final entry in entries.toDart)
      for (final tel in entry.tel?.toDart ?? const <JSString>[])
        (entry.name?.toDart.firstOrNull?.toDart ?? '', tel.toDart),
  ];
}

String? takeGift() {
  try {
    final storage = web.window.sessionStorage;
    final token = storage.getItem('bulka.openGift');
    storage.removeItem('bulka.openGift');
    return token != null && RegExp(r'^[a-f0-9]{32}$').hasMatch(token)
        ? token
        : null;
  } catch (_) {
    return null;
  }
}
