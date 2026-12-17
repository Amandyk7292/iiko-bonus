part of '../main.dart';

const _catalogAllCategoryKey = '__all_categories__';

@visibleForTesting
bool catalogProductOptionsRequireDetails(Map<String, dynamic> options) {
  final configuration = _asMap(options['configuration']);
  final groups = options['modifierGroups'] as List? ?? const [];
  return (configuration['enabled'] == true &&
          _asString(configuration['productKind']) != 'standard') ||
      groups.isNotEmpty;
}

String _catalogDisplayName(dynamic value) {
  final text = value.toString().trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty || text == text.toLowerCase()) return text;
  final letters = RegExp(
    r'[A-Za-zА-Яа-яЁёӘәҒғҚқҢңӨөҰұҮүҺһІі]',
  ).allMatches(text).length;
  if (letters < 4 || text != text.toUpperCase()) return text;

  final lower = text.toLowerCase();
  final firstLetter = RegExp(
    r'[A-Za-zА-Яа-яЁёӘәҒғҚқҢңӨөҰұҮүҺһІі]',
  ).firstMatch(lower);
  if (firstLetter == null) return lower;
  final index = firstLetter.start;
  return lower.replaceRange(index, index + 1, lower[index].toUpperCase());
}

String _catalogFactCode(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');

String? _allergenIconName(String value) => switch (_catalogFactCode(value)) {
  'gluten' || 'глютен' => 'gluten',
  'milk' || 'молоко' || 'сүт' => 'milk',
  'egg' || 'eggs' || 'яйцо' || 'яйца' || 'жұмыртқа' => 'egg',
  'nuts' || 'tree_nuts' || 'орехи' || 'жаңғақтар' => 'nuts',
  'peanut' || 'peanuts' || 'арахис' || 'жержаңғақ' => 'peanut',
  'sesame' || 'кунжут' || 'күнжіт' => 'sesame',
  'soy' || 'соя' => 'soy',
  _ => null,
};

String? _productMarkIconName(String value) => switch (_catalogFactCode(value)) {
  'halal' || 'халяль' => 'halal',
  'eac' => 'eac',
  'iso' => 'iso',
  'traces_nuts_sesame' ||
  'может_содержать_следы_орехов_и_кунжута' ||
  'возможны_следы_орехов_и_кунжута' => 'traces-nuts-sesame',
  'not_for_under_3' || 'не_рекомендуется_детям_до_3_лет' => 'under-3',
  'vegetarian' || 'вегетарианское' => 'vegetarian',
  'vegan' || 'веганское' => 'vegan',
  'sugar_free' || 'без_сахара' => 'sugar-free',
  'lactose_free' || 'без_лактозы' => 'lactose-free',
  _ => null,
};

bool _isDietaryFilterTag(String value) => !{
  'eac',
  'iso',
  'traces_nuts_sesame',
  'может_содержать_следы_орехов_и_кунжута',
  'возможны_следы_орехов_и_кунжута',
  'not_for_under_3',
  'не_рекомендуется_детям_до_3_лет',
}.contains(_catalogFactCode(value));

List<CatalogProduct> catalogProductsWithStopListLast(
  Iterable<CatalogProduct> products, {
  bool prioritizeHits = false,
}) {
  final hits = <CatalogProduct>[];
  final available = <CatalogProduct>[];
  final stopped = <CatalogProduct>[];
  for (final product in products) {
    if (product.isStopListed) {
      stopped.add(product);
    } else if (prioritizeHits && product.badges.any(ProductBadgeChips.isHit)) {
      hits.add(product);
    } else {
      available.add(product);
    }
  }
  return [...hits, ...available, ...stopped];
}

const _catalogAlphabet = <String, int>{
  'а': 10,
  'ә': 11,
  'б': 12,
  'в': 13,
  'г': 14,
  'ғ': 15,
  'д': 16,
  'е': 17,
  'ё': 18,
  'ж': 19,
  'з': 20,
  'и': 21,
  'й': 22,
  'к': 23,
  'қ': 24,
  'л': 25,
  'м': 26,
  'н': 27,
  'ң': 28,
  'о': 29,
  'ө': 30,
  'п': 31,
  'р': 32,
  'с': 33,
  'т': 34,
  'у': 35,
  'ұ': 36,
  'ү': 37,
  'ф': 38,
  'х': 39,
  'һ': 40,
  'ц': 41,
  'ч': 42,
  'ш': 43,
  'щ': 44,
  'ъ': 45,
  'ы': 46,
  'і': 47,
  'ь': 48,
  'э': 49,
  'ю': 50,
  'я': 51,
};

int _catalogSortRuneWeight(int rune) {
  final character = String.fromCharCode(rune).toLowerCase();
  final alphabetWeight = _catalogAlphabet[character];
  if (alphabetWeight != null) return alphabetWeight;
  if (rune >= 48 && rune <= 57) return rune - 48;
  if (rune >= 65 && rune <= 90) return 100 + rune - 65;
  if (rune >= 97 && rune <= 122) return 100 + rune - 97;
  return 1000 + rune;
}

int catalogAlphabeticalCompare(String left, String right) {
  final leftRunes = left.trim().toLowerCase().runes.toList(growable: false);
  final rightRunes = right.trim().toLowerCase().runes.toList(growable: false);
  final sharedLength = min(leftRunes.length, rightRunes.length);
  for (var index = 0; index < sharedLength; index++) {
    final comparison = _catalogSortRuneWeight(
      leftRunes[index],
    ).compareTo(_catalogSortRuneWeight(rightRunes[index]));
    if (comparison != 0) return comparison;
  }
  return leftRunes.length.compareTo(rightRunes.length);
}

List<CatalogProduct> catalogProductsAlphabetically(
  Iterable<CatalogProduct> products,
) => products.toList()
  ..sort((left, right) => catalogAlphabeticalCompare(left.title, right.title));

List<MapEntry<String, List<CatalogProduct>>> catalogCategoriesAvailableFirst(
  Iterable<MapEntry<String, List<CatalogProduct>>> categories, {
  List<String> categoryOrder = const [],
}) {
  final sorted = categories.toList();
  final orderByCategory = {
    for (var index = 0; index < categoryOrder.length; index++)
      categoryOrder[index]: index,
  };
  sorted.sort((left, right) {
    final leftOrder = orderByCategory[left.key];
    final rightOrder = orderByCategory[right.key];
    if (leftOrder != null && rightOrder != null && leftOrder != rightOrder) {
      return leftOrder.compareTo(rightOrder);
    }
    if (leftOrder != null && rightOrder == null) return -1;
    if (leftOrder == null && rightOrder != null) return 1;
    final leftAvailable = left.value.any((product) => !product.isStopListed);
    final rightAvailable = right.value.any((product) => !product.isStopListed);
    if (leftAvailable != rightAvailable) return leftAvailable ? -1 : 1;
    return catalogAlphabeticalCompare(left.key, right.key);
  });
  return sorted;
}

enum _CatalogSort { menu, priceLow, priceHigh }

@immutable
class _CatalogFilterResult {
  const _CatalogFilterResult({
    required this.sort,
    this.dietaryTags = const {},
    this.excludedAllergens = const {},
    this.onlyInStock = false,
  });

  final _CatalogSort sort;
  final Set<String> dietaryTags;
  final Set<String> excludedAllergens;
  final bool onlyInStock;

  bool get isActive =>
      sort != _CatalogSort.menu ||
      onlyInStock ||
      dietaryTags.isNotEmpty ||
      excludedAllergens.isNotEmpty;
}
