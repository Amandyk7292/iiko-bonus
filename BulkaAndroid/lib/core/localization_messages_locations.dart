part of '../main.dart';

const Map<String, Map<String, String>> _locationTranslations = {
  'locations_cached_notice': {
    'ru': 'Нет связи. Показаны сохранённые точки от {time}',
    'kk': 'Байланыс жоқ. {time} уақытындағы сақталған нүктелер көрсетілді',
    'en': 'Offline. Showing locations saved at {time}',
  },
  'nav_locations': {'ru': 'Локации', 'kk': 'Нүктелер', 'en': 'Locations'},
  'directory_city': {
    'ru': 'Выберите город',
    'kk': 'Қаланы таңдаңыз',
    'en': 'Select city',
  },
  'directory_search': {
    'ru': 'Найти пекарню',
    'kk': 'Наубайхананы іздеу',
    'en': 'Find a bakery',
  },
  'directory_all': {'ru': 'Все', 'kk': 'Барлығы', 'en': 'All'},
  'directory_route': {
    'ru': 'Маршрут в 2ГИС',
    'kk': '2GIS арқылы бағыт',
    'en': 'Directions in 2GIS',
  },
  'directory_open_2gis': {
    'ru': 'Открыть в 2ГИС',
    'kk': '2GIS-те ашу',
    'en': 'Open in 2GIS',
  },
  'directory_hours': {
    'ru': 'График работы',
    'kk': 'Жұмыс кестесі',
    'en': 'Opening hours',
  },
  'directory_today': {'ru': 'Сегодня', 'kk': 'Бүгін', 'en': 'Today'},
  'directory_open': {'ru': 'Открыто', 'kk': 'Ашық', 'en': 'Open'},
  'directory_closed': {'ru': 'Закрыто', 'kk': 'Жабық', 'en': 'Closed'},
  'directory_day_off': {'ru': 'Выходной', 'kk': 'Демалыс', 'en': 'Closed'},
  'directory_hours_unknown': {
    'ru': 'График не указан',
    'kk': 'Кесте көрсетілмеген',
    'en': 'Hours not listed',
  },
  'directory_bakery': {'ru': 'Пекарня', 'kk': 'Наубайхана', 'en': 'Bakery'},
  'directory_mon': {'ru': 'Понедельник', 'kk': 'Дүйсенбі', 'en': 'Monday'},
  'directory_tue': {'ru': 'Вторник', 'kk': 'Сейсенбі', 'en': 'Tuesday'},
  'directory_wed': {'ru': 'Среда', 'kk': 'Сәрсенбі', 'en': 'Wednesday'},
  'directory_thu': {'ru': 'Четверг', 'kk': 'Бейсенбі', 'en': 'Thursday'},
  'directory_fri': {'ru': 'Пятница', 'kk': 'Жұма', 'en': 'Friday'},
  'directory_sat': {'ru': 'Суббота', 'kk': 'Сенбі', 'en': 'Saturday'},
  'directory_sun': {'ru': 'Воскресенье', 'kk': 'Жексенбі', 'en': 'Sunday'},
  // Addresses and locations
  'delivery_locations_title': {
    'ru': 'Филиалы с доставкой',
    'kk': 'Жеткізетін филиалдар',
    'en': 'Delivery branches',
  },
  'delivery_locations_empty': {
    'ru': 'Сейчас нет филиалов с доставкой',
    'kk': 'Қазір жеткізетін филиалдар жоқ',
    'en': 'No delivery branches available now',
  },
  'locations_title': {'ru': 'Локации', 'kk': 'Орындар', 'en': 'Locations'},
  'locations_tooltip': {
    'ru': 'Открыть локации',
    'kk': 'Орындарды ашу',
    'en': 'Open locations',
  },
  'notifications_tooltip': {
    'ru': 'Уведомления',
    'kk': 'Хабарламалар',
    'en': 'Notifications',
  },
  'notification_center_title': {
    'ru': 'Центр уведомлений',
    'kk': 'Хабарламалар орталығы',
    'en': 'Notification center',
  },
  'notification_tab': {
    'ru': 'Уведомления',
    'kk': 'Хабарламалар',
    'en': 'Notifications',
  },
  'contacts_tab': {'ru': 'Контакты', 'kk': 'Байланыстар', 'en': 'Contacts'},
  'notifications_empty': {
    'ru': 'Пока нет новых уведомлений',
    'kk': 'Жаңа хабарламалар әзірге жоқ',
    'en': 'No notifications yet',
  },
  'notifications_empty_body': {
    'ru': 'Здесь появятся новости о заказах, бонусах и акциях.',
    'kk':
        'Мұнда тапсырыстар, бонустар және акциялар туралы жаңалықтар пайда болады.',
    'en': 'Order, bonus, and promotion updates will appear here.',
  },
  'notifications_guest_title': {
    'ru': 'Войдите, чтобы увидеть уведомления',
    'kk': 'Хабарламаларды көру үшін кіріңіз',
    'en': 'Sign in to see notifications',
  },
  'notifications_guest_body': {
    'ru':
        'Контакты доступны без входа. Уведомления о заказах и бонусах защищены вашим аккаунтом.',
    'kk':
        'Байланыстарға кірусіз қол жеткізуге болады. Тапсырыс пен бонус хабарламалары аккаунтыңызбен қорғалған.',
    'en':
        'Contacts are available without signing in. Order and bonus notifications are protected by your account.',
  },
  'notification_open_hint': {
    'ru': 'Открыть уведомление',
    'kk': 'Хабарламаны ашу',
    'en': 'Open notification',
  },
  'contacts_additional': {
    'ru': 'Дополнительно',
    'kk': 'Қосымша',
    'en': 'More ways to reach us',
  },
  'contacts_empty': {
    'ru': 'Контакты скоро появятся',
    'kk': 'Байланыстар жақында пайда болады',
    'en': 'Contacts are coming soon',
  },
  'contacts_empty_body': {
    'ru':
        'Команда Bulka ещё настраивает способы связи. Потяните вниз, чтобы обновить.',
    'kk':
        'Bulka командасы байланыс тәсілдерін баптап жатыр. Жаңарту үшін төмен тартыңыз.',
    'en': 'The Bulka team is setting up contact options. Pull down to refresh.',
  },
  'contact_open_error': {
    'ru': 'Не удалось открыть этот способ связи',
    'kk': 'Бұл байланыс тәсілін ашу мүмкін болмады',
    'en': 'Could not open this contact option',
  },
  'common_retry': {'ru': 'Повторить', 'kk': 'Қайталау', 'en': 'Try again'},
  'notifications_read_all': {
    'ru': 'Прочитать все',
    'kk': 'Барлығын оқу',
    'en': 'Mark all read',
  },
  'branch_closed_title': {
    'ru': 'Извините, мы сейчас закрыты.',
    'kk': 'Кешіріңіз, біз қазір жабықпыз.',
    'en': 'Sorry, we are closed right now.',
  },
  'branch_closed_hours': {
    'ru': 'Заказ можно оформить в часы работы: {hours}.',
    'kk': 'Тапсырысты жұмыс уақытында рәсімдей аласыз: {hours}.',
    'en': 'You can place an order during opening hours: {hours}.',
  },
  'branch_closed_ok': {'ru': 'Понятно', 'kk': 'Түсінікті', 'en': 'Got it'},
  'notifications_new_count': {
    'ru': 'Новых: {count}',
    'kk': 'Жаңа: {count}',
    'en': 'New: {count}',
  },
  'notifications_mark_read': {
    'ru': 'Дважды нажмите, чтобы отметить прочитанным',
    'kk': 'Оқылды деп белгілеу үшін екі рет түртіңіз',
    'en': 'Double tap to mark as read',
  },
  'notification_bonus_awarded_title': {
    'ru': 'Начислены бонусы',
    'kk': 'Бонустар қосылды',
    'en': 'Bonuses earned',
  },
  'notification_bonus_awarded_body': {
    'ru': 'Баланс Bulka пополнен',
    'kk': 'Bulka балансы толықтырылды',
    'en': 'Your Bulka balance was updated',
  },
  'notification_order_accepted_title': {
    'ru': 'Заказ принят',
    'kk': 'Тапсырыс қабылданды',
    'en': 'Order accepted',
  },
  'notification_order_accepted_body': {
    'ru': 'Заказ №{number} принят в работу.',
    'kk': '№{number} тапсырыс жұмысқа қабылданды.',
    'en': 'Order #{number} has been accepted.',
  },
  'notification_order_preparing_title': {
    'ru': 'Заказ готовится',
    'kk': 'Тапсырыс дайындалып жатыр',
    'en': 'Order is being prepared',
  },
  'notification_order_preparing_body': {
    'ru': 'Мы готовим заказ №{number}.',
    'kk': '№{number} тапсырысты дайындап жатырмыз.',
    'en': 'We are preparing order #{number}.',
  },
  'notification_order_ready_title': {
    'ru': 'Заказ готов',
    'kk': 'Тапсырыс дайын',
    'en': 'Order is ready',
  },
  'notification_order_ready_body': {
    'ru': 'Заказ №{number} готов к выдаче.',
    'kk': '№{number} тапсырыс алып кетуге дайын.',
    'en': 'Order #{number} is ready for pickup.',
  },
  'notification_order_completed_title': {
    'ru': 'Заказ выдан',
    'kk': 'Тапсырыс табысталды',
    'en': 'Order collected',
  },
  'notification_order_completed_body': {
    'ru': 'Заказ №{number} завершён. Спасибо!',
    'kk': '№{number} тапсырыс аяқталды. Рақмет!',
    'en': 'Order #{number} is complete. Thank you!',
  },
  'notification_order_cancelled_title': {
    'ru': 'Заказ отменён',
    'kk': 'Тапсырыс тоқтатылды',
    'en': 'Order cancelled',
  },
  'notification_order_cancelled_body': {
    'ru': 'Заказ №{number} отменён.',
    'kk': '№{number} тапсырыс тоқтатылды.',
    'en': 'Order #{number} was cancelled.',
  },
  'notification_order_refunded_title': {
    'ru': 'Заказ отменён, возврат отправлен',
    'kk': 'Тапсырыс тоқтатылды, қайтарым жіберілді',
    'en': 'Order cancelled, refund submitted',
  },
  'notification_order_refunded_body': {
    'ru':
        'Возврат по заказу №{number} отправлен. Срок зачисления зависит от банка.',
    'kk':
        '№{number} тапсырыс бойынша қайтарым жіберілді. Түсу мерзімі банкке байланысты.',
    'en':
        'The refund for order #{number} was submitted. Posting time depends on the bank.',
  },
  'bakery_selected': {
    'ru': 'Выбрана локация: {name}',
    'kk': 'Таңдалған орын: {name}',
    'en': 'Selected location: {name}',
  },
  'delivery_address_selected': {
    'ru': 'Выбран адрес доставки: {address}',
    'kk': 'Жеткізу мекенжайы таңдалды: {address}',
    'en': 'Delivery address selected: {address}',
  },
  'select_address_title': {
    'ru': 'Выберите адрес',
    'kk': 'Мекенжайды таңдаңыз',
    'en': 'Select an address',
  },
  'guest_address_heading': {
    'ru': 'Временный адрес',
    'kk': 'Уақытша мекенжай',
    'en': 'Temporary address',
  },
  'guest_address_explanation': {
    'ru':
        'Адрес хранится только до закрытия приложения. После входа предложим сохранить его в аккаунте.',
    'kk':
        'Мекенжай қолданба жабылғанға дейін ғана сақталады. Кірген соң оны аккаунтқа сақтауды ұсынамыз.',
    'en':
        'This address lasts only until you close the app. After sign-in, you can save it to your account.',
  },
  'guest_address_save_title': {
    'ru': 'Сохранить адрес в аккаунте?',
    'kk': 'Мекенжайды аккаунтқа сақтайсыз ба?',
    'en': 'Save this address to your account?',
  },
  'guest_address_save_body': {
    'ru': 'Временный адрес появится в «Моих адресах» на ваших устройствах.',
    'kk':
        'Уақытша мекенжай барлық құрылғыларыңыздағы «Менің мекенжайларым» тізімінде пайда болады.',
    'en': 'The temporary address will appear in My addresses on your devices.',
  },
  'guest_address_discard': {
    'ru': 'Не сохранять',
    'kk': 'Сақтамау',
    'en': 'Do not save',
  },
  'guest_address_save_action': {
    'ru': 'Сохранить',
    'kk': 'Сақтау',
    'en': 'Save',
  },
  'guest_address_use_action': {
    'ru': 'Использовать адрес',
    'kk': 'Мекенжайды пайдалану',
    'en': 'Use address',
  },
  'delivery_address_title': {
    'ru': 'Адрес доставки',
    'kk': 'Жеткізу мекенжайы',
    'en': 'Delivery address',
  },
  'delivery_city_label': {
    'ru': 'Город доставки',
    'kk': 'Жеткізу қаласы',
    'en': 'Delivery city',
  },
  'delivery_street_search': {
    'ru': 'Улица или микрорайон',
    'kk': 'Көше немесе шағын аудан',
    'en': 'Street or neighbourhood',
  },
  'edit_address_title': {
    'ru': 'Изменить адрес',
    'kk': 'Мекенжайды өзгерту',
    'en': 'Edit address',
  },
  'selected_delivery_address': {
    'ru': 'Выбранный адрес',
    'kk': 'Таңдалған мекенжай',
    'en': 'Selected address',
  },
  'save_address_btn': {
    'ru': 'Сохранить адрес',
    'kk': 'Мекенжайды сақтау',
    'en': 'Save address',
  },
  'update_address_btn': {
    'ru': 'Сохранить изменения',
    'kk': 'Өзгерістерді сақтау',
    'en': 'Save changes',
  },
  'address_updated': {
    'ru': 'Адрес обновлён',
    'kk': 'Мекенжай жаңартылды',
    'en': 'Address updated',
  },
  'no_addresses_sub': {
    'ru': 'Добавьте адрес для быстрого оформления доставки.',
    'kk': 'Жеткізуді жылдам рәсімдеу үшін мекенжай қосыңыз.',
    'en': 'Add an address for faster delivery checkout.',
  },
  'address_title_label': {
    'ru': 'Название адреса',
    'kk': 'Мекенжай атауы',
    'en': 'Address name',
  },
  'address_actions': {
    'ru': 'Действия с адресом',
    'kk': 'Мекенжай әрекеттері',
    'en': 'Address actions',
  },
  'delete_address_title': {
    'ru': 'Удалить адрес?',
    'kk': 'Мекенжай жойылсын ба?',
    'en': 'Delete address?',
  },
  'delete_address_body': {
    'ru': 'Адрес «{address}» будет удалён.',
    'kk': '«{address}» мекенжайы жойылады.',
    'en': 'The address “{address}” will be deleted.',
  },
  'house_label': {'ru': 'Дом', 'kk': 'Үй', 'en': 'House'},
  'entrance_label': {'ru': 'Подъезд', 'kk': 'Кіреберіс', 'en': 'Entrance'},
  'floor_label': {'ru': 'Этаж', 'kk': 'Қабат', 'en': 'Floor'},
  'apartment_label': {'ru': 'Квартира', 'kk': 'Пәтер', 'en': 'Apartment'},
  'courier_comment_label': {
    'ru': 'Комментарий для курьера',
    'kk': 'Курьерге пікір',
    'en': 'Courier note',
  },
  'input_hint': {'ru': 'Введите', 'kk': 'Енгізіңіз', 'en': 'Enter'},
  'map_select_point': {
    'ru': 'Выберите точку на карте',
    'kk': 'Картадан нүктені таңдаңыз',
    'en': 'Select a point on the map',
  },
  'map_resolving': {
    'ru': 'Определяем адрес…',
    'kk': 'Мекенжай анықталуда…',
    'en': 'Finding address…',
  },
  'map_selected_point': {
    'ru': 'Выбранная точка',
    'kk': 'Таңдалған нүкте',
    'en': 'Selected point',
  },
  'map_zoom_in': {'ru': 'Приблизить', 'kk': 'Үлкейту', 'en': 'Zoom in'},
  'map_zoom_out': {'ru': 'Отдалить', 'kk': 'Кішірейту', 'en': 'Zoom out'},
  'map_my_location': {
    'ru': 'Моё местоположение',
    'kk': 'Менің орным',
    'en': 'My location',
  },
  'map_delivery_select_point': {
    'ru': 'Укажите адрес — сразу проверим доставку',
    'kk': 'Мекенжайды көрсетіңіз — жеткізуді бірден тексереміз',
    'en': 'Choose an address to check delivery',
  },
  'map_delivery_checking': {
    'ru': 'Загружаем филиалы…',
    'kk': 'Филиалдарды жүктеп жатырмыз…',
    'en': 'Loading branches…',
  },
  'map_delivery_check_failed': {
    'ru': 'Не удалось загрузить филиалы',
    'kk': 'Филиалдарды жүктеу мүмкін болмады',
    'en': 'Could not load branches',
  },
  'map_delivery_unavailable': {
    'ru': 'Нет доступных филиалов для доставки',
    'kk': 'Жеткізуге қолжетімді филиалдар жоқ',
    'en': 'No branches available for delivery',
  },
  'map_delivery_available': {
    'ru': 'Доставка из «{branch}» доступна',
    'kk': '«{branch}» нүктесінен жеткізу қолжетімді',
    'en': 'Delivery from “{branch}” is available',
  },
  'map_you_are_here': {
    'ru': 'Вы здесь',
    'kk': 'Сіз осындасыз',
    'en': 'You are here',
  },
  'map_data_attribution': {'ru': 'Карта:', 'kk': 'Карта:', 'en': 'Map:'},
  'map_search_not_found': {
    'ru': 'Адрес не найден. Уточните запрос.',
    'kk': 'Мекенжай табылмады. Сұрауды нақтылаңыз.',
    'en': 'Address not found. Refine your search.',
  },
  'map_search_failed': {
    'ru': 'Поиск недоступен. Повторите.',
    'kk': 'Іздеу қолжетімсіз. Қайталаңыз.',
    'en': 'Search is unavailable. Please retry.',
  },
  'geo_disabled': {
    'ru':
        'Геолокация выключена. Найдите адрес по улице или выберите точку на карте.',
    'kk':
        'Геолокация өшірілген. Мекенжайды көшеден іздеңіз немесе картадан нүктені таңдаңыз.',
    'en':
        'Location services are off. Search by street or choose a point on the map.',
  },
  'geo_permission': {
    'ru': 'Разрешите доступ к геолокции в настройках.',
    'kk': 'Баптауларда геолокацияға рұқсат беріңіз.',
    'en': 'Allow location access in settings.',
  },
  'geo_timeout': {
    'ru': 'Координаты не получены. Выберите точку на карте.',
    'kk': 'Координаттар алынбады. Картадан нүктені таңдаңыз.',
    'en': 'Location timed out. Select a point on the map.',
  },
  'geo_failed': {
    'ru': 'Не удалось определить местоположение.',
    'kk': 'Орналасқан жерді анықтау мүмкін болмады.',
    'en': 'Could not determine your location.',
  },
  'geo_accuracy': {
    'ru': 'Точность геолокации: ±{meters} м',
    'kk': 'Геолокация дәлдігі: ±{meters} м',
    'en': 'Location accuracy: ±{meters} m',
  },
  'geo_low_accuracy': {
    'ru':
        'Геолокация получена с точностью ±{meters} м. Уточните точку вручную.',
    'kk': 'Геолокация дәлдігі ±{meters} м. Нүктені картадан нақтылаңыз.',
    'en': 'Location accuracy is ±{meters} m. Refine the point on the map.',
  },
  'all_locations': {
    'ru': 'Все локации',
    'kk': 'Барлық орындар',
    'en': 'All locations',
  },
  'view_on_map': {
    'ru': 'Посмотреть на карте',
    'kk': 'Картадан көру',
    'en': 'View on map',
  },
  'locations_empty': {
    'ru': 'В этом городе локации не найдены.',
    'kk': 'Бұл қалада орындар табылмады.',
    'en': 'No locations were found in this city.',
  },
  'locations_other_city': {
    'ru': 'Другой город',
    'kk': 'Басқа қала',
    'en': 'Other city',
  },
  'directory_filter_empty': {
    'ru': 'В этом городе нет филиалов с таким вариантом заказа.',
    'kk': 'Бұл қалада осы тапсырыс түрін қолдайтын филиалдар жоқ.',
    'en': 'No branches in this city offer this order type.',
  },
  'locations_search_empty': {
    'ru': 'По запросу ничего не найдено.',
    'kk': 'Сұрау бойынша ештеңе табылмады.',
    'en': 'No locations match your search.',
  },
  'locations_error': {
    'ru': 'Не удалось загрузить локации.',
    'kk': 'Орындарды жүктеу мүмін болмады.',
    'en': 'Could not load locations.',
  },
  'city_astana': {'ru': 'Астана', 'kk': 'Астана', 'en': 'Astana'},
  'city_aktau': {'ru': 'Актау', 'kk': 'Ақтау', 'en': 'Aktau'},
};
