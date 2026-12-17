import 'dart:js_interop';
import 'package:web/web.dart' as web;

Future<void> display(String title, String body, String? id, String link) async {
  if (web.Notification.permission != 'granted') return;
  final registrations = await web.window.navigator.serviceWorker
      .getRegistrations()
      .toDart;
  for (final registration in registrations.toDart) {
    final worker = registration.active;
    if (worker == null ||
        !Uri.parse(worker.scriptURL).path.endsWith('/firebase-messaging-sw.js'))
      continue;
    final target = Uri.base.resolve(link);
    await registration
        .showNotification(
          title,
          web.NotificationOptions(
            body: body,
            icon: '/icons/Icon-192.png',
            tag: id ?? '',
            data: {
              'bulkaForeground': true,
              'url': target.origin == Uri.base.origin
                  ? target.toString()
                  : Uri.base.origin,
            }.jsify(),
          ),
        )
        .toDart;
    return;
  }
}
