part of '../main.dart';

const Map<String, Map<String, String>> _homeAndLoyaltyTranslations = {
  'home_active_order': {'ru': 'Заказ №{number}', 'kk': '№{number} тапсырыс'},
  'home_active_order_semantics': {
    'ru': 'Открыть заказ №{number}. Статус: {status}',
    'kk': '№{number} тапсырысты ашу. Күйі: {status}',
  },
  'home_good_morning': {'ru': 'Доброе утро', 'kk': 'Қайырлы таң'},
  'home_good_afternoon': {'ru': 'Добрый день', 'kk': 'Қайырлы күн'},
  'home_good_evening': {'ru': 'Добрый вечер', 'kk': 'Қайырлы кеш'},
  // Home headers
  'home_loyalty_header': {'ru': 'Накопительная', 'kk': 'Жинақтау жүйесі'},
  'home_promos_load_error': {
    'ru': 'Не удалось загрузить акции.',
    'kk': 'Акцияларды жүктеу мүмкін болмады.',
  },
  // Loyalty panel & QR
  'guest_wallet': {'ru':'Добавить в Wallet','kk':'Wallet-қа қосу'},
  'guest_history': {'ru':'История бонусов','kk':'Бонустар тарихы'},
  'guest_balance': {'ru':'Баланс бонусов','kk':'Бонус теңгерімі'},
  'guest_referral': {'ru':'Бонус за приглашение','kk':'Шақыру бонусы'},
  'guest_purchase': {'ru':'За покупку','kk':'Сатып алу үшін'},
  'pinned_guest_card': {'ru': 'Карта гостя', 'kk': 'Қонақ картасы'},
  'pinned_show_qr': {'ru': 'Покажите QR на кассе', 'kk': 'QR-кодты кассада көрсетіңіз'},
  'pinned_qr_reward': {'ru': '+{rate} % бонусами с покупки', 'kk': 'Сатып алудан +{rate} % бонус'},
  'show_qr_cashier': {
    'ru': 'Покажите QR-\nкод кассиру',
    'kk': 'QR-кодты\nкассирге көрсетіңіз',
  },
  'open_qr_btn': {'ru': 'Открыть', 'kk': 'Ашу'},
  'reward_6_desc': {
    'ru': '+1% кешбэк после 6 покупки в течение 30 дней.',
    'kk': '30 күн ішінде 6 сатып алудан кейін +1% кэшбэк.',
  },
  'reward_12_desc': {
    'ru': '+1% кешбэк после 12 покупки в течение 30 дней.',
    'kk': '30 күн ішінде 12 сатып алудан кейін +1% кэшбэк.',
  },
  'remaining_purchases': {
    'ru': 'Осталось покупок',
    'kk': 'Қалған сатып алулар',
  },
  'balance_history_btn': {'ru': 'История баланса', 'kk': 'Теңгерім тарихы'},
  'bonus_expiry_title': {
    'ru': 'Срок действия бонусов',
    'kk': 'Бонустардың жарамдылық мерзімі',
  },
  'bonus_expiry_message': {
    'ru': '{amount} бонусов сгорят {date}',
    'kk': '{amount} бонус {date} күні жойылады',
  },
  'bonus_expiry_load_error': {
    'ru': 'Не удалось проверить срок бонусов',
    'kk': 'Бонустардың мерзімін тексеру мүмкін болмады',
  },
  'my_qr': {'ru': 'МОЙ QR', 'kk': 'МЕНІҢ QR'},
  'qr_unavailable': {
    'ru': 'QR временно недоступен',
    'kk': 'QR уақытша қолжетімсіз',
  },
  'qr_update_in': {
    'ru': 'Динамический код обновится через',
    'kk': 'Динамикалық код жаңарады:',
  },
  'add_apple_wallet': {
    'ru': 'Добавить в Apple Wallet',
    'kk': 'Apple Wallet-қа қосу',
  },
  'add_google_wallet': {
    'ru': 'Добавить в Google Wallet',
    'kk': 'Google Wallet-қа қосу',
  },
  'add_wallet': {
    'ru': 'Добавить в Apple / Google Wallet',
    'kk': 'Apple / Google Wallet-қа қосу',
  },
};
