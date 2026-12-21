import 'package:flutter_test/flutter_test.dart';
import 'package:bulka_bonus/main.dart';
void main(){
 test('customer push destinations',(){
 NotificationTarget target(String d)=>resolveNotificationPayload({'type':'broadcast','destination':d,'targetId':'Roll set'}, fallbackType:'broadcast');
 expect(target('category').uri!.pathSegments.last,'Roll set');
 expect(productIdFromClientUri(target('product').uri!),'Roll set');
 expect(target('giftCards').kind,NotificationTargetKind.giftCards);
 expect(resolveNotificationPayload({'promotionId':'7'}, fallbackType:'broadcast').resourceId,'7');
 expect(resolveNotificationPayload({'url':'https://example.org'},fallbackType:'broadcast').kind,NotificationTargetKind.external);
 expect(target('cart').kind,NotificationTargetKind.cart);
 });
}
