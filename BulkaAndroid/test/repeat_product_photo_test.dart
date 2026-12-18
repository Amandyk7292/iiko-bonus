import 'package:bulka_bonus/core/cart_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const history = [
    {'id': 'other', 'imageUrl': 'wrong'},
    {'id': 'bun', 'imageUrl': '  '},
    {'productId': 'bun', 'image_url': 'https://example.org/bun.webp'},
  ];
  test('repeat restores the photo by product id after repricing', () {
    expect(
      repeatProductPhoto({'id': 'bun'}, history),
      'https://example.org/bun.webp',
    );
    expect(repeatProductPhoto({'id': 'new'}, history), isEmpty);
    expect(repeatProductPhoto({}, history), isEmpty);
  });
  test('current product photo wins', () {
    expect(
      repeatProductPhoto({'id': 'bun', 'imageUrl': 'fresh'}, history),
      'fresh',
    );
    expect(
      repeatProductPhoto({
        'id': 'bun',
        'imageUrl': ' ',
        'image_url': 'new',
      }, history),
      'new',
    );
  });
}
