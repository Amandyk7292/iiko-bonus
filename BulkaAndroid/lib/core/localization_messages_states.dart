part of '../main.dart';

const Map<String, Map<String, String>> _featureStateTranslations = {
  'catalog_remaining_pieces': {
    'ru': 'Осталось {count} шт.',
    'kk': '{count} дана қалды',
  },
  'catalog_remaining_weight': {
    'ru': 'Осталось {count} {unit}',
    'kk': '{count} {unit} қалды',
  },
  // Helpful feature states
  'catalog_sub': {
    'ru':
        'Ассортимент зависит от пекарни. Выберите локацию, чтобы уточнить наличие.',
    'kk':
        'Ассортимент наубайханаға байланысты. Қолжетімділікті нақтылау үшін орынды таңдаңыз.',
  },
  'promos_sub': {
    'ru': 'Актуальные акции и новости доступны на главной странице.',
    'kk': 'Өзекті акциялар мен жаңалықтар басты бетте қолжетімді.',
  },
  'pickup_choose_city': {
    'ru': 'или выберите город',
    'kk': 'немесе қаланы таңдаңыз',
  },
  'pickup_sort': {'ru': 'Сначала ближайшие', 'kk': 'Алдымен ең жақындары'},
  'pickup_lookup': {'ru': 'Название или адрес', 'kk': 'Атауы немесе мекенжайы'},
  'nearby_pickup_title': {'ru': 'Пекарни рядом', 'kk': 'Жақын наубайханалар'},
  'nearby_pickup_text': {
    'ru': 'Подберём ближайшую точку для самовывоза.',
    'kk': 'Өзіңіз алып кетуге ең жақын наубайхананы табамыз.',
  },
  'nearby_pickup_find': {'ru': 'Найти ближайшую', 'kk': 'Ең жақынын табу'},
  'nearby_pickup_manual': {'ru': 'Выбрать вручную', 'kk': 'Қолмен таңдау'},
  'nearby_pickup_busy': {
    'ru': 'Определяем местоположение…',
    'kk': 'Орналасқан жеріңізді анықтаудамыз…',
  },
  'nearby_pickup_denied': {
    'ru':
        'Нет доступа к геопозиции. Выберите пекарню вручную или разрешите доступ в настройках.',
    'kk':
        'Геолокацияға рұқсат жоқ. Наубайхананы қолмен таңдаңыз немесе баптауларда рұқсат беріңіз.',
  },
  'catalog_action': {'ru': 'Выбрать пекарню', 'kk': 'Наубайхананы таңдау'},
  'catalog_select_bakery_title': {
    'ru': 'Сначала выберите пекарню',
    'kk': 'Алдымен наубайхананы таңдаңыз',
  },
  'catalog_pickup_menu': {
    'ru': 'Меню для самовывоза',
    'kk': 'Алып кету мәзірі',
  },
  'catalog_delivery_menu': {'ru': 'Меню для доставки', 'kk': 'Жеткізу мәзірі'},
  'catalog_delivery_address_label': {'ru': 'Адрес', 'kk': 'Мекенжай'},
  'catalog_bakery_label': {'ru': 'Пекарня', 'kk': 'Наубайхана'},
  'catalog_search': {'ru': 'Поиск по меню', 'kk': 'Мәзірден іздеу'},
  'catalog_clear_search': {'ru': 'Очистить поиск', 'kk': 'Іздеуді тазарту'},
  'catalog_filter': {'ru': 'Фильтры', 'kk': 'Сүзгілер'},
  'catalog_suggestions': {'ru': 'Варианты поиска', 'kk': 'Іздеу нұсқалары'},
  'catalog_all_categories': {'ru': 'Все категории', 'kk': 'Барлық санаттар'},
  'catalog_search_results': {
    'ru': 'Результаты поиска',
    'kk': 'Іздеу нәтижелері',
  },
  'catalog_products': {'ru': 'товаров', 'kk': 'тауар'},
  'catalog_in_stock': {'ru': 'В наличии', 'kk': 'Қоймада бар'},
  'catalog_only_in_stock': {'ru': 'Только в наличии', 'kk': 'Тек қолда бар'},
  'catalog_stock_count': {
    'ru': 'В наличии: {count}',
    'kk': 'Қолда бар: {count}',
  },
  'catalog_offline_cache': {
    'ru': 'Показано сохранённое меню. Проверьте интернет.',
    'kk': 'Сақталған мәзір көрсетілді. Интернетті тексеріңіз.',
  },
  'catalog_stop_list': {'ru': 'Нет в наличии', 'kk': 'Сатылымда жоқ'},
  'stock_notify_enable': {
    'ru': 'Сообщить о наличии',
    'kk': 'Қолда болғанда хабарлау',
  },
  'stock_notify_enabled': {
    'ru': 'Сообщим, когда появится',
    'kk': 'Қолда болғанда хабарлаймыз',
  },
  'stock_notify_disabled': {
    'ru': 'Уведомление отключено',
    'kk': 'Хабарландыру өшірілді',
  },
  'stock_notify_already_available': {
    'ru': 'Товар уже появился в наличии',
    'kk': 'Өнім қайтадан қолжетімді',
  },
  'stock_notify_select_branch': {
    'ru': 'Сначала выберите пекарню',
    'kk': 'Алдымен наубайхананы таңдаңыз',
  },
  'stock_notify_load_error': {
    'ru': 'Не удалось загрузить уведомления о наличии',
    'kk': 'Қолжетімділік хабарландыруларын жүктеу мүмкін болмады',
  },
  'stock_notify_save_error': {
    'ru': 'Не удалось изменить уведомление',
    'kk': 'Хабарландыруды өзгерту мүмкін болмады',
  },
  'catalog_add_to_cart': {'ru': 'В корзину', 'kk': 'Себетке'},
  'catalog_loading': {
    'ru': 'Загружаем категории и товары',
    'kk': 'Санаттар мен тауарлар жүктелуде',
  },
  'catalog_view_all': {'ru': 'Все', 'kk': 'Барлығы'},
  'catalog_select_order_type_ok': {
    'ru': 'Выбрать тип заказа',
    'kk': 'Тапсырыс түрін таңдау',
  },
  'catalog_continue_browsing': {
    'ru': 'Продолжить просмотр',
    'kk': 'Қарауды жалғастыру',
  },
  'catalog_selected_product_unavailable': {
    'ru': 'Товар недоступен в этой пекарне.',
    'kk': 'Бұл наубайханада тауар жоқ.',
  },
  'catalog_load_failed': {
    'ru': 'Не удалось загрузить меню',
    'kk': 'Мәзірді жүктеу мүмкін болмады',
  },
  'catalog_retry': {'ru': 'Повторить', 'kk': 'Қайталау'},
  'catalog_empty': {
    'ru': 'По вашему запросу ничего не найдено',
    'kk': 'Сұрауыңыз бойынша ештеңе табылмады',
  },
  'catalog_empty_hint': {
    'ru': 'Попробуйте изменить запрос, категорию или выбранные фильтры.',
    'kk': 'Сұрауды, санатты немесе таңдалған сүзгілерді өзгертіп көріңіз.',
  },
  'catalog_favorites_empty': {
    'ru': 'В избранном пока ничего нет',
    'kk': 'Таңдаулылар әзірге бос',
  },
  'catalog_favorites_empty_hint': {
    'ru': 'Нажмите на сердце у товара, чтобы сохранить его здесь.',
    'kk': 'Тауарды осында сақтау үшін жүрек белгісін басыңыз.',
  },
  'catalog_browse_menu': {'ru': 'Перейти в каталог', 'kk': 'Мәзірге өту'},
  'catalog_filter_expand': {'ru': 'Развернуть раздел', 'kk': 'Бөлімді ашу'},
  'catalog_filter_collapse': {'ru': 'Свернуть раздел', 'kk': 'Бөлімді жабу'},
  'catalog_reset_filters': {
    'ru': 'Сбросить фильтры',
    'kk': 'Сүзгілерді тазарту',
  },
  'catalog_sort_title': {'ru': 'Сортировка', 'kk': 'Сұрыптау'},
  'catalog_sort_default': {'ru': 'По умолчанию', 'kk': 'Әдепкі бойынша'},
  'catalog_sort_price_low': {
    'ru': 'Сначала дешевле',
    'kk': 'Алдымен арзанырақ',
  },
  'catalog_sort_price_high': {
    'ru': 'Сначала дороже',
    'kk': 'Алдымен қымбатырақ',
  },
  'catalog_dietary_filters': {
    'ru': 'Особенности питания',
    'kk': 'Тамақтану ерекшеліктері',
  },
  'catalog_exclude_allergens': {
    'ru': 'Исключить аллергены',
    'kk': 'Аллергендерді алып тастау',
  },
  'catalog_product_facts': {
    'ru': 'Сведения о товаре',
    'kk': 'Тауар туралы мәлімет',
  },
  'catalog_weight': {'ru': 'Вес', 'kk': 'Салмақ'},
  'catalog_ingredients': {'ru': 'Состав', 'kk': 'Құрамы'},
  'catalog_allergens': {'ru': 'Аллергены', 'kk': 'Аллергендер'},
  'catalog_allergens_value': {
    'ru': 'Аллергены: {value}',
    'kk': 'Аллергендер: {value}',
  },
  'catalog_weight_short': {'ru': '{weight} г', 'kk': '{weight} г'},
  'catalog_weight_value': {'ru': 'Вес {weight} г', 'kk': 'Салмағы {weight} г'},
  'catalog_nutrition': {'ru': 'КБЖУ', 'kk': 'Тағамдық құндылық'},
  'catalog_nutrition_whole_product': {
    'ru': 'Пищевая ценность на 100 г',
    'kk': '100 г тағамдық құндылығы',
  },
  'catalog_calories': {'ru': 'Ккал', 'kk': 'Ккал'},
  'catalog_protein': {'ru': 'Белки', 'kk': 'Ақуыз'},
  'catalog_fat': {'ru': 'Жиры', 'kk': 'Май'},
  'catalog_carbs': {'ru': 'Углеводы', 'kk': 'Көмірсу'},
  'catalog_kcal': {'ru': 'ккал', 'kk': 'ккал'},
  'catalog_grams': {'ru': 'г', 'kk': 'г'},
  'catalog_quantity_value': {
    'ru': 'Количество: {count}',
    'kk': 'Саны: {count}',
  },
  'catalog_decrease_quantity': {
    'ru': 'Уменьшить количество',
    'kk': 'Санын азайту',
  },
  'catalog_increase_quantity': {
    'ru': 'Увеличить количество',
    'kk': 'Санын арттыру',
  },
  'catalog_quantity_limit_reached': {
    'ru': 'Максимум {count} шт.',
    'kk': 'Ең көбі {count} дана',
  },
  'catalog_open_product': {
    'ru': 'Открыть товар «{name}»',
    'kk': '«{name}» тауарын ашу',
  },
  'catalog_added_to_cart': {
    'ru': 'Товар добавлен в корзину',
    'kk': 'Тауар себетке қосылды',
  },
  'catalog_share_product': {
    'ru': 'Поделиться товаром',
    'kk': 'Тауармен бөлісу',
  },
  'catalog_product_link_copied': {
    'ru': 'Ссылка на товар скопирована',
    'kk': 'Тауар сілтемесі көшірілді',
  },
  'catalog_about_product': {'ru': 'О продукте', 'kk': 'Өнім туралы'},
  'catalog_product_info_pending': {
    'ru': 'Информация скоро появится',
    'kk': 'Ақпарат жақында қосылады',
  },
  'catalog_product_information': {
    'ru': 'Информация о продукте',
    'kk': 'Өнім туралы ақпарат',
  },
  'catalog_view_ingredients': {'ru': 'Посмотреть состав', 'kk': 'Құрамын көру'},
  'catalog_storage_conditions': {
    'ru': 'Срок и условия хранения',
    'kk': 'Сақтау мерзімі мен шарттары',
  },
  'catalog_storage_at_temperature': {
    'ru': 'При температуре',
    'kk': 'Температурада',
  },
  'catalog_storage_hours_one': {'ru': '{count} час', 'kk': '{count} сағат'},
  'catalog_storage_hours_few': {'ru': '{count} часа', 'kk': '{count} сағат'},
  'catalog_storage_hours_many': {'ru': '{count} часов', 'kk': '{count} сағат'},
  'catalog_storage_days_one': {'ru': '{count} день', 'kk': '{count} күн'},
  'catalog_storage_days_few': {'ru': '{count} дня', 'kk': '{count} күн'},
  'catalog_storage_days_many': {'ru': '{count} дней', 'kk': '{count} күн'},
  'catalog_storage_months_one': {'ru': '{count} месяц', 'kk': '{count} ай'},
  'catalog_storage_months_few': {'ru': '{count} месяца', 'kk': '{count} ай'},
  'catalog_storage_months_many': {'ru': '{count} месяцев', 'kk': '{count} ай'},
  'catalog_certificates': {'ru': 'Сертификаты', 'kk': 'Сертификаттар'},
  'catalog_apply': {'ru': 'Применить', 'kk': 'Қолдану'},
  'catalog_reset': {'ru': 'Сбросить', 'kk': 'Қалпына келтіру'},
  'promos_action': {'ru': 'Открыть главную', 'kk': 'Басты бетті ашу'},
  'promos_empty': {
    'ru': 'Активных акций пока нет',
    'kk': 'Белсенді акциялар әзірге жоқ',
  },
  'promos_load_failed': {
    'ru': 'Не удалось загрузить акции',
    'kk': 'Акцияларды жүктеу мүмкін болмады',
  },
  'promos_tab_discount': {'ru': 'Скидки', 'kk': 'Жеңілдіктер'},
  'promos_tab_promotion': {'ru': 'Акции', 'kk': 'Акциялар'},
  'promos_tab_subscription': {'ru': 'Абонементы', 'kk': 'Абонементтер'},
  'promos_category_empty': {
    'ru': 'В этом разделе пока ничего нет',
    'kk': 'Бұл бөлімде әзірге ештеңе жоқ',
  },
  'promos_more': {'ru': 'Подробнее', 'kk': 'Толығырақ'},
  'promos_remaining': {'ru': 'Осталось: {count}', 'kk': 'Қалды: {count}'},
  'promos_period': {'ru': '{from} — {to}', 'kk': '{from} — {to}'},
  'promos_from_date': {'ru': 'С {date}', 'kk': '{date} бастап'},
  'promos_until_date': {'ru': 'До {date}', 'kk': '{date} дейін'},
  'promos_published': {'ru': 'Опубликовано {date}', 'kk': '{date} жарияланды'},
  'promos_show_qr': {'ru': 'Показать QR-код', 'kk': 'QR-кодты көрсету'},
  'promos_qr_title': {'ru': 'QR-код акции', 'kk': 'Акцияның QR-коды'},
  'promos_details_fallback': {
    'ru': 'Подробные условия акции уточняйте в выбранной пекарне.',
    'kk': 'Акцияның толық шарттарын таңдалған наубайханадан біліңіз.',
  },
  'balance_prefix': {'ru': 'Баланс: ', 'kk': 'Теңгерім: '},
  'points_suffix': {'ru': ' бонусов', 'kk': ' бонус'},
  'cashback_gift_1': {'ru': 'Дарим ', 'kk': 'Әр сатылымнан '},
  'cashback_gift_2': {
    'ru': '% кешбэк после каждой покупки!',
    'kk': '% кэшбэк сыйлаймыз!',
  },
};
