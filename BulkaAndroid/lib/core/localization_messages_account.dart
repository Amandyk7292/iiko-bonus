part of '../main.dart';

const Map<String, Map<String, String>> _accountTranslations = {
  // Profile, account and loyalty tiers
  'admin_portal_title': {
    'ru': 'Панель управления',
    'kk': 'Басқару панелі',
    'en': 'Management panel',
  },
  'admin_portal_staff_login': {
    'ru': 'Вход для сотрудников',
    'kk': 'Қызметкерлерге кіру',
    'en': 'Staff sign-in',
  },
  'admin_portal_secure': {
    'ru': 'Защищённый вход для сотрудников',
    'kk': 'Қызметкерлерге арналған қауіпсіз кіру',
    'en': 'Secure staff sign-in',
  },
  'admin_portal_semantics': {
    'ru': 'Встроенная панель управления Bulka',
    'kk': 'Bulka кірістірілген басқару панелі',
    'en': 'Embedded Bulka management panel',
  },
  'admin_portal_error_title': {
    'ru': 'Панель не загрузилась',
    'kk': 'Панель жүктелмеді',
    'en': 'The panel did not load',
  },
  'admin_portal_error_body': {
    'ru': 'Проверьте интернет-соединение и повторите попытку.',
    'kk': 'Интернет байланысын тексеріп, қайталап көріңіз.',
    'en': 'Check your internet connection and try again.',
  },
  'admin_portal_external_error': {
    'ru': 'Не удалось открыть внешнюю страницу.',
    'kk': 'Сыртқы бетті ашу мүмкін болмады.',
    'en': 'Could not open the external page.',
  },
  'admin_portal_open_browser': {
    'ru': 'Открыть в браузере',
    'kk': 'Браузерде ашу',
    'en': 'Open in browser',
  },
  'close': {'ru': 'Закрыть', 'kk': 'Жабу', 'en': 'Close'},
  'retry': {'ru': 'Повторить', 'kk': 'Қайталау', 'en': 'Retry'},
  'guest_name': {'ru': 'Гость', 'kk': 'Қонақ', 'en': 'Guest'},
  'profile_saved': {
    'ru': 'Профиль сохранён.',
    'kk': 'Профиль сақталды.',
    'en': 'Profile saved.',
  },
  'avatar_title': {
    'ru': 'Выберите аватар',
    'kk': 'Аватарды таңдаңыз',
    'en': 'Choose an avatar',
  },
  'avatar_choose': {
    'ru': 'Изменить аватар',
    'kk': 'Аватарды өзгерту',
    'en': 'Change avatar',
  },
  'avatar_saving': {
    'ru': 'Сохраняем аватар…',
    'kk': 'Аватар сақталуда…',
    'en': 'Saving avatar…',
  },
  'avatar_saved': {
    'ru': 'Аватар сохранён.',
    'kk': 'Аватар сақталды.',
    'en': 'Avatar saved.',
  },
  'avatar_upload': {
    'ru': 'Загрузить своё фото',
    'kk': 'Өз фотоңызды жүктеу',
    'en': 'Upload your photo',
  },
  'avatar_resolution_error': {
    'ru':
        'Разрешение фото слишком большое. Выберите изображение до 32 мегапикселей.',
    'kk':
        'Фотосурет ажыратымдылығы тым үлкен. 32 мегапиксельге дейінгі суретті таңдаңыз.',
  },
  'avatar_crop_title': {'ru': 'Область аватара', 'kk': 'Аватар аймағы'},
  'avatar_crop_hint': {
    'ru':
        'Переместите фото и настройте масштаб. В аватар попадёт область внутри круга.',
    'kk':
        'Фотосуретті жылжытып, масштабын реттеңіз. Аватарда шеңбер ішіндегі аймақ көрсетіледі.',
  },
  'avatar_crop_use': {'ru': 'Использовать фото', 'kk': 'Фотосуретті қолдану'},
  'avatar_crop_processing': {'ru': 'Обработка…', 'kk': 'Өңделуде…'},
  'avatar_storage_error': {
    'ru': 'Сервис сохранения фото временно недоступен. Попробуйте позже.',
    'kk':
        'Фотосуретті сақтау қызметі уақытша қолжетімсіз. Кейінірек қайталап көріңіз.',
  },
  'avatar_auth_error': {
    'ru': 'Сессия истекла. Войдите снова и повторите загрузку.',
    'kk': 'Сеанс аяқталды. Қайта кіріп, фотосуретті жүктеңіз.',
  },
  'avatar_network_error': {
    'ru': 'Фото не загрузилось: проверьте интернет и повторите попытку.',
    'kk': 'Фотосурет жүктелмеді: интернетті тексеріп, қайталап көріңіз.',
  },
  'avatar_picker_error': {
    'ru':
        'Не удалось открыть фото. Проверьте доступ к фотографиям в настройках устройства.',
    'kk':
        'Фотосурет ашылмады. Құрылғы баптауларында фотосуреттерге қолжетімділікті тексеріңіз.',
  },
  'avatar_upload_hint': {
    'ru': 'JPEG, PNG или WebP, не более 5 МБ',
    'kk': 'JPEG, PNG немесе WebP, 5 МБ-тан аспайды',
    'en': 'JPEG, PNG or WebP, up to 5 MB',
  },
  'avatar_file_too_large': {
    'ru': 'Фото должно быть не более 5 МБ.',
    'kk': 'Фото көлемі 5 МБ-тан аспауы керек.',
    'en': 'The photo must be no larger than 5 MB.',
  },
  'avatar_invalid_format': {
    'ru': 'Выберите фото в формате JPEG, PNG или WebP.',
    'kk': 'JPEG, PNG немесе WebP форматындағы фотоны таңдаңыз.',
    'en': 'Choose a JPEG, PNG, or WebP photo.',
  },
  'avatar_save_error': {
    'ru': 'Не удалось сохранить аватар.',
    'kk': 'Аватарды сақтау мүмкін болмады.',
    'en': 'Could not save the avatar.',
  },
  'avatar_not_selected': {
    'ru': 'Аватар не выбран',
    'kk': 'Аватар таңдалмаған',
    'en': 'No avatar selected',
  },
  'avatar_selected': {
    'ru': 'Выбранный аватар',
    'kk': 'Таңдалған аватар',
    'en': 'Selected avatar',
  },
  'avatar_option': {
    'ru': 'Аватар {number}',
    'kk': 'Аватар {number}',
    'en': 'Avatar {number}',
  },
  'app_update_title': {
    'ru': 'Обновите Bulka',
    'kk': 'Bulka қолданбасын жаңартыңыз',
    'en': 'Update Bulka',
  },
  'app_update_body': {
    'ru':
        'Эта версия больше не поддерживается. Установите обновление, чтобы продолжить пользоваться приложением.',
    'kk':
        'Бұл нұсқаға енді қолдау көрсетілмейді. Қолданбаны пайдалану үшін жаңартуды орнатыңыз.',
    'en':
        'This version is no longer supported. Install the update to keep using the app.',
  },
  'app_update_version': {
    'ru': 'Доступна версия {version}',
    'kk': '{version} нұсқасы қолжетімді',
    'en': 'Version {version} is available',
  },
  'app_update_button': {
    'ru': 'Обновить приложение',
    'kk': 'Қолданбаны жаңарту',
    'en': 'Update app',
  },
  'app_update_store_error': {
    'ru': 'Не удалось открыть магазин приложений. Повторите попытку.',
    'kk': 'Қолданбалар дүкенін ашу мүмкін болмады. Қайталап көріңіз.',
    'en': 'Could not open the app store. Please try again.',
  },
  'app_update_illustration_semantics': {
    'ru': 'Доступно обязательное обновление Bulka',
    'kk': 'Bulka міндетті жаңартуы қолжетімді',
    'en': 'A required Bulka update is available',
  },
  'delete_account': {
    'ru': 'Удалить аккаунт',
    'kk': 'Аккаунтты жою',
    'en': 'Delete account',
  },
  'delete_account_title': {
    'ru': 'Удаление аккаунта',
    'kk': 'Аккаунтты жою',
    'en': 'Delete account',
  },
  'delete_account_countdown': {
    'ru': 'Удалить · {seconds} с',
    'kk': 'Жою · {seconds} с',
    'en': 'Delete · {seconds}s',
  },
  'delete_account_message': {
    'ru':
        'Вы уверены? Действие необратимо, а накопленные бонусы будут удалены.',
    'kk':
        'Сенімдісіз бе? Бұл әрекетті қайтаруға болмайды, жиналған бонустар жойылады.',
    'en':
        'Are you sure? This cannot be undone and all accumulated bonuses will be deleted.',
  },
  'personal_title': {
    'ru': 'Личные данные',
    'kk': 'Жеке деректер',
    'en': 'Personal data',
  },
  'city_label': {'ru': 'Город', 'kk': 'Қала', 'en': 'City'},
  'select_city': {
    'ru': 'Выберите город',
    'kk': 'Қаланы таңдаңыз',
    'en': 'Select a city',
  },
  'birthdate_label': {
    'ru': 'Дата рождения',
    'kk': 'Туған күні',
    'en': 'Date of birth',
  },
  'date_hint': {'ru': 'ДД.ММ.ГГГГ', 'kk': 'КК.АА.ЖЖЖЖ', 'en': 'DD.MM.YYYY'},
  'invalid_date': {
    'ru': 'Введите корректную дату.',
    'kk': 'Дұрыс күнді енгізіңіз.',
    'en': 'Enter a valid date.',
  },
  'gender_label': {
    'ru': 'Выберите пол',
    'kk': 'Жынысты таңдаңыз',
    'en': 'Select gender',
  },
  'gender_male': {'ru': 'Мужской', 'kk': 'Ер', 'en': 'Male'},
  'gender_female': {'ru': 'Женский', 'kk': 'Әйел', 'en': 'Female'},
  'name_label': {'ru': 'Имя', 'kk': 'Аты', 'en': 'First name'},
  'surname_label': {'ru': 'Фамилия', 'kk': 'Тегі', 'en': 'Last name'},
  'email_label': {'ru': 'E-mail', 'kk': 'E-mail', 'en': 'Email'},
  'email_verified': {'ru': 'Подтверждён', 'kk': 'Расталған', 'en': 'Verified'},
  'checkout_payment_title': {
    'ru': 'Способ оплаты',
    'kk': 'Төлем тәсілі',
    'en': 'Payment method',
  },
  'checkout_card_payment': {
    'ru': 'Оплата картой',
    'kk': 'Картамен төлеу',
    'en': 'Pay by card',
  },
  'checkout_choose_card': {
    'ru': 'Выберите карту',
    'kk': 'Картаны таңдаңыз',
    'en': 'Choose a card',
  },
  'checkout_add_new_card': {
    'ru': 'Добавить новую карту',
    'kk': 'Жаңа карта қосу',
    'en': 'Add a new card',
  },
  'payment_methods_title': {
    'ru': 'Сохранённые карты',
    'kk': 'Сақталған карталар',
    'en': 'Saved cards',
  },
  'payment_methods_card': {
    'ru': 'Банковская карта',
    'kk': 'Банк картасы',
    'en': 'Bank card',
  },
  'payment_methods_add': {
    'ru': 'Добавить карту',
    'kk': 'Карта қосу',
    'en': 'Add card',
  },
  'payment_methods_add_error': {
    'ru': 'Не удалось привязать карту.',
    'kk': 'Картаны байланыстыру мүмкін болмады.',
    'en': 'Could not link the card.',
  },
  'payment_methods_limit_reached': {
    'ru': 'Можно сохранить не более 3 карт.',
    'kk': '3 картадан артық сақтауға болмайды.',
    'en': 'You can save up to 3 cards.',
  },
  'payment_methods_empty': {
    'ru': 'Сохранённых карт пока нет.',
    'kk': 'Сақталған карта жоқ.',
    'en': 'No saved cards yet.',
  },
  'payment_methods_loading': {
    'ru': 'Загружаем сохранённые карты…',
    'kk': 'Сақталған карталар жүктелуде…',
    'en': 'Loading saved cards…',
  },
  'payment_methods_default': {
    'ru': 'Основная',
    'kk': 'Негізгі',
    'en': 'Default',
  },
  'payment_methods_expiry': {'ru': 'до', 'kk': 'дейін', 'en': 'expires'},
  'payment_methods_make_default': {
    'ru': 'Сделать основной',
    'kk': 'Негізгі ету',
    'en': 'Make default',
  },
  'payment_methods_remove': {
    'ru': 'Удалить карту',
    'kk': 'Картаны жою',
    'en': 'Remove card',
  },
  'payment_methods_remove_title': {
    'ru': 'Удалить сохранённую карту?',
    'kk': 'Сақталған картаны жою керек пе?',
    'en': 'Remove saved card?',
  },
  'payment_methods_remove_message': {
    'ru': 'Для следующей оплаты реквизиты карты придётся ввести заново.',
    'kk': 'Келесі төлемде карта деректерін қайта енгізу қажет болады.',
    'en': 'You will need to enter the card details again next time.',
  },
  'payment_methods_load_error': {
    'ru': 'Не удалось загрузить сохранённые карты.',
    'kk': 'Сақталған карталарды жүктеу мүмкін болмады.',
    'en': 'Could not load saved cards.',
  },
  'payment_methods_update_error': {
    'ru': 'Не удалось выбрать основную карту.',
    'kk': 'Негізгі картаны таңдау мүмкін болмады.',
    'en': 'Could not select the default card.',
  },
  'payment_methods_remove_error': {
    'ru': 'Не удалось удалить карту.',
    'kk': 'Картаны жою мүмкін болмады.',
    'en': 'Could not remove the card.',
  },
  'card_setup_confirm': {
    'ru': 'Привязка карты',
    'kk': 'Картаны байланыстыру',
    'en': 'Link card',
  },
  'card_setup_resume': {
    'ru': 'Продолжить добавление карты',
    'kk': 'Карта қосуды жалғастыру',
    'en': 'Continue linking card',
  },
  'card_setup_pending_hint': {
    'ru':
        'Привязка карты ещё не завершена. Продолжите её или проверьте результат. Повторная привязка пока не нужна.',
    'kk':
        'Картаны байланыстыру әлі аяқталған жоқ. Жалғастырыңыз немесе нәтижені тексеріңіз. Қайта байланыстырудың қажеті жоқ.',
    'en':
        'Card linking is not complete yet. Continue or check the result. You do not need to start again.',
  },
  'card_setup_check_unavailable': {
    'ru':
        'Пока не удалось проверить результат. Операция сохранена — проверьте её после восстановления связи.',
    'kk':
        'Нәтижені тексеру әзірге мүмкін болмады. Операция сақталды — байланыс қалпына келгенде тексеріңіз.',
    'en':
        'The result could not be verified yet. Your operation is saved; check it when the connection returns.',
  },
  'card_setup_cancel_error': {
    'ru': 'Не удалось закрыть привязку карты. Попробуйте ещё раз.',
    'kk': 'Картаны байланыстыруды жабу мүмкін болмады. Қайта көріңіз.',
    'en': 'Could not close card linking. Please try again.',
  },
  'payment_methods_verification_hint': {
    'ru':
        'Для проверки карты банк временно спишет 30 ₸ и автоматически вернёт их. Реквизиты вводятся на защищённой странице ForteBank.',
    'kk':
        'Картаны тексеру үшін банк уақытша 30 ₸ алып, автоматты түрде қайтарады. Деректер ForteBank-тің қорғалған бетінде енгізіледі.',
    'en':
        'The bank will temporarily charge 30 ₸ to verify your card and refund it automatically. Enter card details on the secure ForteBank page.',
  },
  'payment_methods_add_unavailable': {
    'ru':
        'Добавление карт временно недоступно. Заказ можно оплатить на странице банка без сохранения карты.',
    'kk':
        'Карта қосу уақытша қолжетімсіз. Тапсырысты картаны сақтамай банк бетінде төлеуге болады.',
    'en':
        'Card linking is temporarily unavailable. You can pay on the bank page without saving a card.',
  },
  'checkout_hosted_payment_hint': {
    'ru': 'Оплата на защищённой странице банка. Сохранять карту не требуется.',
    'kk': 'Банктің қорғалған бетінде төлеу. Картаны сақтау қажет емес.',
    'en': 'Pay on the secure bank page. Saving a card is not required.',
  },
  'card_setup_verifying': {
    'ru': 'Проверяем карту',
    'kk': 'Картаны тексеріп жатырмыз',
    'en': 'Verifying card',
  },
  'card_setup_success': {
    'ru': 'Карта сохранена',
    'kk': 'Карта сақталды',
    'en': 'Card saved',
  },
  'card_setup_saved_refund_pending': {
    'ru': 'Карта сохранена. Возврат 30 ₸ обрабатывается банком.',
    'kk': 'Карта сақталды. 30 ₸ қайтаруды банк өңдеп жатыр.',
    'en': 'Card saved. The bank is processing the 30 ₸ refund.',
  },
  'card_setup_failed': {
    'ru': 'Карта не сохранена',
    'kk': 'Карта сақталмады',
    'en': 'Card not saved',
  },
  'card_setup_failed_hint': {
    'ru':
        'Карта не сохранена. Если банк временно зарезервировал сумму для проверки, резерв снимется автоматически.',
    'kk':
        'Карта сақталмады. Банк тексеру үшін соманы уақытша бұғаттаса, бұғаттау автоматты түрде алынады.',
    'en':
        'The card was not saved. If the bank placed a temporary verification hold, it will be released automatically.',
  },
  'card_setup_cancelled': {
    'ru': 'Добавление карты отменено.',
    'kk': 'Карта қосу тоқтатылды.',
    'en': 'Card linking was cancelled.',
  },
  'card_setup_token_missing': {
    'ru':
        'Карта не сохранена. Повторите и включите «Сохранить карту» на странице банка.',
    'kk':
        'Карта сақталмады. Қайталап, банк бетінде «Картаны сақтау» опциясын қосыңыз.',
    'en':
        'The card was not saved. Try again and turn on “Save card” on the bank page.',
  },
  'support_message': {
    'ru': 'Напишите нам в Telegram — мы поможем.',
    'kk': 'Telegram-да бізге жазыңыз — көмектесеміз.',
    'en': 'Message us on Telegram and we will help.',
  },
  'about_app_body': {
    'ru': 'Программа лояльности Bulka. Версия 1.0.0.',
    'kk': 'Bulka адалдық бағдарламасы. 1.0.0 нұсқасы.',
    'en': 'Bulka loyalty program. Version 1.0.0.',
  },
  'tier_status': {
    'ru': 'Статус: {name} ({percent}%)',
    'kk': 'Мәртебе: {name} ({percent}%)',
    'en': 'Status: {name} ({percent}%)',
  },
  'tier_level': {
    'ru': 'Уровень {level} из {total}',
    'kk': '{total} деңгейдің {level}-і',
    'en': 'Level {level} of {total}',
  },
  'tier_max': {
    'ru': 'У вас максимальный статус {name} и кэшбэк {percent}%.',
    'kk': 'Сізде ең жоғары {name} мәртебесі және {percent}% кэшбэк бар.',
    'en': 'You have the highest {name} status with {percent}% cashback.',
  },
  'tier_next': {
    'ru': 'До статуса {name} ({percent}%) осталось покупок на {remaining} ₸.',
    'kk':
        '{name} ({percent}%) мәртебесіне дейін {remaining} ₸ сомасында сатып алу қалды.',
    'en': 'Spend {remaining} ₸ more to reach {name} ({percent}%).',
  },
  'tier_current': {
    'ru': 'Ваш текущий кэшбэк — {percent}%.',
    'kk': 'Қазіргі кэшбэк — {percent}%.',
    'en': 'Your current cashback is {percent}%.',
  },
  'tier_base': {'ru': 'Базовый', 'kk': 'Негізгі', 'en': 'Base'},
  'loyalty_cashback_level': {
    'ru': 'Ваш уровень кешбэка',
    'kk': 'Кешбэк деңгейіңіз',
    'en': 'Your cashback level',
  },
  'loyalty_bonus_balance': {
    'ru': 'Баланс бонусов',
    'kk': 'Бонус балансы',
    'en': 'Bonus balance',
  },
  'loyalty_bonus_rate': {
    'ru': '1 бонус = 1 ₸',
    'kk': '1 бонус = 1 ₸',
    'en': '1 bonus = 1 ₸',
  },
  'loyalty_personal_account': {
    'ru': 'Личный счёт',
    'kk': 'Жеке шот',
    'en': 'Personal account',
  },
  'tier_bronze': {'ru': 'Бронза', 'kk': 'Қола', 'en': 'Bronze'},
  'tier_silver': {'ru': 'Серебро', 'kk': 'Күміс', 'en': 'Silver'},
  'tier_gold': {'ru': 'Золото', 'kk': 'Алтын', 'en': 'Gold'},
  'tier_platinum': {'ru': 'Платина', 'kk': 'Платина', 'en': 'Platinum'},
};
