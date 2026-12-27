// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get libraryAll => 'Все';

  @override
  String get libraryFrequent => 'Часто слушаю';

  @override
  String get libraryFastScroll => 'Быстрая прокрутка песен';

  @override
  String get libraryNoHearts =>
      'Нажмите сердечко у песни, чтобы она появилась здесь.';

  @override
  String get libraryNoFrequent =>
      'Здесь появятся песни, которые вы послушали хотя бы дважды.';

  @override
  String get libraryNoOfflineMatch => 'В этой подборке нет офлайн-копий.';

  @override
  String get libraryFavoriteSaved => 'Добавлено в избранное';

  @override
  String get libraryFavoriteRemoved => 'Удалено из избранного';

  @override
  String get libraryFavoriteFailed => 'Не удалось изменить избранное';

  @override
  String get vizMode => 'Вид визуализатора';

  @override
  String get vizVinyl => 'Винил';

  @override
  String get vizSpectrum => 'Спектр';

  @override
  String get vizWave => 'Волна';

  @override
  String get lyricsAutoNew => 'Тексты для новых песен';

  @override
  String get lyricsAutoNewHint =>
      'Искать тексты после добавления файлов или импорта плейлиста. Старую библиотеку не сканировать.';

  @override
  String get lyricsAutoAllHint => 'Уже включено в поиск по всей библиотеке';

  @override
  String get lyricsFindAdded => 'Найти тексты';

  @override
  String lyricsNewOffer(Object count) {
    return 'Новые песни без текста · $count';
  }

  @override
  String lyricsBatchResult(Object found, Object total) {
    return 'Найдено текстов · $found из $total';
  }

  @override
  String get lyricsRetryMissing => 'Повторить для пропущенных';

  @override
  String get lyricsNoneMissing => 'Для всех песен уже есть тексты';

  @override
  String get lyricsBatchFailed =>
      'Не удалось завершить поиск текстов. Попробуйте ещё раз.';

  @override
  String get lyricsForImport => 'Найти тексты для плейлиста';

  @override
  String get cachedInLibrary => 'Доступно офлайн';

  @override
  String get cachedLibraryFilter => 'Офлайн-копии';

  @override
  String get cachedFilterHint => 'Показать только офлайн-копии из сервисов';

  @override
  String importStorageSummary(Object cached, Object local, Object online) {
    return 'Свои файлы — $local · Офлайн — $cached · Только онлайн — $online';
  }

  @override
  String get importCachedNote =>
      'Офлайн-копии видны в «Библиотека → Песни». При очистке кэша они удаляются с устройства.';

  @override
  String get importOfflineAction => 'В библиотеку';

  @override
  String get cacheRemoveFailed =>
      'Не удалось удалить копию. Остановите воспроизведение и попробуйте снова.';

  @override
  String get catalogOpenYandex => 'Открыть в Яндекс Музыке';

  @override
  String get wrapMainArtist => 'Главный исполнитель';

  @override
  String get playlistImportShort => 'Ссылка или файл';

  @override
  String get playlistStatsShort => 'История и итоги';

  @override
  String get playlistMine => 'Мои плейлисты';

  @override
  String get playlistFilter => 'Найти плейлист';

  @override
  String get playlistSortMenu => 'Порядок плейлистов';

  @override
  String get playlistByTime => 'По дате изменения';

  @override
  String get playlistByName => 'По названию';

  @override
  String get playlistByCount => 'Сначала большие';

  @override
  String get playlistNoneFound => 'Плейлисты не найдены';

  @override
  String get playlistClearFilter => 'Очистить поиск';

  @override
  String get catalogOnSite => 'На сайте';

  @override
  String get catalogSearchHint => 'Трек или исполнитель';

  @override
  String get wrapEntireHistory => 'Вся история';

  @override
  String get servicesKeys => 'Ключи API';

  @override
  String get servicesSetup => 'Настроить';

  @override
  String get servicesIssue => 'Проверьте настройки';

  @override
  String get servicesKeysInfo =>
      'Только для сервисов, которым нужны ваши ключи.';

  @override
  String get servicesCacheHint => 'Копии треков и место на диске';

  @override
  String get servicesClear => 'Удалить офлайн-копии?';

  @override
  String get servicesClearHint =>
      'Исходные файлы и плейлисты останутся на устройстве.';

  @override
  String get settingsFind => 'Поиск по настройкам';

  @override
  String get settingsFindNone => 'Таких настроек нет';

  @override
  String get settingsFindHint =>
      'Попробуйте «громкость», «Discord» или «тема».';

  @override
  String get settingsLibraryCare => 'Обслуживание медиатеки';

  @override
  String get settingsVisualExtras => 'Элементы плеера';

  @override
  String get settingsSystem => 'Приложение и устройства';

  @override
  String get settingsMusic => 'Музыка';

  @override
  String get settingsServices => 'Сервисы';

  @override
  String get settingsWindowsGeneral => 'Окно и производительность';

  @override
  String get settingsWindowsHint => 'Трей, Discord и клавиши';

  @override
  String get settingsSeekHint => 'Вид, цвет и анимация';

  @override
  String get settingsOnlineHint => 'Поиск, аккаунты и офлайн-файлы';

  @override
  String get settingsServicesHint => 'Поиск, вход и кеш';

  @override
  String get settingsImportHint => 'По ссылке, из аккаунта или файла';

  @override
  String get settingsPrivacyHint => 'Разрешения и передача данных';

  @override
  String get settingsBackupHint => 'Сохранение, перенос и синхронизация';

  @override
  String get settingsAboutHint => 'Обновления и диагностика';

  @override
  String get settingsAccount => 'Аккаунты и доступ';

  @override
  String get settingsCache => 'Офлайн-файлы';

  @override
  String get settingsNetworkTerms =>
      'логин скачать кэш поток скачивание авторизация Яндекс Музыка';

  @override
  String get settingsDiscordTerms => 'дискорд дс активность статус';

  @override
  String get settingsHotkeyTerms => 'сочетания клавиатура хоткеи';

  @override
  String get settingsSeekTerms => 'прогресс волна таймлайн';

  @override
  String get settingsFxTerms => 'эквалайзер бас кроссфейд переход';

  @override
  String get settingsLookTerms => 'цвет темная светлая язык';

  @override
  String get settingsSoundTerms => 'нормализация громкость выравнивание';

  @override
  String get settingsSongWords => 'субтитры слова текст сдвиг';

  @override
  String get settingsFilesTerms => 'сканирование папки файлы скан дубли';

  @override
  String get settingsRoomTerms =>
      'комната совместное прослушивание сессия вместе сервер';

  @override
  String get settingsBackupTerms => 'бэкап перенос устройства экспорт импорт';

  @override
  String get settingsPrivacyTerms =>
      'приватность микрофон данные конфиденциальность разрешения';

  @override
  String get discordMusic => 'Музыка';

  @override
  String get discordPlayerStyle => 'Плеер';

  @override
  String get discordClassicStyle => 'Классика';

  @override
  String get discordMinimalStyle => 'Приватно';

  @override
  String get discordHidePaused => 'Скрывать на паузе';

  @override
  String get discordPausedHidden =>
      'Статус скрыт до продолжения воспроизведения';

  @override
  String get discordMinimalHint =>
      'Отображается только состояние плеера. Трек, время и комната скрыты.';

  @override
  String get discordBasic => 'Discord принял упрощённую карточку без ссылок.';

  @override
  String get discordRefused =>
      'Discord отклонил статус. Попробуйте другое оформление.';

  @override
  String get discordPreview => 'Пример в профиле';

  @override
  String get discordExample => 'Пример трека';

  @override
  String get discordPreviewHint =>
      'Вид карточки задаёт Discord. Кнопки видят только другие пользователи.';

  @override
  String get discordSetupTitle => 'ID приложения';

  @override
  String get discordIdHint =>
      'Оставьте поле пустым для встроенного приложения Prism.';

  @override
  String get discordIdInvalid => 'Укажите ID приложения из 17–20 цифр.';

  @override
  String get discordAudius => 'Открыть в Audius';

  @override
  String get discordStatusHint => 'Показывать музыку в профиле.';

  @override
  String get discordListenLabel => 'Слушает Prism';

  @override
  String get catalogEnterOnline =>
      'Введи запрос для поиска в выбранных сервисах';

  @override
  String get audiusDescribe =>
      'Поиск и воспроизведение открытых треков без аккаунта.';

  @override
  String get catalogSourceHint =>
      'Поиск в каталоге и переход к треку на сайте сервиса.';

  @override
  String catalogOpen(Object service) {
    return 'Открыть в $service';
  }

  @override
  String catalogEnable(Object service) {
    return 'Включить $service?';
  }

  @override
  String get catalogActivate => 'Включить';

  @override
  String get catalogSearchSource =>
      'Запрос получит выбранный сервис. Отключить его можно в разделе «Онлайн-сервисы».';

  @override
  String get catalogLocal => 'Найти в медиатеке';

  @override
  String get catalogCopy => 'Скопировать ссылку на трек';

  @override
  String get catalogOnWeb => 'Искать на сайте';

  @override
  String get catalogMore => 'Все результаты';

  @override
  String get catalogFewer => 'Свернуть';

  @override
  String get catalogMinChars =>
      'Введите хотя бы два символа для онлайн-поиска.';

  @override
  String get catalogMode => 'Каталог';

  @override
  String get catalogChoose => 'Выберите источник поиска';

  @override
  String get catalogOnline => 'Слушать в Prism';

  @override
  String get catalogAppleHint =>
      'Поиск треков и переход в Apple Music. Плейлисты по ссылке читаются с открытых страниц.';

  @override
  String get catalogDeezerHint =>
      'Поиск треков и импорт открытых альбомов и плейлистов.';

  @override
  String get wrapAllEditions => 'Все выпуски';

  @override
  String get wrapChapters => 'Главы';

  @override
  String get wrapStartEnd => 'От первой до последней';

  @override
  String get wrapOpening => 'Первое прослушивание';

  @override
  String get wrapClosing => 'Последнее прослушивание';

  @override
  String get wrapMix => 'Любимые треки';

  @override
  String get wrapPlayMix => 'Слушать подборку';

  @override
  String get wrapAvgDay => 'В день с музыкой';

  @override
  String get wrapArtistShare => 'Доля прослушиваний';

  @override
  String get wrapChange => 'Как менялось время';

  @override
  String get wrapShow => 'Открыть историю';

  @override
  String get wrapAppearance => 'Цвета карточек';

  @override
  String get wrapHeat => 'Время по дням недели и часам';

  @override
  String get wrapCurrentEdition => 'Текущие выпуски';

  @override
  String get wrapStreakDaily => 'Дней подряд';

  @override
  String get wrapUnique => 'Разных треков';

  @override
  String get wrapDayCount => 'Дней с музыкой';

  @override
  String get roomLobby => 'Создайте комнату или войдите по коду.';

  @override
  String get roomStart => 'Ваша комната';

  @override
  String get roomSource =>
      'У каждого играет своя копия. Синхронизируются очередь и воспроизведение.';

  @override
  String get roomWifi => 'Только Wi-Fi';

  @override
  String get roomOnline => 'Интернет и Wi-Fi';

  @override
  String get roomServer =>
      'Имена и названия треков пройдут через сервер. Поделитесь кодом только с друзьями.';

  @override
  String get roomLocal =>
      'Друзья в этой сети увидят комнату и смогут войти напрямую.';

  @override
  String get roomPaste => 'Вставить код или приглашение';

  @override
  String get roomPeople => 'В комнате';

  @override
  String get roomCode => 'Код комнаты';

  @override
  String get roomPeopleActive => 'Слушает';

  @override
  String get roomControls => 'Управление и звук';

  @override
  String get roomYou => 'Вы';

  @override
  String get roomNoInvite => 'В буфере обмена нет приглашения Prism';

  @override
  String get roomClipboardError => 'Буфер обмена недоступен';

  @override
  String get roomEqHint =>
      'Гости смогут включить ваши настройки на время сеанса.';

  @override
  String get roomEmpty => 'Выберите трек в плеере, чтобы начать.';

  @override
  String get importApiNotice =>
      'Поиск только среди своих файлов. Через 28 дней или при отключении аккаунта данные сервиса очищаются. Файлы и треки в плейлисте остаются.';

  @override
  String get importForgetOldLogin =>
      'Удалить данные прежнего входа в Яндекс Музыку';

  @override
  String get importResume => 'Продолжить импорт';

  @override
  String get importIncomplete =>
      'Получена только часть списка. Повторите синхронизацию.';

  @override
  String get importAccounts => 'Подключённые аккаунты';

  @override
  String get importLinksOnly => 'Только ссылки и экспорт';

  @override
  String get importDesktopOnly => 'Вход через Google доступен на Windows';

  @override
  String get importReconnect => 'Войти заново';

  @override
  String get importReadingPages => 'Получаем треки…';

  @override
  String get importLooking => 'Идёт поиск…';

  @override
  String get importAvailable => 'Онлайн · без файла';

  @override
  String get bgAfterglow => 'После заката';

  @override
  String get bgAfterglowDesc =>
      'Перемещайте солнце по небу. Коснитесь воды, чтобы разбить отражение.';

  @override
  String get bgSilk => 'Шёлк';

  @override
  String get bgSilkDesc =>
      'Раздвигайте складки шёлка. Касание пускает волну вдоль каждой ленты.';

  @override
  String get miniLayout => 'Сменить вид мини-плеера';

  @override
  String get lyricsShowNext => 'Показывать следующую строку';

  @override
  String get shareSessionEq => 'Поделиться эквалайзером';

  @override
  String get followSessionEq => 'Эквалайзер ведущего';

  @override
  String get followSessionEqHint =>
      'Только на время сеанса. Громкость остаётся вашей.';

  @override
  String get keepQueue => 'Сохранить доступные треки в плейлист';

  @override
  String get syncWifi => 'Wi-Fi';

  @override
  String get syncFiles => 'Файлы';

  @override
  String get syncWifiGuide =>
      'Подключите оба устройства к одной доверенной сети. На одном выберите отправку, на другом — приём. Оставьте оба окна открытыми.';

  @override
  String get syncSend => 'Отправить медиатеку';

  @override
  String get syncReceive => 'Принять';

  @override
  String get syncWifiAudio =>
      'До закрытия окна второе устройство сможет получить любой локальный трек. Передавайте только те файлы, которыми вправе делиться.';

  @override
  String get syncNetwork => 'Адрес сети';

  @override
  String get syncNetworkHelp => 'Выберите адрес вашей домашней сети.';

  @override
  String get syncAddress => 'IP-адрес отправителя';

  @override
  String get syncPin => 'Разовый код';

  @override
  String get syncFingerprint => 'Отпечаток';

  @override
  String get syncCompare => 'Отпечатки на обоих экранах совпадают';

  @override
  String get syncPairHint =>
      'Сверьте отпечатки перед вводом кода. Если они разные, закройте окно.';

  @override
  String get syncWait =>
      'На втором устройстве нажмите «Принять», укажите этот адрес и сверьте отпечатки. Сеанс закроется через 10 минут бездействия.';

  @override
  String get syncLinked => 'Устройство подключено';

  @override
  String get syncSent => 'Файлов передано';

  @override
  String get syncEnded => 'Сеанс обмена закрыт';

  @override
  String get syncLanError =>
      'Не удалось подключиться. Проверьте адрес, код и доступ к локальной сети. Если сеанс закончился, откройте новый.';

  @override
  String get syncScan => 'Подготовка медиатеки…';

  @override
  String get syncNoSpace => 'Не хватает места для выбранных файлов.';

  @override
  String get syncLocalOnly =>
      'Будут переданы только избранное, плейлисты и сведения о треках.';

  @override
  String get syncReady => 'Доступные файлы';

  @override
  String get syncReviewFiles =>
      'Счётчики учитывают треки, которые уже есть на устройстве. Включите копирование недостающих файлов, чтобы добавить их при объединении.';

  @override
  String get syncPrivacy =>
      'После привязки Prism передаёт по локальной сети медиатеку, локальные файлы, историю, плейлисты, правки, тексты, темы, очередь и общие настройки. Ключи пары хранятся в защищённом хранилище до отвязки. Данные входа остаются на устройстве.';

  @override
  String get sourcePlaylist => 'Плейлист';

  @override
  String get sourcePhoto => 'Скриншот';

  @override
  String get sourceAudio => 'Аудиофайлы';

  @override
  String get sourceDevice => 'Память или облако';

  @override
  String get sourceHint => 'Ссылка добавит список треков.';

  @override
  String get transferTitle => 'Копирование файлов';

  @override
  String get transferSaved => 'Сохранено';

  @override
  String get transferRetry => 'Повторить неудачные';

  @override
  String get transferClear => 'Скрыть завершённые';

  @override
  String get cacheRetry => 'Повторить';

  @override
  String get cacheCancel => 'Отменить сохранение';

  @override
  String get trashEmpty => 'Корзина пуста';

  @override
  String get trashForget => 'Убрать из корзины';

  @override
  String get trashForgetHint =>
      'Восстановить эти данные из корзины больше не получится. Файлы останутся на диске.';

  @override
  String get trashRescan => 'Повторный поиск';

  @override
  String get deviceHub => 'Телефон и ПК';

  @override
  String get deviceHint => 'Синхронизация по QR-коду и пульт';

  @override
  String get deviceScan => 'Сканировать QR-код';

  @override
  String get devicePrompt => 'Наведите камеру на QR-код в Prism на ПК';

  @override
  String get deviceManualDetails => 'Адрес и код для ручного ввода';

  @override
  String get deviceMore => 'Управление связью';

  @override
  String get deviceQrWrong =>
      'Нужен QR-код из Prism на вашем ПК. Покажите новый код и повторите попытку.';

  @override
  String get deviceQrDenied =>
      'Нет доступа к камере. Разрешите его в настройках Android или введите адрес и код вручную.';

  @override
  String get deviceQrUnavailable =>
      'Не удалось открыть сканер. Введите адрес и код вручную.';

  @override
  String get deviceConfirm => 'Связать с этим ПК?';

  @override
  String get deviceQrCompare =>
      'Проверьте, что этот адрес и отпечаток показаны на вашем ПК.';

  @override
  String get deviceSearch =>
      'синк компьютер телефон пк вайфай устройства код пульт qr';

  @override
  String get privacyPermCamera => 'Камера';

  @override
  String get privacyPermCameraWhy =>
      'Только для сканирования QR-кода по вашей команде. Кадры обрабатываются на телефоне и не сохраняются.';

  @override
  String get pcRemote => 'Пульт ПК';

  @override
  String get pcAllow => 'Управление с телефона';

  @override
  String get pcAllowHint =>
      'Связанный телефон сможет менять треки, громкость Prism и избранное на этом ПК.';

  @override
  String get pcDenied =>
      'На ПК откройте «Импорт → Телефон и ПК» и включите «Управление с телефона».';

  @override
  String get pcOffline =>
      'Нет связи с плеером. Откройте Prism 2.3 или новее на ПК в той же сети.';

  @override
  String get pcEmpty =>
      'Откройте песню на ПК, чтобы управлять воспроизведением.';

  @override
  String get pcChanged => 'Очередь на ПК изменилась. Выберите ещё раз.';

  @override
  String get pcVolume => 'Громкость на ПК';

  @override
  String get pcPosition => 'Позиция в треке';

  @override
  String get pcCurrent => 'К текущей песне';

  @override
  String get pcPlaying => 'Воспроизведение на ПК';

  @override
  String get pcPaused => 'На ПК на паузе';

  @override
  String get pcPrivacy =>
      'Если вы включили пульт, связанный телефон получает данные о текущей песне и очереди и может управлять Prism на ПК.';

  @override
  String get syncDevices => 'Синхронизация устройств';

  @override
  String get syncDevicesHint =>
      'Свяжите телефон и компьютер для автосинхронизации или перенесите медиатеку один раз.';

  @override
  String get deviceGuide =>
      'Подключите телефон и ПК к одной домашней сети. Откройте «Импорт → Телефон и ПК» на обоих устройствах.';

  @override
  String get deviceScope =>
      'Prism объединит музыку, плейлисты, историю, очередь, правки и настройки.';

  @override
  String get deviceWarning =>
      'Удаления тоже синхронизируются. Файлы на диске останутся. Подключайте только свои устройства.';

  @override
  String get deviceShow => 'Показать QR-код';

  @override
  String get deviceEnter => 'Ввести адрес и код';

  @override
  String get deviceManual => 'Разовый перенос';

  @override
  String get deviceIp => 'IP-адрес компьютера';

  @override
  String get deviceInvite =>
      'В Prism на телефоне выберите «Импорт → Телефон и ПК → Сканировать QR-код». Код действует 10 минут. Никому его не отправляйте.';

  @override
  String get devicePair => 'Связать и синхронизировать';

  @override
  String get devicePaired => 'Устройства связаны';

  @override
  String get deviceAuto =>
      'Автообмен каждую минуту, пока Prism открыт на обоих устройствах.';

  @override
  String get deviceSyncing => 'Синхронизация медиатек…';

  @override
  String get deviceNow => 'Синхронизировать сейчас';

  @override
  String get deviceLast => 'Последняя синхронизация';

  @override
  String get deviceWaiting => 'Ожидание второго устройства';

  @override
  String get deviceReconnect => 'Изменить адрес';

  @override
  String get deviceForget => 'Отвязать устройство';

  @override
  String get deviceForgetHint =>
      'Синхронизация здесь остановится. Обе копии медиатеки сохранятся. Для новой привязки отвяжите второе устройство тоже.';

  @override
  String get deviceResume => 'Возобновить синхронизацию';

  @override
  String get deviceOffline =>
      'Не удалось завершить синхронизацию. Оставьте оба приложения открытыми в одной сети и проверьте адрес. Prism повторит попытку автоматически.';

  @override
  String get deviceChanged =>
      'Медиатека изменилась во время передачи. Prism повторит попытку.';

  @override
  String get deviceSaveFailed =>
      'Не удалось сохранить привязку. Проверьте защищённое хранилище устройства.';

  @override
  String get deviceConnecting => 'Подключение…';

  @override
  String get syncGuide =>
      'Создайте копию и перенесите её на другое устройство через USB или облако. Для обратного обмена повторите шаги в другую сторону. Настройки и аккаунты не переносятся.';

  @override
  String get syncAudio => 'Включить все локальные аудиофайлы';

  @override
  String get syncAudioHint =>
      'Потребуется место для копии медиатеки. Выбирайте личную папку, доступную для записи. Переносите только файлы, которыми вправе делиться.';

  @override
  String get syncExport => 'Создать копию';

  @override
  String get syncOpen => 'Открыть файл JSON';

  @override
  String get syncFolder => 'Открыть папку с копией';

  @override
  String get syncMerge => 'Добавить недостающее';

  @override
  String get syncReview =>
      'Местные записи и порядок сохранятся. Плейлисты с одинаковым названием объединятся. Если есть несколько вариантов, Prism пропустит их.';

  @override
  String get syncLists => 'Плейлисты с дополнениями';

  @override
  String get syncEntries => 'Новые записи в плейлистах';

  @override
  String get syncLikes => 'Новое в избранном';

  @override
  String get syncMissing => 'Нет на устройстве';

  @override
  String get syncSkipped => 'Неоднозначные плейлисты';

  @override
  String get syncCopyAudio => 'Скопировать недостающие файлы';

  @override
  String get syncFinished => 'Обмен завершён';

  @override
  String get syncError =>
      'Не удалось завершить обмен. Проверьте копию, доступ к папке и свободное место. Уже добавленные файлы сохранятся.';

  @override
  String get syncCancel => 'Остановить после текущего файла';

  @override
  String get discoverMusic => 'Найти музыку';

  @override
  String get discoverMusicHint =>
      'Проверить папки «Музыка», «Загрузки» и музыку в OneDrive, если он подключён на ПК.';

  @override
  String get transferChanged =>
      'Файл изменился или загружен не полностью. Выберите его заново.';

  @override
  String get importDevice => 'На устройстве';

  @override
  String get importReviewNeeded => 'Уточните совпадение';

  @override
  String get importActive => 'Активные импорты';

  @override
  String get importCloud => 'Облако и аудиофайлы';

  @override
  String get importCloudHint =>
      'Свои аудиофайлы можно добавить с устройства или из облака. Для треков по ссылке включите скачивание выше.';

  @override
  String get importNoSpace => 'Недостаточно места';

  @override
  String get importSyncChanges => 'Применить изменения?';

  @override
  String get importAdded => 'Добавлено';

  @override
  String get importRemoved => 'Удалено';

  @override
  String get importMoved => 'Перемещено';

  @override
  String get importQueued => 'В очереди';

  @override
  String get importCancelled => 'Отменено';

  @override
  String get importMore => 'Ещё';

  @override
  String get importRecheck => 'Повторить поиск';

  @override
  String get importCheckAccess =>
      'Проверьте доступ в настройках онлайн-сервисов';

  @override
  String get importSourceLink => 'Открыть источник';

  @override
  String get importPrevious => 'Предыдущая страница';

  @override
  String get importNext => 'Следующая страница';

  @override
  String get importScanFailed => 'Медиатека не смогла прочитать файл';

  @override
  String get importSyncNotice =>
      'Порядок обновится по источнику. Добавленные вами треки сохранятся.';

  @override
  String get bgPrismatic => 'Призма';

  @override
  String get bgPrismaticDesc =>
      'Поворачивайте призму и меняйте угол луча. Нажмите, чтобы раскрыть спектр.';

  @override
  String get bgBlackHole => 'Чёрная дыра';

  @override
  String get bgBlackHoleDesc =>
      'Меняйте наклон диска. Коснитесь звёздного неба, чтобы отправить звезду на орбиту.';

  @override
  String get bgFractalDream => 'Сон фрактала';

  @override
  String get bgFractalDreamDesc =>
      'Выберите ветвь фрактала и нажмите, чтобы приблизиться к ней.';

  @override
  String get bgLiquidChrome => 'Жидкий хром';

  @override
  String get bgLiquidChromeDesc =>
      'Потяните металл за собой или коснитесь поверхности, чтобы поднять каплю.';

  @override
  String get bgRainyWindow => 'Дождь за окном';

  @override
  String get bgRainyWindowDesc =>
      'Проведите по запотевшему стеклу, чтобы рассмотреть огни города.';

  @override
  String get bgAsciiGlyphs => 'Шкала ASCII';

  @override
  String get bgTurbulence => 'Завихрения';

  @override
  String get bgPerspective => 'Перспектива';

  @override
  String get bgWaveHeight => 'Высота волн';

  @override
  String get bgGalacticTilt => 'Наклон диска';

  @override
  String get bgDispersion => 'Рассеивание света';

  @override
  String get bgDiskWidth => 'Ширина диска';

  @override
  String get bgFractalWarp => 'Деформация фрактала';

  @override
  String get bgReflectivity => 'Отражение света';

  @override
  String get bgRefraction => 'Преломление';

  @override
  String get bgHorizonSize => 'Размер горизонта событий';

  @override
  String get bgFractalZoom => 'Приближение камеры';

  @override
  String get bgDropSize => 'Размер капель';

  @override
  String nSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песни',
      many: '$count песен',
      few: '$count песни',
      one: '$count песня',
    );
    return '$_temp0';
  }

  @override
  String nAlbums(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count альбома',
      many: '$count альбомов',
      few: '$count альбома',
      one: '$count альбом',
    );
    return '$_temp0';
  }

  @override
  String nPlaylists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count плейлиста',
      many: '$count плейлистов',
      few: '$count плейлиста',
      one: '$count плейлист',
    );
    return '$_temp0';
  }

  @override
  String nFolders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count папки',
      many: '$count папок',
      few: '$count папки',
      one: '$count папка',
    );
    return '$_temp0';
  }

  @override
  String nDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дня',
      many: '$count дней',
      few: '$count дня',
      one: '$count день',
    );
    return '$_temp0';
  }

  @override
  String nTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count раза',
      many: '$count раз',
      few: '$count раза',
      one: '$count раз',
    );
    return '$_temp0';
  }

  @override
  String nPlays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count прослушивания',
      many: '$count прослушиваний',
      few: '$count прослушивания',
      one: '$count прослушивание',
    );
    return '$_temp0';
  }

  @override
  String nDuplicates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дубликата',
      many: '$count дубликатов',
      few: '$count дубликата',
      one: '$count дубликат',
    );
    return '$_temp0';
  }

  @override
  String nGroups(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count группы',
      many: '$count групп',
      few: '$count группы',
      one: '$count группа',
    );
    return '$_temp0';
  }

  @override
  String nCopies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count копии',
      many: '$count копий',
      few: '$count копии',
      one: '$count копия',
    );
    return '$_temp0';
  }

  @override
  String nNewArtists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count новых исполнителя',
      many: '$count новых исполнителей',
      few: '$count новых исполнителя',
      one: '$count новый исполнитель',
    );
    return '$_temp0';
  }

  @override
  String nListening(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count слушают',
      many: '$count слушают',
      few: '$count слушают',
      one: '$count слушает',
    );
    return '$_temp0';
  }

  @override
  String undoFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Вернуть $count песни как было',
      many: 'Вернуть $count песен как было',
      few: 'Вернуть $count песни как было',
      one: 'Вернуть $count песню как было',
    );
    return '$_temp0';
  }

  @override
  String foundInfoFor(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Найдены данные для $count песни',
      many: 'Найдены данные для $count песен',
      few: 'Найдены данные для $count песен',
      one: 'Найдены данные для $count песни',
    );
    return '$_temp0';
  }

  @override
  String skipDuplicates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пропустить $count дубликата',
      many: 'Пропустить $count дубликатов',
      few: 'Пропустить $count дубликата',
      one: 'Пропустить $count дубликат',
    );
    return '$_temp0';
  }

  @override
  String matchNSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Сопоставить $count песни',
      many: 'Сопоставить $count песен',
      few: 'Сопоставить $count песни',
      one: 'Сопоставить $count песню',
    );
    return '$_temp0';
  }

  @override
  String createPlaylistN(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Создать плейлист ($count песни)',
      many: 'Создать плейлист ($count песен)',
      few: 'Создать плейлист ($count песни)',
      one: 'Создать плейлист ($count песня)',
    );
    return '$_temp0';
  }

  @override
  String notMeasuredYet(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песни ещё не измерены',
      many: '$count песен ещё не измерены',
      few: '$count песни ещё не измерены',
      one: '$count песня ещё не измерена',
    );
    return '$_temp0';
  }

  @override
  String songsNotInLibrary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песни нет в этой библиотеке',
      many: '$count песен нет в этой библиотеке',
      few: '$count песен нет в этой библиотеке',
      one: '$count песни нет в этой библиотеке',
    );
    return '$_temp0';
  }

  @override
  String readingNAlbums(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Чтение $count альбома…',
      many: 'Чтение $count альбомов…',
      few: 'Чтение $count альбомов…',
      one: 'Чтение $count альбома…',
    );
    return '$_temp0';
  }

  @override
  String readingNPlaylists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Чтение $count плейлиста…',
      many: 'Чтение $count плейлистов…',
      few: 'Чтение $count плейлистов…',
      one: 'Чтение $count плейлиста…',
    );
    return '$_temp0';
  }

  @override
  String previewNPlaylists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Просмотр · $count плейлиста',
      many: 'Просмотр · $count плейлистов',
      few: 'Просмотр · $count плейлиста',
      one: 'Просмотр · $count плейлист',
    );
    return '$_temp0';
  }

  @override
  String songsFromOrigin(int count, Object origin) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песни из $origin',
      many: '$count песен из $origin',
      few: '$count песни из $origin',
      one: '$count песня из $origin',
    );
    return '$_temp0';
  }

  @override
  String musicFoldersIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count песни. Prism читает файлы mp3, flac, m4a, ogg и wav в этих папках.',
      many:
          '$count песен. Prism читает файлы mp3, flac, m4a, ogg и wav в этих папках.',
      few:
          '$count песни. Prism читает файлы mp3, flac, m4a, ogg и wav в этих папках.',
      one:
          '$count песня. Prism читает файлы mp3, flac, m4a, ogg и wav в этих папках.',
    );
    return '$_temp0';
  }

  @override
  String versionAndSongs(int count, Object version) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Версия $version · $count песни в библиотеке',
      many: 'Версия $version · $count песен в библиотеке',
      few: 'Версия $version · $count песни в библиотеке',
      one: 'Версия $version · $count песня в библиотеке',
    );
    return '$_temp0';
  }

  @override
  String minutesValue(Object m) {
    return '$m мин';
  }

  @override
  String hoursMinutesValue(Object h, Object m) {
    return '$h ч $m мин';
  }

  @override
  String secondsValue(Object s) {
    return '$s с';
  }

  @override
  String dbValue(Object sign, Object value) {
    return '$sign$value дБ';
  }

  @override
  String stValue(Object sign, Object value) {
    return '$sign$value пт';
  }

  @override
  String get notAValidJsonFile => 'Файл не в формате JSON';

  @override
  String get themeFileMustContainAJson =>
      'В файле темы должен быть объект JSON';

  @override
  String unknownFileFormat(Object format) {
    return 'Неизвестный формат файла «$format»';
  }

  @override
  String themeWasMadeWithANewer(Object v) {
    return 'Тема создана в более новой версии Prism (v$v)';
  }

  @override
  String get missingThemeObject => 'Нет объекта «theme»';

  @override
  String invalidThemeValues(Object e) {
    return 'Неверные значения темы: $e';
  }

  @override
  String get audioEffectsAreNotAvailableOn =>
      'Звуковые эффекты недоступны на этой платформе.';

  @override
  String get equalizer => 'Эквалайзер';

  @override
  String get resetToFlat => 'Сбросить';

  @override
  String get saveAsPreset => 'Сохранить как пресет';

  @override
  String get saveEqPreset => 'Сохранить пресет эквалайзера';

  @override
  String get myPreset => 'Мой пресет';

  @override
  String boostOfDbMayClipLower(Object db) {
    return 'Усиление на $db дБ может вызвать перегруз — уменьшите предусиление.';
  }

  @override
  String get aLimiterCatchesPeaksOnWindows =>
      '(В Windows пики срезает лимитер.)';

  @override
  String preset(Object name) {
    return 'пресет «$name»';
  }

  @override
  String get preamp => 'Предусиление';

  @override
  String get bassBoost => 'Усиление басов';

  @override
  String get xOff => 'Выкл.';

  @override
  String get xOn => 'Вкл.';

  @override
  String get cover => 'Обложка';

  @override
  String get theCurrentCoverBlurredAndGrey =>
      'Текущая обложка, размытая и серая. Почти не тратит энергию.';

  @override
  String get matrix => 'Матрица';

  @override
  String get fallingSymbolsTheyLightUpAnd =>
      'Падающие символы. Загораются и огибают курсор, клик запускает ударную волну.';

  @override
  String get constellation => 'Созвездие';

  @override
  String get driftingStarsJoinedByLinesThe =>
      'Плывущие звёзды, соединённые линиями. Курсор притягивает их, клик разбрасывает.';

  @override
  String get ripple => 'Рябь';

  @override
  String get aGridOfDotsLikeA =>
      'Сетка точек как поверхность воды. Курсор оставляет волны, басы создают капли.';

  @override
  String get katakana => 'Катакана';

  @override
  String get x0And1 => '0 и 1';

  @override
  String get hex => 'Hex';

  @override
  String get letters => 'Буквы';

  @override
  String get musicNotes => 'Ноты';

  @override
  String get myOwnText => 'Свой текст';

  @override
  String get dots => 'Точки';

  @override
  String get dashes => 'Чёрточки';

  @override
  String get plusSigns => 'Плюсы';

  @override
  String get trailLength => 'Длина следа';

  @override
  String get lineLength => 'Длина линий';

  @override
  String get waveWidth => 'Ширина волны';

  @override
  String get amountOfRain => 'Плотность дождя';

  @override
  String get numberOfStars => 'Число звёзд';

  @override
  String get dotsPerArea => 'Плотность точек';

  @override
  String get symbolSize => 'Размер символов';

  @override
  String get starSize => 'Размер звёзд';

  @override
  String get dotSize => 'Размер точек';

  @override
  String get background => 'Фон';

  @override
  String get bgAll => 'Все';

  @override
  String get bgScenes => 'Пейзажи';

  @override
  String get bgAbstract => 'Абстракция';

  @override
  String get bgSpace => 'Космос';

  @override
  String get bgDigital => 'Цифровые';

  @override
  String get bgCustomize => 'Настроить';

  @override
  String get bgSources => 'Свои фоны';

  @override
  String get bgCommon => 'Общие настройки';

  @override
  String get bgPlayback => 'Движение и питание';

  @override
  String get bgFullScreen => 'На весь экран';

  @override
  String get bgMissingImage => 'Не удалось открыть картинку.';

  @override
  String get symbols => 'Символы';

  @override
  String get yourSymbols => 'Ваши символы';

  @override
  String get anyLettersOrSymbolsEG =>
      'Любые буквы или символы, например ваше имя';

  @override
  String get shape => 'Форма';

  @override
  String get colors => 'Цвета';

  @override
  String get useTheThemeColors => 'Цвета темы';

  @override
  String get mainColor => 'Основной цвет';

  @override
  String get highlightColor => 'Цвет подсветки';

  @override
  String get look => 'Вид';

  @override
  String get brightness => 'Яркость';

  @override
  String get speed => 'Скорость';

  @override
  String get reactions => 'Реакции';

  @override
  String get clicksAlsoSendAWaveMusic =>
      'Клики тоже запускают волну. Для реакции на музыку каждая песня анализируется один раз, при первом запуске.';

  @override
  String get mouse => 'Мышь';

  @override
  String get music => 'Музыка';

  @override
  String get strength => 'Сила';

  @override
  String get outOfFocus => 'Расфокус';

  @override
  String get frostedPanels => 'Матовые панели';

  @override
  String get panelsBlurWhatIsBehindThem => 'Панели размывают то, что под ними';

  @override
  String get solidPanels => 'Плотность панелей';

  @override
  String get keepTheCoverUnderneath => 'Оставить обложку под фоном';

  @override
  String get stopWhileTheMusicIsPaused => 'Останавливать на паузе';

  @override
  String get savesPower => 'Экономит энергию';

  @override
  String get framesPerSecond => 'Кадров в секунду';

  @override
  String get lowerSavesPower => 'Меньше — экономнее';

  @override
  String get screen => 'Экран';

  @override
  String reset(Object style) {
    return 'Сбросить: $style';
  }

  @override
  String get closeEsc => 'Закрыть (Esc)';

  @override
  String get moveTheMouseAndClick => 'Двигайте мышью и кликайте';

  @override
  String get watchOnYoutube => 'Смотреть на YouTube';

  @override
  String get openOnSoundcloud => 'Открыть в SoundCloud';

  @override
  String get findOnYoutube => 'Найти на YouTube';

  @override
  String get connectedToDiscord => 'Подключено к Discord';

  @override
  String connectedAs(Object user) {
    return 'Подключено: $user';
  }

  @override
  String get discordIsnTRunningItConnects =>
      'Discord не запущен. Подключится сам, когда вы его откроете.';

  @override
  String get discordDidnTAcceptThisApplication =>
      'Discord не принял этот Application ID.';

  @override
  String get oneSetupStepLeft => 'Остался один шаг настройки';

  @override
  String get connecting => 'Подключение…';

  @override
  String get discordStatus => 'Статус в Discord';

  @override
  String get songAlbumArtProgressLinksAnd =>
      'Песня, обложка, прогресс, ссылки и с кем вы слушаете';

  @override
  String get findAlbumArt => 'Искать обложки';

  @override
  String get discordGetPrism => 'Скачать Prism';

  @override
  String get discordPrismButton => 'Кнопка «Скачать Prism»';

  @override
  String get discordPrismButtonHint =>
      'Вместо второй ссылки друзья увидят страницу загрузки Prism.';

  @override
  String get sendsTitleAndArtistToApple =>
      'Ищет в Apple и Deezer по названию трека и исполнителю.';

  @override
  String get discordNeedsAnApplicationToShow =>
      'Для статуса Discord нужно приложение, и создать его может только вошедший пользователь. Один раз, 30 секунд: New Application → назовите Prism → Create → скопируйте Application ID. Prism сам возьмёт его из буфера обмена.';

  @override
  String get openTheDiscordPage => 'Открыть страницу Discord';

  @override
  String get applicationId => 'Application ID';

  @override
  String get useMyOwnApplication => 'Своё приложение';

  @override
  String get nothingPlaying => 'Ничего не играет';

  @override
  String get backToFullWindow => 'Вернуться в полное окно';

  @override
  String get miniPlayerAlwaysOnTop => 'Мини-плеер (поверх окон)';

  @override
  String get trackNotFound => 'Трек не найден';

  @override
  String get ffmpegIsNotAvailableWaveformAnd =>
      'FFmpeg недоступен — волна и экспорт отключены.';

  @override
  String get savingNewTrack => 'Сохранение нового трека…';

  @override
  String get exporting => 'Экспорт…';

  @override
  String get ffmpegIsNotAvailableOnThis => 'На этом устройстве нет FFmpeg';

  @override
  String ffmpegFailed(Object code, Object tail) {
    return 'Ошибка FFmpeg ($code):\n$tail';
  }

  @override
  String xEdit(Object title) {
    return '$title (правка)';
  }

  @override
  String couldNotDecodeAudio(Object tail) {
    return 'Не удалось декодировать звук:\n$tail';
  }

  @override
  String get pausedTheSearchServicesAreNot =>
      'Пауза: сервисы поиска не отвечают';

  @override
  String get prismNeedsPermissionToReadYour =>
      'Prism нужно разрешение на чтение музыки';

  @override
  String get settings => 'Настройки';

  @override
  String get chooseAMusicFolder => 'Выберите папку с музыкой';

  @override
  String get unknownArtist => 'Неизвестный исполнитель';

  @override
  String get unknownAlbum => 'Неизвестный альбом';

  @override
  String get xLibrary => 'Библиотека';

  @override
  String get sortSongs => 'Сортировка песен';

  @override
  String get title => 'Название';

  @override
  String get artist => 'Исполнитель';

  @override
  String get album => 'Альбом';

  @override
  String get recentlyAdded => 'Недавно добавленные';

  @override
  String get longestFirst => 'Сначала длинные';

  @override
  String get songs => 'Песни';

  @override
  String get albums => 'Альбомы';

  @override
  String get artists => 'Исполнители';

  @override
  String get folders => 'Папки';

  @override
  String get songsArtistsAlbums => 'Песни, исполнители, альбомы';

  @override
  String get songsArtistsAlbumsHereAndOnline =>
      'Песни, исполнители, альбомы — здесь и в сети';

  @override
  String get typeToSearchYourLibrary =>
      'Введите запрос для поиска в библиотеке';

  @override
  String get typeToSearchYourLibraryAnd =>
      'Введите запрос для поиска в библиотеке и в сети';

  @override
  String get yourLibrary => 'Ваша библиотека';

  @override
  String get nothingFoundInYourLibrary => 'В библиотеке ничего не найдено';

  @override
  String get nothingFound => 'Ничего не найдено';

  @override
  String get tryAgain => 'Повторить';

  @override
  String get play => 'Играть';

  @override
  String get shuffle => 'Перемешать';

  @override
  String get yourLibraryIsEmpty => 'Библиотека пуста';

  @override
  String get addAFolderWithMusicMp3 =>
      'Добавьте папку с музыкой (mp3, flac, m4a, ogg, wav).';

  @override
  String add(Object name) {
    return 'Добавить $name';
  }

  @override
  String get chooseFolder => 'Выбрать папку…';

  @override
  String lookingForMusicFiles(Object found) {
    return 'Поиск музыки… файлов: $found';
  }

  @override
  String readingTags(Object done, Object total) {
    return 'Чтение тегов $done / $total';
  }

  @override
  String error(Object e) {
    return 'Ошибка: $e';
  }

  @override
  String get playNext => 'Играть следующей';

  @override
  String get playingNext => 'Будет следующей';

  @override
  String get addToQueue => 'В очередь';

  @override
  String get addedToQueue => 'Добавлено в очередь';

  @override
  String get removeFromFavorites => 'Убрать из избранного';

  @override
  String get addToFavorites => 'В избранное';

  @override
  String get addToPlaylist => 'В плейлист…';

  @override
  String get removeOfflineCopy => 'Удалить офлайн-копию';

  @override
  String get saveForOffline => 'Сохранить офлайн';

  @override
  String get saveToLibrary => 'Сохранить в библиотеку';

  @override
  String get saveToLibraryHint =>
      'Скачает песню в Prism: играет без интернета и появляется в «Песнях»';

  @override
  String get savingToLibrary => 'Сохранение в библиотеку…';

  @override
  String get savedToLibrary => 'Сохранено в библиотеку';

  @override
  String get personalUseOnlySeeSettingsOnline =>
      'Только для личного использования — см. Настройки → Онлайн-сервисы';

  @override
  String get offlineCopyRemoved => 'Офлайн-копия удалена';

  @override
  String get savingForOffline => 'Сохранение офлайн…';

  @override
  String openOn(Object service) {
    return 'Открыть в $service';
  }

  @override
  String get theWeb => 'браузере';

  @override
  String get xEdit2 => 'Редактировать…';

  @override
  String get trimCutSpeedPitchFadesOriginal =>
      'Обрезка, вырезание, скорость, тон, фейды — оригинал не меняется';

  @override
  String get editTags => 'Изменить теги…';

  @override
  String get removeFromThisPlaylist => 'Убрать из этого плейлиста';

  @override
  String get goToAlbum => 'К альбому';

  @override
  String get goToArtist => 'К исполнителю';

  @override
  String get more => 'Ещё';

  @override
  String notSynced(Object source) {
    return 'Без синхронизации · $source';
  }

  @override
  String get sameFile => 'тот же файл';

  @override
  String get linkedVideo => 'привязанное видео';

  @override
  String get notInYourLibraryTurnOn =>
      'Нет в библиотеке. Включите воспроизведение YouTube или SoundCloud, чтобы искать в сети.';

  @override
  String isMissingIn(Object what, Object path, Object error) {
    return 'В $path не хватает: $what.$error';
  }

  @override
  String get youtubeApikeyOrTurnOnThe =>
      'youtube.apiKey (или включите YouTube-экстрактор)';

  @override
  String pausedSongsLeft(Object left) {
    return 'Пауза — осталось песен: $left.';
  }

  @override
  String get importedPlaylist => 'Импортированный плейлист';

  @override
  String portIsBusyCloseTheOther(Object port) {
    return 'Порт $port занят. Закройте программу, которая его использует, или измените redirectPort в файле настроек.';
  }

  @override
  String get couldNotOpenTheBrowser => 'Не удалось открыть браузер.';

  @override
  String loginTimedOut(Object service) {
    return 'Время входа в $service истекло.';
  }

  @override
  String get loginWasCancelled => 'Вход отменён.';

  @override
  String loginFailed(Object service, Object error) {
    return 'Не удалось войти в $service: $error';
  }

  @override
  String connectFirstSettingsOnlineServices(Object service) {
    return 'Сначала подключите $service (Настройки → Онлайн-сервисы).';
  }

  @override
  String didNotAnswerInTimeCheck(Object service) {
    return '$service не ответил вовремя. Проверьте подключение.';
  }

  @override
  String secureConnectionToFailedCheckThe(Object service) {
    return 'Не удалось защищённое подключение к $service (проверьте часы на ПК или прокси).';
  }

  @override
  String get xFile => 'Файл';

  @override
  String get high => 'Высокая';

  @override
  String get medium => 'Средняя';

  @override
  String get lowCheckIt => 'Низкая — проверьте';

  @override
  String get noMatch => 'Нет совпадения';

  @override
  String notThe(Object v) {
    return 'не $v';
  }

  @override
  String get theService => 'Сервис';

  @override
  String get youSeemToBeOfflineLocal =>
      'Похоже, нет интернета. Локальные песни играют; онлайн-функции вернутся вместе со связью.';

  @override
  String isLimitingRequestsRightNowTry(Object name) {
    return '$name сейчас ограничивает запросы. Повторите через несколько минут.';
  }

  @override
  String yourLoginExpiredConnectTheAccount(Object name) {
    return 'Вход в $name истёк. Подключите аккаунт заново: Настройки → Онлайн-сервисы.';
  }

  @override
  String refusedTheRequest(Object name) {
    return '$name отклонил запрос.';
  }

  @override
  String notFoundOnDeletedPrivateOr(Object name) {
    return 'Не найдено в $name (удалено, закрыто или неверная ссылка).';
  }

  @override
  String hasServerProblemsTryAgainLater(Object name) {
    return 'У $name проблемы с сервером. Повторите позже.';
  }

  @override
  String needsAnApiKeyInThe(Object name) {
    return 'Для $name нужен API-ключ в файле настроек (Настройки → Онлайн-сервисы).';
  }

  @override
  String isTurnedOffInSettingsOnline(Object name) {
    return '$name выключен: Настройки → Онлайн-сервисы.';
  }

  @override
  String canNotDoThis(Object name) {
    return '$name этого не умеет.';
  }

  @override
  String sentSomethingUnexpectedItMayHave(Object name) {
    return '$name вернул неожиданный ответ (возможно, сервис изменился). Повторите позже.';
  }

  @override
  String somethingWentWrong(Object e) {
    return 'Что-то пошло не так: $e';
  }

  @override
  String get youtube => 'YouTube';

  @override
  String get playlistCreated => 'Плейлист создан';

  @override
  String get playlistUpdated => 'Плейлист обновлён';

  @override
  String get open => 'Открыть';

  @override
  String get thisImportWasDeleted => 'Этот импорт удалён';

  @override
  String get openPlaylist => 'Открыть плейлист';

  @override
  String matchedOf(Object matched, Object total) {
    return 'совпало $matched из $total';
  }

  @override
  String nToCheck(Object n) {
    return 'проверить: $n';
  }

  @override
  String nNotFound(Object n) {
    return 'не найдено: $n';
  }

  @override
  String matchingLocalFilesFirstThenOnline(Object done, Object total) {
    return 'Сопоставление $done / $total… (сначала локальные файлы, потом сеть)';
  }

  @override
  String get pause => 'Пауза';

  @override
  String resumeMatchingLeft(Object left) {
    return 'Продолжить сопоставление (осталось $left)';
  }

  @override
  String get updatePlaylistWithFixes => 'Обновить плейлист с исправлениями';

  @override
  String xAll(Object n) {
    return 'Все $n';
  }

  @override
  String check(Object n) {
    return 'Проверить $n';
  }

  @override
  String notFound(Object n) {
    return 'Не найдено $n';
  }

  @override
  String matched(Object n) {
    return 'Совпало $n';
  }

  @override
  String duplicates(Object n) {
    return 'Дубликаты $n';
  }

  @override
  String get waiting => 'Ожидание…';

  @override
  String duplicateOfSkipped(Object n) {
    return 'Дубликат №$n — пропущен';
  }

  @override
  String get skipped => 'Пропущено';

  @override
  String get noGoodMatchFound => 'Хорошего совпадения нет';

  @override
  String get fix => 'Исправить';

  @override
  String get fixMatch => 'Исправить совпадение';

  @override
  String get markedAsNoMatch => 'Помечено: нет совпадения';

  @override
  String get nothingFoundTryOtherWords =>
      'Ничего не найдено — попробуйте другие слова';

  @override
  String get listen => 'Слушать';

  @override
  String get pasteAPlaylistAlbumOrLikes =>
      'Вставьте ссылку на плейлист, альбом или лайки из Spotify, YouTube, SoundCloud, Apple Music или Deezer';

  @override
  String isTurnedOff(Object service) {
    return '$service выключен';
  }

  @override
  String get notAvailable => 'недоступно';

  @override
  String get setUp => 'Настроить';

  @override
  String reading(Object service) {
    return 'Чтение $service…';
  }

  @override
  String get importAPlaylistFile => 'Импорт файла плейлиста';

  @override
  String get playlist => 'плейлист';

  @override
  String get album2 => 'альбом';

  @override
  String get song => 'песня';

  @override
  String get likes => 'лайки';

  @override
  String get link => 'ссылка';

  @override
  String get playlistAlbumAndLikesLinksWork =>
      'Работают ссылки на плейлисты, альбомы и лайки';

  @override
  String get notALinkPrismCanRead => 'Prism не может прочитать эту ссылку';

  @override
  String needsToBeSetUpFirst(Object what, Object service) {
    return '$what · сначала настройте $service';
  }

  @override
  String get fromYourClipboard => ' · из буфера обмена';

  @override
  String get importPlaylists => 'Импорт плейлистов';

  @override
  String get bringYourPlaylistsFromSpotifyYoutube =>
      'Перенесите плейлисты из Spotify, YouTube и других приложений. Prism сначала ищет каждую песню в библиотеке, потом в сети, и показывает, насколько уверен в совпадении.';

  @override
  String get pasteALink => 'Вставьте ссылку';

  @override
  String get clear => 'Очистить';

  @override
  String get xImport => 'Импорт';

  @override
  String get orAFileCsvFromExportify =>
      'Или файл: CSV из Exportify или TuneMyMusic, JSON, M3U';

  @override
  String get chooseFile => 'Выбрать файл';

  @override
  String get setUpServices => 'Настроить сервисы';

  @override
  String get fromYourAccounts => 'Из ваших аккаунтов';

  @override
  String get yourImports => 'Ваши импорты';

  @override
  String loading(Object service) {
    return 'Загрузка $service…';
  }

  @override
  String get notConnectedSettingsOnlineServices =>
      'Не подключено — Настройки → Онлайн-сервисы';

  @override
  String get likedVideos => 'Понравившиеся видео';

  @override
  String get likedSongs => 'Любимые песни';

  @override
  String get readingLikes => 'Чтение лайков…';

  @override
  String get savedAlbums => 'Сохранённые альбомы…';

  @override
  String get savedAlbums2 => 'Сохранённые альбомы';

  @override
  String get playlists => 'Плейлисты…';

  @override
  String get playlists2 => 'Плейлисты';

  @override
  String xImport2(Object n) {
    return 'Импортировать $n';
  }

  @override
  String get nothingHere => 'Здесь пусто';

  @override
  String matching(Object done, Object total) {
    return 'Сопоставление $done / $total…';
  }

  @override
  String pausedLeft(Object n) {
    return 'Пауза · осталось $n';
  }

  @override
  String stoppedLeftTapToResume(Object n) {
    return 'Остановлено · осталось $n — нажмите, чтобы продолжить';
  }

  @override
  String ofMatchedReadyToSave(Object matched, Object total) {
    return 'совпало $matched из $total · на проверке';
  }

  @override
  String ofMatchedSaved(Object matched, Object total) {
    return 'совпало $matched из $total · плейлист готов';
  }

  @override
  String get thisImportThePlaylistStays => 'этот импорт (плейлист останется)';

  @override
  String get deleteImport => 'Удалить импорт';

  @override
  String get preview => 'Просмотр';

  @override
  String get onlyYourLibraryWillBeSearched => 'Поиск будет только в библиотеке';

  @override
  String get turnOnYoutubePlaybackOrSoundcloud =>
      'Включите воспроизведение YouTube или SoundCloud в Настройки → Онлайн-сервисы, чтобы находить песни, которых у вас нет.';

  @override
  String get sameSongTwiceInOneList =>
      'Одна песня дважды в списке (в том числе с разными пометками «remaster»)';

  @override
  String get playlistName => 'Название плейлиста';

  @override
  String get importedBefore => 'Уже импортировалось';

  @override
  String ofMatchedImportingAgainMakesA(
    Object name,
    Object matched,
    Object total,
  ) {
    return '«$name» — совпало $matched из $total. Повторный импорт создаст новый плейлист.';
  }

  @override
  String duplicateOf(Object n) {
    return 'дубликат №$n';
  }

  @override
  String get onlineServices => 'Онлайн-сервисы';

  @override
  String get apiKeysFile => 'Файл API-ключей';

  @override
  String get keysAreReadOnlyFromThis =>
      'Ключи читаются только из этого локального файла (не хранятся ни в приложении, ни в репозитории). См. README → Online services.';

  @override
  String get createFile => 'Создать файл';

  @override
  String templateAtFillInYourKeys(Object path) {
    return 'Шаблон: $path — впишите ключи и нажмите «Перечитать».';
  }

  @override
  String get openFolder => 'Открыть папку';

  @override
  String get reload => 'Перечитать';

  @override
  String get configReloaded => 'Настройки перечитаны';

  @override
  String get services => 'Сервисы';

  @override
  String get offline => 'Офлайн';

  @override
  String get terms => 'Условия';

  @override
  String get importPlaylistsLikedSongsAndSaved =>
      'Поиск по каталогу, импорт плейлистов, лайков и альбомов.';

  @override
  String get searchPlaylistsPlaybackYoutubeYoutubeMusic =>
      'Поиск, плейлисты, воспроизведение (ссылки YouTube и YouTube Music)';

  @override
  String get searchLikesAndPlaylistsPlaybackWhere =>
      'Поиск, лайки и плейлисты, воспроизведение где разрешено';

  @override
  String get importPublicPlaylistAlbumLinksNo =>
      'Импорт публичных ссылок на плейлисты и альбомы (без входа)';

  @override
  String get importPublicPlaylistAlbumLinksReads =>
      'Импорт публичных ссылок на плейлисты и альбомы (читает веб-страницу)';

  @override
  String finishTheLoginInYourBrowser(Object service) {
    return 'Завершите вход в $service в браузере…';
  }

  @override
  String get turnOnTheYoutubeExtractor => 'Включить YouTube-экстрактор?';

  @override
  String get thisPlaysYoutubeAudioInsidePrism =>
      'Он воспроизводит звук YouTube прямо в Prism, ищет без API-ключа и сохраняет офлайн-копии. Это неофициальный экстрактор, условия YouTube такое не разрешают.\n\nИспользуйте только для себя, не раздавайте сохранённые файлы и будьте готовы, что иногда он будет ломаться.';

  @override
  String get cancel => 'Отмена';

  @override
  String get iUnderstandTurnOn => 'Понятно, включить';

  @override
  String needsSetup(Object msg) {
    return 'Нужна настройка: $msg';
  }

  @override
  String notWorking(Object msg) {
    return 'Не работает: $msg';
  }

  @override
  String get ready => 'Готово';

  @override
  String redirectUriToRegister(Object uri) {
    return 'Redirect URI для регистрации: $uri';
  }

  @override
  String get copy => 'Копировать';

  @override
  String get youtubeExtractor => 'YouTube-экстрактор';

  @override
  String get playbackOfflineCopiesSearchWithoutAn =>
      'Воспроизведение, офлайн-копии, поиск без API-ключа';

  @override
  String get checking => 'Проверка…';

  @override
  String get notConnected => 'Не подключено';

  @override
  String get disconnect => 'Отключить';

  @override
  String get connect => 'Подключить';

  @override
  String get keepPlayedSongsOffline => 'Сохранять прослушанное офлайн';

  @override
  String get savesACopyOfYoutubeSongs =>
      'Кэширует треки при воспроизведении. При заполнении кэша старые копии удаляются. В локальную медиатеку они не добавляются.';

  @override
  String get cacheHint =>
      'Появится в «Библиотека → Песни». Копия хранится в кэше и может удалиться при очистке или нехватке места.';

  @override
  String get cacheReady => 'Офлайн-копия сохранена в «Библиотека → Песни»';

  @override
  String get cacheFailed =>
      'Не удалось сохранить офлайн-копию. Повторите попытку в меню трека.';

  @override
  String get cacheWaiting => 'В очереди';

  @override
  String get cacheFailures => 'Не сохранено';

  @override
  String get linkLocal => 'Найти локальные копии';

  @override
  String get linkLocalDone => 'Связано с файлами';

  @override
  String get needsTheYoutubeExtractor => 'Нужен YouTube-экстрактор';

  @override
  String offlineCopiesMbOfGb(Object mb, Object gb) {
    return 'Офлайн-копии: $mb МБ из $gb ГБ';
  }

  @override
  String gb(Object gb) {
    return '$gb ГБ';
  }

  @override
  String get personalUseOnly => 'Только для личного использования';

  @override
  String deezer(Object msg) {
    return 'Deezer: $msg';
  }

  @override
  String get couldNotOpenThisDeezerShort =>
      'Не удалось открыть эту короткую ссылку Deezer.';

  @override
  String get deezerPlaylist => 'Плейлист Deezer';

  @override
  String get openThisLink => 'открыть эту ссылку';

  @override
  String get couldNotReadSongsFromThis =>
      'Не удалось прочитать песни с этой страницы Apple Music (закрытый плейлист или Apple изменил страницу). Используйте экспорт CSV из TuneMyMusic.';

  @override
  String get appleMusicPlaylist => 'Плейлист Apple Music';

  @override
  String canNot(Object service, Object what) {
    return '$service: действие недоступно — $what.';
  }

  @override
  String get logIn => 'вход';

  @override
  String get listYourPlaylists => 'список ваших плейлистов';

  @override
  String get listSavedAlbums => 'список сохранённых альбомов';

  @override
  String get readLikedSongs => 'чтение лайков';

  @override
  String get openPlaylists => 'открытие плейлистов';

  @override
  String get openLinks => 'открытие ссылок';

  @override
  String get playAudio => 'воспроизведение';

  @override
  String get saveSongsOffline => 'сохранение офлайн';

  @override
  String get soundcloudLogInOrAddThe =>
      'SoundCloud: войдите или добавьте client secret приложения в файл настроек для поиска без входа.';

  @override
  String get soundcloudUser => 'Пользователь SoundCloud';

  @override
  String get connected => 'Подключено';

  @override
  String get playlist2 => 'Плейлист';

  @override
  String get likesSoundcloud => 'Лайки (SoundCloud)';

  @override
  String get soundcloudPlaylist => 'Плейлист SoundCloud';

  @override
  String likesOf(Object user) {
    return 'Лайки $user';
  }

  @override
  String get theUploaderDoesNotAllowStreaming =>
      'Автор не разрешает слушать этот трек вне SoundCloud.';

  @override
  String get spotifyUser => 'Пользователь Spotify';

  @override
  String get likedSongsSpotify => 'Любимые песни (Spotify)';

  @override
  String get openTheSpotifyLinkInA =>
      'Откройте spotify.link в браузере и вставьте полную ссылку open.spotify.com.';

  @override
  String get spotifyPlaylist => 'Плейлист Spotify';

  @override
  String get spotifyOnlyLetsSmallDevelopmentMode =>
      'Spotify не открыл этот плейлист. Проверьте видимость и доступ приложения или импортируйте свой CSV из Exportify или TuneMyMusic.';

  @override
  String get youtubeDataApiOfficial2 => 'YouTube Data API (официальный)';

  @override
  String get youtubePlaylist => 'Плейлист YouTube';

  @override
  String get youtubeExplodeUnofficial => 'youtube_explode (неофициальный)';

  @override
  String get youtubeAsksToSlowDownToo =>
      'YouTube просит притормозить (слишком много поисков с этого подключения). Подождите и продолжите.';

  @override
  String get youtubeAgeRestricted =>
      'YouTube не отдаёт это видео без входа в аккаунт: у него возрастное ограничение.';

  @override
  String get youtubeDidNotAnswerInTime => 'YouTube не ответил вовремя.';

  @override
  String thisYoutubeVideoIsUnavailableRemoved(Object e) {
    return 'Это видео YouTube недоступно (удалено, закрыто или заблокировано в регионе). $e';
  }

  @override
  String youtubeExtractorFailedYoutubeMayHave(Object e) {
    return 'Сбой YouTube-экстрактора — возможно, YouTube изменился. $e';
  }

  @override
  String notAValidYoutubeId(Object e) {
    return 'Неверный id YouTube: $e';
  }

  @override
  String get noAudioStreamForThisVideo => 'У этого видео нет аудиопотока.';

  @override
  String canNotStreamAudio(Object name) {
    return '$name не умеет передавать аудио';
  }

  @override
  String canNotDownloadAudio(Object name) {
    return '$name не умеет скачивать аудио';
  }

  @override
  String get addAYoutubeDataApiKey =>
      'Добавьте ключ YouTube Data API в файл настроек или включите YouTube-экстрактор.';

  @override
  String get searchAndImportWorkPlaybackNeeds =>
      'Поиск и импорт работают. Для воспроизведения нужен YouTube-экстрактор (только для личного использования).';

  @override
  String get googleAccount => 'Аккаунт Google';

  @override
  String get logInNoGoogleOauthClient =>
      'вход (нет Google OAuth client id в файле настроек)';

  @override
  String get listYourPlaylistsWithoutAGoogle =>
      'список ваших плейлистов без входа в Google';

  @override
  String get readLikedVideosWithoutAGoogle =>
      'чтение понравившихся видео без входа в Google';

  @override
  String get likedVideosYoutube => 'Понравившиеся видео (YouTube)';

  @override
  String get openThisKindOfLink => 'открытие такой ссылки';

  @override
  String get youtubePlaybackIsOffTurnOn =>
      'Воспроизведение YouTube выключено. Включите «YouTube-экстрактор»: Настройки → Онлайн-сервисы (только для личного использования).';

  @override
  String get saveSongsOfflineWithoutTheExtractor =>
      'сохранение офлайн без экстрактора';

  @override
  String get waveform => 'Волна';

  @override
  String get barsWithABrightTrailBehind =>
      'Столбики с ярким следом за курсором';

  @override
  String get ribbon => 'Лента';

  @override
  String get aLineThatWavesWhileThe =>
      'Линия колышется, пока играет песня, и выпрямляется на паузе';

  @override
  String get ledBlocks => 'LED-блоки';

  @override
  String get aHiFiMeterMadeOf =>
      'Индикатор из мелких блоков с горящим столбцом на месте курсора';

  @override
  String get tuner => 'Тюнер';

  @override
  String get aRadioDialWithANeedle =>
      'Шкала радио со стрелкой, вокруг неё шкала вздувается';

  @override
  String get liveSpectrum => 'Живой спектр';

  @override
  String get theWholeBarIsASpectrum =>
      'Вся полоса — анализатор спектра, всегда в движении';

  @override
  String get fullScreen => 'Во весь экран';

  @override
  String get endOfSong => 'Конец песни';

  @override
  String get x1Min => '< 1 мин';

  @override
  String get normal => 'Обычная';

  @override
  String get sleepTimer => 'Таймер сна';

  @override
  String get speedPitch => 'Скорость и тон';

  @override
  String get aBLoop => 'Петля A-B';

  @override
  String get setB => 'Поставить B';

  @override
  String get listenTogether => 'Слушать вместе';

  @override
  String get miniPlayer => 'Мини-плеер';

  @override
  String get leaveFullScreenF11 => 'Выйти из полноэкранного (F11)';

  @override
  String get fullScreenF11 => 'Во весь экран (F11)';

  @override
  String get next => 'Следующая';

  @override
  String get upNext => 'Далее';

  @override
  String get close => 'Закрыть';

  @override
  String get nowPlaying => 'Сейчас играет';

  @override
  String get editThisSong => 'Редактировать песню';

  @override
  String get queue => 'Очередь';

  @override
  String get lyrics => 'Текст';

  @override
  String get visualizer => 'Визуализатор';

  @override
  String get expand => 'Развернуть';

  @override
  String get unmute => 'Включить звук';

  @override
  String mute(Object v) {
    return 'Без звука ($v %)';
  }

  @override
  String get queueIsEmpty => 'Очередь пуста';

  @override
  String get stopsAfterThisSong => 'Остановится после этой песни';

  @override
  String stopsIn(Object t) {
    return 'Остановится через $t';
  }

  @override
  String get musicFadesOutAndPauses => 'Музыка плавно затихнет и остановится';

  @override
  String get turnOff => 'Выключить';

  @override
  String loopingTapToClear(Object a, Object b) {
    return 'Петля $a–$b (нажмите, чтобы снять)';
  }

  @override
  String get tapAgainToSetB => 'Нажмите ещё раз, чтобы поставить B';

  @override
  String get aBLoopTapToSet => 'Петля A-B: нажмите, чтобы поставить A';

  @override
  String xPitchKept(Object v) {
    return '${v}x  (тон сохраняется)';
  }

  @override
  String get pitch => 'Тон';

  @override
  String semitonesSpeedKept(Object sign, Object v) {
    return '$sign$v пт  (скорость сохраняется)';
  }

  @override
  String get reset2 => 'Сбросить';

  @override
  String get shuffleOn => 'Перемешивание вкл.';

  @override
  String get shuffleOff => 'Перемешивание выкл.';

  @override
  String get previous => 'Предыдущая';

  @override
  String get repeatOff => 'Повтор выкл.';

  @override
  String get repeatAll => 'Повтор всех';

  @override
  String get repeatOne => 'Повтор одной';

  @override
  String get newPlaylist => 'Новый плейлист';

  @override
  String get favorites => 'Избранное';

  @override
  String get yourListeningStats => 'Ваша статистика';

  @override
  String get topSongsArtistsAndStreaks => 'Топ песен, исполнителей и серии';

  @override
  String get fromSpotifyYoutubeSoundcloudDeezerApple =>
      'Из ссылки или файла. Spotify, YouTube, SoundCloud, Яндекс Музыка, Apple Music, Deezer';

  @override
  String get smartPlaylists => 'Умные плейлисты';

  @override
  String get xNew => 'Новый';

  @override
  String get renamePlaylist => 'Переименовать плейлист';

  @override
  String get rename => 'Переименовать';

  @override
  String get delete => 'Удалить';

  @override
  String get save => 'Сохранить';

  @override
  String delete2(Object what) {
    return 'Удалить $what?';
  }

  @override
  String get thisCannotBeUndone => 'Это нельзя отменить.';

  @override
  String get addToPlaylist2 => 'В плейлист';

  @override
  String get newPlaylist2 => 'Новый плейлист…';

  @override
  String get addedToPlaylist => 'Добавлено в плейлист';

  @override
  String get deletePlaylist => 'Удалить плейлист';

  @override
  String get emptyPlaylistLongPressASong =>
      'Плейлист пуст.\nЗажмите песню → «В плейлист».';

  @override
  String get hue => 'Оттенок';

  @override
  String get saturation => 'Насыщенность';

  @override
  String get lightness => 'Яркость';

  @override
  String get noLyricsPlain =>
      'Текст не найден.\nПоложите рядом с песней файл .lrc с тем же именем.';

  @override
  String get noLyricsHint =>
      'Текст не найден.\nПоложите рядом с песней файл .lrc с тем же именем или включите онлайн-поиск текстов в настройках.';

  @override
  String get playback => 'Воспроизведение';

  @override
  String get appearance => 'Оформление';

  @override
  String get onlineImport => 'Сеть и импорт';

  @override
  String get windows => 'Windows';

  @override
  String get backup => 'Резервная копия';

  @override
  String get about => 'О программе';

  @override
  String crossfadeN(Object s) {
    return 'Кроссфейд $s с';
  }

  @override
  String get gapless => 'Без пауз';

  @override
  String get eqOn => 'Эквалайзер вкл.';

  @override
  String get eqOff => 'Эквалайзер выкл.';

  @override
  String get importPlaylistsAccountsOfflineCopies =>
      'Импорт плейлистов, аккаунты, офлайн-копии';

  @override
  String get anywhere => 'Откуда угодно';

  @override
  String get sameWiFiOnly => 'Только в той же сети Wi-Fi';

  @override
  String get closesToTheTray => 'Сворачивается в трей';

  @override
  String get saveOrRestoreEverythingInOne =>
      'Сохранить или восстановить всё одним файлом';

  @override
  String get musicFolders => 'Папки с музыкой';

  @override
  String get removeFolder => 'Убрать папку';

  @override
  String get addFolder => 'Добавить папку';

  @override
  String get rescanLibrary => 'Пересканировать библиотеку';

  @override
  String get autoUpdateMusicFolders =>
      'Автоматически обновлять музыкальные папки';

  @override
  String get rescanMusicFolder => 'Обновить папку';

  @override
  String get scanFolderFailed => 'Не удалось обновить папку';

  @override
  String lastScanNewChangedRemovedIn(
    Object added,
    Object updated,
    Object removed,
    Object s,
  ) {
    return 'Последнее сканирование: новых $added, изменённых $updated, удалённых $removed, за $s с';
  }

  @override
  String get onlyNewOrChangedFilesAre =>
      'Заново читаются только новые и изменённые файлы';

  @override
  String get findDuplicates => 'Найти дубликаты';

  @override
  String get theSameSongInSeveralFiles => 'Одна песня в нескольких файлах';

  @override
  String get sound => 'Звук';

  @override
  String get crossfade => 'Кроссфейд';

  @override
  String get smoothTransitions => 'Плавные переходы';

  @override
  String get crossfadeDuration => 'Длительность перехода';

  @override
  String get blendTheEndOfASong => 'Плавно смешивать конец песни со следующей';

  @override
  String get offGapless => 'Выкл., без пауз';

  @override
  String get sendsOnlyTitleArtistAlbumAnd =>
      'На lrclib.net отправляются только название, исполнитель, альбом и длина. Локальные файлы .lrc работают всегда.';

  @override
  String get findLyricsOnline => 'Искать тексты в сети';

  @override
  String get theme => 'Тема';

  @override
  String get reduceMotion => 'Меньше анимации';

  @override
  String get turnsOffDecorativeAnimations => 'Отключает декоративные анимации';

  @override
  String get seekBar => 'Полоса перемотки';

  @override
  String get rightClickTheSeekBarTo =>
      'Правый клик по полосе переключает стиль в любой момент.';

  @override
  String get movesWithTheMusic => 'Двигается с музыкой';

  @override
  String get everyStyleReactsToTheSong =>
      'Все стили реагируют на песню. Каждая песня анализируется один раз, при первом запуске';

  @override
  String get fromALinkAFileOr => 'По ссылке, из файла или из аккаунтов';

  @override
  String get spotifyYoutubeSoundcloudDeezerAppleMusic =>
      'Spotify, YouTube, SoundCloud, Deezer, Apple Music';

  @override
  String get sessionsOnTheSameWiFi =>
      'Сеансы в одной сети Wi-Fi соединяются напрямую и видны в списке. Через интернет сообщения идут через бесплатный публичный сервер (HiveMQ, EMQX или Mosquitto): названия песен, длина и позиция, зашифрованные кодом сеанса. Аудио не передаётся никогда.';

  @override
  String get sessionsOverTheInternet => 'Сеансы через интернет';

  @override
  String get offSameWiFiOnlyNothing =>
      'Если выключить, подключение доступно в одной сети Wi-Fi.';

  @override
  String get yourNameInASession => 'Ваше имя в сеансе';

  @override
  String get theNameOfThisDevice => 'Имя этого устройства';

  @override
  String get ownServerOptional => 'Свой сервер (необязательно)';

  @override
  String get ifYouWouldRatherNotUse =>
      'Если не хотите использовать публичный сервер: кто-то запускает «dart run tool/relay.dart» на доступном компьютере, и все вписывают сюда его адрес.';

  @override
  String get closeToTray => 'Сворачивать в трей';

  @override
  String get keepPlayingInTheTrayWhen =>
      'Продолжать играть в трее после закрытия окна';

  @override
  String get settingsEqThemesPlaylistsFavoritesSmart =>
      'Настройки, эквалайзер, темы, плейлисты, избранное, умные плейлисты и правки. Песни сопоставляются по пути или по названию и исполнителю, поэтому копия работает и на другом устройстве.';

  @override
  String get backUpToAFile => 'Сохранить в файл';

  @override
  String get restoreFromAFile => 'Восстановить из файла';

  @override
  String get aMusicPlayerForYourOwn =>
      'Плеер для своей музыки, сделанный для себя и пары друзей. Windows и Android.';

  @override
  String lookingOfSongsFound(Object done, Object total, Object found) {
    return 'Поиск… $done из $total песен, найдено $found';
  }

  @override
  String get nothingFoundYet => 'Пока ничего не найдено';

  @override
  String get missingInfo => 'Недостающие данные';

  @override
  String get sendsOnlyTitleAndArtistTo =>
      'В открытый поиск Apple и Deezer отправляются только название и исполнитель. Файлы не меняются, ваши теги не заменяются. Песня без тегов получает данные, только если имя файла явно совпадает.';

  @override
  String get findCoversAndArtistsOnline =>
      'Искать обложки и исполнителей в сети';

  @override
  String get lookAgain => 'Поискать снова';

  @override
  String get forSongsThatGotNothingSo =>
      'Для песен, где пока ничего не нашлось';

  @override
  String get undoEverythingFound => 'Отменить всё найденное';

  @override
  String get backToWhatYourFilesSay => 'Вернуться к данным из файлов';

  @override
  String get loudness => 'Громкость';

  @override
  String get usesReplaygainTagsOrMeasuresSongs =>
      'Использует теги ReplayGain или измеряет песни через FFmpeg (EBU R128, −18 LUFS).';

  @override
  String get evenOutLoudness => 'Выравнивать громкость';

  @override
  String get song2 => 'Песня';

  @override
  String get measureSongsAutomatically => 'Измерять песни автоматически';

  @override
  String get whenASongWithoutReplaygainTags =>
      'Когда запускается песня без тегов ReplayGain';

  @override
  String get measureTheWholeLibrary => 'Измерить всю библиотеку';

  @override
  String measuringOf(Object done, Object total) {
    return 'Измерение $done из $total';
  }

  @override
  String get ffmpegIsMissingOnThisDevice => 'На этом устройстве нет FFmpeg';

  @override
  String get stop => 'Стоп';

  @override
  String get exportTheme => 'Экспорт темы';

  @override
  String get themeExported => 'Тема экспортирована';

  @override
  String get importTheme => 'Импорт темы';

  @override
  String imported(Object name) {
    return 'Импортировано: «$name»';
  }

  @override
  String couldNotImport(Object e) {
    return 'Не удалось импортировать: $e';
  }

  @override
  String get saveAs => 'Сохранить как…';

  @override
  String get saveThemeAs => 'Сохранить тему как';

  @override
  String get myTheme => 'Моя тема';

  @override
  String saved(Object name) {
    return 'Сохранено: «$name»';
  }

  @override
  String get presets => 'Пресеты';

  @override
  String get mode => 'Режим';

  @override
  String get auto => 'Авто';

  @override
  String get light => 'Светлая';

  @override
  String get dark => 'Тёмная';

  @override
  String get blackWhite => 'Чёрно-белая';

  @override
  String get greysOnlyCoversStayInColor =>
      'Только серые оттенки, обложки остаются цветными';

  @override
  String get colorsFromAlbumArt => 'Цвета из обложки';

  @override
  String get primaryColorFollowsTheCurrentCover =>
      'Основной цвет следует за текущей обложкой';

  @override
  String get primary => 'Основной';

  @override
  String get accent => 'Акцент';

  @override
  String get shapeSurfaces => 'Форма и поверхности';

  @override
  String get cornerRadius => 'Скругление углов';

  @override
  String px(Object v) {
    return '$v пкс';
  }

  @override
  String get glassBlur => 'Стекло / размытие';

  @override
  String get textMotion => 'Текст и движение';

  @override
  String get font => 'Шрифт';

  @override
  String get system => 'Системный';

  @override
  String get animationSpeed => 'Скорость анимации';

  @override
  String fastX(Object v) {
    return 'Быстрая (${v}x)';
  }

  @override
  String slowX(Object v) {
    return 'Медленная (${v}x)';
  }

  @override
  String normalX(Object v) {
    return 'Обычная (${v}x)';
  }

  @override
  String get themeName => 'Название темы';

  @override
  String longPressToDelete(Object name) {
    return '$name (зажмите, чтобы удалить)';
  }

  @override
  String get previewSong => 'Песня для примера';

  @override
  String glassPanelPx(Object r) {
    return 'Стеклянная панель · $r пкс';
  }

  @override
  String get search => 'Поиск';

  @override
  String get stats => 'Статистика';

  @override
  String code(Object code) {
    return 'Код $code';
  }

  @override
  String xWith(Object name) {
    return 'С $name';
  }

  @override
  String get aFriend => 'другом';

  @override
  String get rightClickNextBackground => 'Правый клик: следующий фон';

  @override
  String get week => 'Неделя';

  @override
  String get month => 'Месяц';

  @override
  String get year => 'Год';

  @override
  String get allTime => 'За всё время';

  @override
  String get morning => 'Утро';

  @override
  String get x5To12 => 'с 5 до 12';

  @override
  String get afternoon => 'День';

  @override
  String get x12To18 => 'с 12 до 18';

  @override
  String get evening => 'Вечер';

  @override
  String get x18To23 => 'с 18 до 23';

  @override
  String get night => 'Ночь';

  @override
  String get x23To5 => 'с 23 до 5';

  @override
  String get mostPlayed => 'Самые прослушиваемые';

  @override
  String get forgottenGems => 'Забытые жемчужины';

  @override
  String get smartPlaylistNotFound => 'Умный плейлист не найден';

  @override
  String get editRules => 'Изменить правила';

  @override
  String get allSongs => 'все песни';

  @override
  String playedNPlus(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'сыграно от $count раза',
      many: 'сыграно от $count раз',
      few: 'сыграно от $count раз',
      one: 'сыграно от $count раза',
    );
    return '$_temp0';
  }

  @override
  String inDays(Object days) {
    return 'за $days дн.';
  }

  @override
  String addedInTheLastDays(Object days) {
    return 'добавлено за последние $days дн.';
  }

  @override
  String genre(Object genre) {
    return 'жанр «$genre»';
  }

  @override
  String year2(Object from, Object to) {
    return 'год $from–$to';
  }

  @override
  String notPlayedForDays(Object days) {
    return 'не игралось $days дн.';
  }

  @override
  String get mySmartPlaylist => 'Мой умный плейлист';

  @override
  String get minPlays => 'мин. запусков';

  @override
  String get inDays2 => 'за дней';

  @override
  String get genre2 => 'Жанр';

  @override
  String get notPlayedFor => 'Не игралось';

  @override
  String get editSmartPlaylist => 'Изменить умный плейлист';

  @override
  String get newSmartPlaylist => 'Новый умный плейлист';

  @override
  String get name => 'Название';

  @override
  String get songsThatMatchAllRules => 'Песни, подходящие под все правила:';

  @override
  String get addRule => 'Добавить правило';

  @override
  String get sortBy => 'Сортировка';

  @override
  String get random => 'Случайно';

  @override
  String get maxSongs => 'макс. песен';

  @override
  String get smartPlaylist => 'Умный плейлист';

  @override
  String get justNow => 'только что';

  @override
  String minAgo(Object m) {
    return '$m мин назад';
  }

  @override
  String hAgo(Object h) {
    return '$h ч назад';
  }

  @override
  String vsBefore(Object sign, Object pct) {
    return '$sign$pct % к прошлому периоду';
  }

  @override
  String get atAGlance => 'Коротко';

  @override
  String get listeningTime => 'Время прослушивания';

  @override
  String get plays => 'Запуски';

  @override
  String get differentSongs => 'Разных песен';

  @override
  String playedOnlyOnce(Object n) {
    return 'один раз сыграно: $n';
  }

  @override
  String get newToYou => 'Новое для вас';

  @override
  String get daysWithMusic => 'Дней с музыкой';

  @override
  String aboutADay(Object t) {
    return '$t в день';
  }

  @override
  String get currentStreak => 'Текущая серия';

  @override
  String best(Object n) {
    return 'рекорд: $n';
  }

  @override
  String get sessions => 'Сеансы';

  @override
  String aboutEach(Object t) {
    return 'примерно $t каждый';
  }

  @override
  String get youHearOfASong => 'Вы дослушиваете песню на';

  @override
  String get onAverage => 'в среднем';

  @override
  String get minutesPerDay => 'Минут в день';

  @override
  String get minutesPerMonth => 'Минут в месяц';

  @override
  String min(Object when, Object m) {
    return '$when · $m мин';
  }

  @override
  String get yourWeek => 'Ваша неделя';

  @override
  String get darkerMeansMoreMinutesHoverFor =>
      'Темнее — больше минут. Наведите, чтобы увидеть числа.';

  @override
  String get last6Months => 'Последние 6 месяцев';

  @override
  String get timeOfDay => 'Время суток';

  @override
  String ofYourListeningIsOnWeekends(Object pct) {
    return '$pct % прослушиваний приходится на выходные';
  }

  @override
  String get musicByDecade => 'Музыка по десятилетиям';

  @override
  String get songsNeedAYearTagFor => 'Для этого у песен должен быть тег года';

  @override
  String get howOldIsWhatYouPlay => 'Насколько стара ваша музыка?';

  @override
  String get records => 'Рекорды';

  @override
  String get longestSession => 'Самый долгий сеанс';

  @override
  String nSongsOnDate(int count, Object date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песни, $date',
      many: '$count песен, $date',
      few: '$count песни, $date',
      one: '$count песня, $date',
    );
    return '$_temp0';
  }

  @override
  String get biggestDay => 'Самый большой день';

  @override
  String onRepeat(Object title) {
    return 'На повторе: $title';
  }

  @override
  String xOn2(Object date) {
    return '$date';
  }

  @override
  String loyalTo(Object artist) {
    return 'Верны исполнителю $artist';
  }

  @override
  String get ofYourPlays => 'ваших прослушиваний';

  @override
  String get topSongs => 'Топ песен';

  @override
  String get topArtists => 'Топ исполнителей';

  @override
  String get topAlbums => 'Топ альбомов';

  @override
  String get topGenres => 'Топ жанров';

  @override
  String get nothingHereYet => 'Пока здесь пусто';

  @override
  String get totalLength => 'Общая длина';

  @override
  String daysNonstop(Object d) {
    return '$d дн. без остановки';
  }

  @override
  String get averageSong => 'Средняя песня';

  @override
  String get neverPlayed => 'Ни разу не играли';

  @override
  String get withACover => 'С обложкой';

  @override
  String fullyTagged(Object n) {
    return 'с полными тегами: $n';
  }

  @override
  String get extremes => 'Крайности';

  @override
  String longest(Object title) {
    return 'Самая длинная: $title';
  }

  @override
  String shortest(Object title) {
    return 'Самая короткая: $title';
  }

  @override
  String get fileTypes => 'Типы файлов';

  @override
  String get genres => 'Жанры';

  @override
  String get decades => 'Десятилетия';

  @override
  String get noListensYetInThisPeriod =>
      'За этот период прослушиваний нет.\nПесня засчитывается после 30 секунд или половины, если она короткая.';

  @override
  String get yourListening => 'Ваши прослушивания';

  @override
  String get overview => 'Обзор';

  @override
  String get xTop => 'Топ';

  @override
  String get history => 'История';

  @override
  String get wrapped => 'Итоги';

  @override
  String get aMorningListener => 'утренний слушатель';

  @override
  String get anAfternoonListener => 'дневной слушатель';

  @override
  String get anEveningListener => 'вечерний слушатель';

  @override
  String get aNightOwl => 'ночная сова';

  @override
  String get thisWeekYouListenedFor => 'На этой неделе вы слушали';

  @override
  String get thisMonthYouListenedFor => 'В этом месяце вы слушали';

  @override
  String get thisYearYouListenedFor => 'В этом году вы слушали';

  @override
  String get inTotalYouListenedFor => 'Всего вы слушали';

  @override
  String nDifferentSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count разные песни',
      many: '$count разных песен',
      few: '$count разные песни',
      one: '$count разная песня',
    );
    return '$_temp0';
  }

  @override
  String youAreMostPlaysAround00(Object who, Object hour) {
    return 'Вы — $who: больше всего прослушиваний около $hour:00';
  }

  @override
  String get longestListeningStreak => 'Самая длинная серия';

  @override
  String get daysInARow => 'дней подряд';

  @override
  String get daysInARowWithAt => 'Дней подряд хотя бы с одной песней';

  @override
  String get yourTopSong => 'Ваша главная песня';

  @override
  String get whenYouListen => 'Когда вы слушаете';

  @override
  String get someone => 'Кто-то';

  @override
  String get starting => 'Запуск…';

  @override
  String get couldNotStartCheckYourNetwork =>
      'Не удалось запустить. Проверьте подключение к сети.';

  @override
  String get waitingForFriends => 'Ждём друзей…';

  @override
  String get friend => 'Друг';

  @override
  String get listeningTogether => 'Слушаем вместе';

  @override
  String get thatCodeDoesNotLookRight => 'Этот код выглядит неправильно';

  @override
  String lookingFor(Object room) {
    return 'Поиск $room…';
  }

  @override
  String get onlineSessionsAreOffSettingsListen =>
      'Онлайн-сеансы выключены (Настройки → Слушать вместе)';

  @override
  String noSessionWithTheCodeCheck(Object room) {
    return 'Нет сеанса с кодом $room. Проверьте код: у ведущего должен быть открыт Prism.';
  }

  @override
  String get followingTheHost => 'Следуем за ведущим';

  @override
  String get reconnecting => 'Переподключение…';

  @override
  String get theHostIsGone => 'Ведущий пропал';

  @override
  String get waitingForTheHost => 'Ждём ведущего…';

  @override
  String get theHostEndedTheSession => 'Ведущий завершил сеанс';

  @override
  String get lookingForTheSongOnline => 'Ищем песню в сети…';

  @override
  String get theHostIsPlayingASong => 'Ведущий играет песню, которой у вас нет';

  @override
  String get everyonePlaysTheSameSongAt =>
      'Все слушают одну песню в один момент.';

  @override
  String get sendThisCodeToYourFriends => 'Отправьте этот код друзьям';

  @override
  String get copied => 'Скопировано';

  @override
  String get worksFromAnywhere => 'Работает откуда угодно.';

  @override
  String get worksOnThisWiFiOnly => 'Работает только в этой сети Wi-Fi.';

  @override
  String get endSession => 'Завершить сеанс';

  @override
  String session(Object code) {
    return 'Сеанс $code';
  }

  @override
  String missing(Object song) {
    return 'Нет песни: $song';
  }

  @override
  String get addTheSongToYourLibrary =>
      'Добавьте песню в библиотеку или включите YouTube либо SoundCloud: Настройки → Сеть и импорт.';

  @override
  String get justYouAndTheHost => 'Только вы и ведущий';

  @override
  String get leave => 'Выйти';

  @override
  String get friendSCode => 'Код друга';

  @override
  String get join => 'Присоединиться';

  @override
  String get startASession => 'Начать сеанс';

  @override
  String get eachPersonPlaysTheSongFrom =>
      'Каждый играет песню из своей библиотеки. Песня, которой у кого-то нет, играет с YouTube — одна и та же загрузка у всех, если воспроизведение YouTube включено. Названия песен идут через бесплатный публичный сервер, зашифрованные кодом; это можно выключить: Настройки → Слушать вместе.';

  @override
  String get onThisNetwork => 'В этой сети';

  @override
  String backupSummary(
    Object playlists,
    Object playlistSongs,
    Object favorites,
    Object themes,
    Object smart,
    Object edits,
  ) {
    return 'плейлистов: $playlists (песен: $playlistSongs), избранного: $favorites, тем: $themes, умных плейлистов: $smart, правок: $edits';
  }

  @override
  String get notAPrismBackupInvalidJson =>
      'Это не резервная копия Prism (неверный JSON)';

  @override
  String get notAPrismBackup => 'Это не резервная копия Prism';

  @override
  String get backupIsFromANewerPrism =>
      'Копия создана в более новой версии Prism';

  @override
  String restored(Object name) {
    return '$name (восстановлен)';
  }

  @override
  String writingTagsIsNotSupportedFor(Object ext) {
    return 'Запись тегов в файлы $ext не поддерживается';
  }

  @override
  String couldNotWriteTags(Object e) {
    return 'Не удалось записать теги: $e';
  }

  @override
  String get songsWithThisLine => 'Песни с этой строкой';

  @override
  String get songsWithThisLineOnline => 'В YouTube Music';

  @override
  String get lyricsForWholeLibrary => 'Тексты для всей библиотеки';

  @override
  String get lyricsForLibraryNeedsOnline =>
      'Сначала включите «Искать тексты в сети»';

  @override
  String savingLyricsProgress(int done, int total, int found) {
    return 'Сохраняю тексты: $done из $total, найдено $found';
  }

  @override
  String lyricsSavedForSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Тексты сохранены для $count песни',
      many: 'Тексты сохранены для $count песен',
      few: 'Тексты сохранены для $count песен',
      one: 'Тексты сохранены для $count песни',
      zero: 'Сохраняет тексты в фоне, чтобы Поиск находил песню по строчке',
    );
    return '$_temp0';
  }

  @override
  String get tagFileBusy =>
      'Файл занят (его держит другая программа или плеер). Закройте его там или включите другую песню и сохраните снова.';

  @override
  String get tagsDidNotStickFileRestored =>
      'Теги не сохранились (файл восстановлен)';

  @override
  String get duplicateFinder => 'Поиск дубликатов';

  @override
  String get noDuplicatesFound => 'Дубликатов нет';

  @override
  String get removeFromLibrary => 'Убрать из библиотеки';

  @override
  String get deleteFile => 'Удалить файл…';

  @override
  String mb(Object mb) {
    return '$mb МБ';
  }

  @override
  String get chooseCoverImage => 'Выберите изображение обложки';

  @override
  String get tagsSavedABackupOfThe =>
      'Теги сохранены (копия оригинала оставлена)';

  @override
  String get editTags2 => 'Изменить теги';

  @override
  String get changeCover => 'Сменить обложку…';

  @override
  String get removeCover => 'Убрать обложку';

  @override
  String get track => 'Трек';

  @override
  String get thisFormatOggCanOnlyBe =>
      'Этот формат (OGG) можно только читать, но не изменять.';

  @override
  String get saveToFile => 'Сохранить в файл';

  @override
  String get savePrismBackup => 'Сохранить копию Prism';

  @override
  String get backupSaved => 'Копия сохранена';

  @override
  String backupFailed(Object e) {
    return 'Не удалось сохранить копию: $e';
  }

  @override
  String get restorePrismBackup => 'Восстановить копию Prism';

  @override
  String restored2(Object report) {
    return 'Восстановлено: $report';
  }

  @override
  String restoreFailed(Object e) {
    return 'Не удалось восстановить: $e';
  }

  @override
  String get theVisualizerWorksWithSongsFrom =>
      'Визуализатор работает с песнями из библиотеки';

  @override
  String get analysingTheSong => 'Анализ песни';

  @override
  String get couldNotAnalyseThisSong => 'Не удалось проанализировать песню';

  @override
  String get theVisualizerNeedsFfmpegWhichIs =>
      'Визуализатору нужен FFmpeg, которого нет на этом устройстве';

  @override
  String get low => 'НЧ';

  @override
  String thisDeviceSEqualizerHasBands(Object n, Object freqs, Object db) {
    return 'Эквалайзер устройства имеет полос: $n ($freqs Гц, ±$db дБ); кривая из 10 полос считывается на этих частотах. Усиление басов — системный эффект BassBoost, его кривая зависит от телефона. Некоторые телефоны и другие приложения-эквалайзеры (например, Wavelet) могут блокировать эффекты.';
  }

  @override
  String get changingEqBandsRebuildsTheLibmpv =>
      'Изменение полос эквалайзера перестраивает цепочку фильтров libmpv; быстрые движения сглаживаются, но возможен короткий щелчок.';

  @override
  String get livePitchShiftUsesResamplingTime =>
      'Живой сдвиг тона — это ресемплинг + растяжение (WSOLA); при экспорте используется rubberband, он звучит чище.';

  @override
  String get unknownSong => 'Неизвестная песня';

  @override
  String paused(Object who) {
    return 'Пауза · $who';
  }

  @override
  String get playingInPrism => 'Играет в Prism';

  @override
  String get paused2 => 'Пауза';

  @override
  String get openInAppleMusic => 'Открыть в Apple Music';

  @override
  String get openOnDeezer => 'Открыть в Deezer';

  @override
  String get thisDevice => 'Это устройство';

  @override
  String couldNotRead(Object path, Object e) {
    return 'Не удалось прочитать $path: $e';
  }

  @override
  String get topLevelMustBeAnObject => 'верхний уровень должен быть объектом';

  @override
  String noSongsFoundIn(Object file) {
    return 'В $file не найдено песен.';
  }

  @override
  String get theCsvFileHasNoSong => 'В файле CSV нет строк с песнями.';

  @override
  String get couldNotFindATitleColumn =>
      'Не найден столбец с названием. Ожидается заголовок вроде «Track name» или «Title».';

  @override
  String notValidJson(Object e) {
    return 'Неверный JSON: $e';
  }

  @override
  String get unknownJsonLayout => 'Неизвестная структура JSON.';

  @override
  String get couldNotFindASongList =>
      'Список песен в JSON не найден (ожидается «tracks», «items» или «playlists»).';

  @override
  String onlineServicesUnavailable(Object e) {
    return 'Онлайн-сервисы недоступны: $e';
  }

  @override
  String get dragOnTheWaveformToSelect => 'Сначала выделите часть на волне';

  @override
  String get saveAsNewTrack => 'Сохранить как новый трек';

  @override
  String get exportToFile => 'Экспорт в файл';

  @override
  String savedAndAddedToYourLibrary(Object path) {
    return 'Сохранено и добавлено в библиотеку:\n$path';
  }

  @override
  String get exportEdit => 'Экспорт правки';

  @override
  String get exported => 'Экспортировано';

  @override
  String exportFailed(Object e) {
    return 'Ошибка экспорта: $e';
  }

  @override
  String get editor => 'Редактор';

  @override
  String get readingWaveform => 'Чтение волны…';

  @override
  String get undoCtrlZ => 'Отменить (Ctrl+Z)';

  @override
  String get redoCtrlY => 'Повторить (Ctrl+Y)';

  @override
  String get saveExport => 'Сохранить / экспорт';

  @override
  String get saveAsNewTrack2 => 'Сохранить как новый трек…';

  @override
  String get exportToFile2 => 'Экспорт в файл…';

  @override
  String get playThisEditInThePlayer => 'Играть эту правку в плеере';

  @override
  String get livePresetTheOriginalFileIs =>
      'Живой пресет — исходный файл не меняется';

  @override
  String editedOriginal(Object a, Object b) {
    return 'Правка $a  ·  оригинал $b';
  }

  @override
  String selection(Object a, Object b) {
    return 'Выделение $a – $b';
  }

  @override
  String get xEdit3 => 'Правка';

  @override
  String get splitAtCursor => 'Разрезать у курсора';

  @override
  String get cut => 'Вырезать';

  @override
  String get trimToSelection => 'Обрезать по выделению';

  @override
  String get speed2 => 'Скорость…';

  @override
  String get speedPitchKept => 'Скорость (тон сохраняется)';

  @override
  String get pitch2 => 'Тон…';

  @override
  String get pitchSpeedKept => 'Тон (скорость сохраняется)';

  @override
  String get volume => 'Громкость…';

  @override
  String get volumeOfSelection => 'Громкость выделения';

  @override
  String get fadeIn => 'Нарастание…';

  @override
  String get fadeIn2 => 'Нарастание';

  @override
  String get fadeOut => 'Затухание…';

  @override
  String get fadeOut2 => 'Затухание';

  @override
  String get pausePreview => 'Остановить просмотр';

  @override
  String get playPreview => 'Прослушать';

  @override
  String get aOriginal => 'A  оригинал';

  @override
  String get bEdited => 'B  правка';

  @override
  String get apply => 'Применить';

  @override
  String get dragToSelectTapToMove =>
      'Тяните — выделить · нажатие — курсор · щипок или Ctrl+колесо — масштаб · колесо — прокрутка · Пробел — играть, Del — вырезать, Ctrl+Z / Ctrl+Y — отмена / повтор';

  @override
  String get keysLocalOnly =>
      'Ключи читаются только из этого локального файла (не хранятся ни в приложении, ни в репозитории). См. README → Online services.';

  @override
  String boostMayClip(Object db) {
    return 'Усиление на $db дБ может вызвать перегруз — уменьшите предусиление.';
  }

  @override
  String get limiterNote => '(В Windows пики срезает лимитер.)';

  @override
  String editedVsOriginal(Object a, Object b) {
    return 'Правка $a  ·  оригинал $b';
  }

  @override
  String oauthConnected(Object service) {
    return 'Подключено к $service';
  }

  @override
  String get oauthFailed => 'Не удалось войти';

  @override
  String get oauthCloseTab => 'Можно закрыть эту вкладку и вернуться в Prism.';

  @override
  String get oauthWrongState => 'Неверный state';

  @override
  String decade(Object year) {
    return '$year-е';
  }

  @override
  String connectedAsWithDetail(Object name, Object detail) {
    return 'Подключено: $name ($detail)';
  }

  @override
  String get langSystem => 'Как в системе';

  @override
  String get langTitle => 'Язык';

  @override
  String get langEnglish => 'English';

  @override
  String get langRussian => 'Русский';

  @override
  String get smartMostPlayed => 'Самые прослушиваемые';

  @override
  String get smartRecentlyAdded => 'Недавно добавленные';

  @override
  String get smartForgottenGems => 'Забытые жемчужины';

  @override
  String get eqPresetFlat => 'Ровно';

  @override
  String get eqPresetCustom => 'Свой';

  @override
  String get eqPresetBassBoost => 'Басы';

  @override
  String get eqPresetVocal => 'Вокал';

  @override
  String get eqPresetTreble => 'Высокие';

  @override
  String get eqPresetRock => 'Рок';

  @override
  String get eqPresetElectronic => 'Электроника';

  @override
  String get eqPresetPop => 'Поп';

  @override
  String get eqPresetHipHop => 'Хип-хоп';

  @override
  String get eqPresetJazz => 'Джаз';

  @override
  String get eqPresetClassical => 'Классика';

  @override
  String get eqPresetAcoustic => 'Акустика';

  @override
  String get eqPresetSpeech => 'Речь';

  @override
  String get trayShow => 'Открыть Prism';

  @override
  String get trayQuit => 'Выход';

  @override
  String hoursValue(Object h) {
    return '$h ч';
  }

  @override
  String get edAbortLive =>
      'Отключить незавершённый Live Preset и выйти? Правки останутся в редакторе.';

  @override
  String get edExit => 'Выйти из редактора';

  @override
  String get edAbort => 'Отменить операцию и выйти?';

  @override
  String get edStay => 'Остаться';

  @override
  String get edAutosave =>
      'Правки сохраняются автоматически. Исходный файл не меняется.';

  @override
  String get edSaveError => 'Не удалось сохранить правки. Всё равно выйти?';

  @override
  String get edSelectAll => 'Выделить всё';

  @override
  String get edClear => 'Снять выделение';

  @override
  String get edRange => 'Выделение';

  @override
  String get edCut => 'Вырезать';

  @override
  String get edTrim => 'Оставить выделение';

  @override
  String get edSilence => 'Заглушить';

  @override
  String get edOptions => 'Настройки волны';

  @override
  String get edAdvanced => 'Качество, теги и обложка';

  @override
  String get edReplace => 'Заменить файл';

  @override
  String get edReplaceAsk =>
      'Заменить оригинал и очистить историю правок? Prism сохранит резервную копию.';

  @override
  String get edFinalizing => 'Завершение экспорта…';

  @override
  String get edTools => 'Инструменты';

  @override
  String get edTransitions => 'Затухание и переходы';

  @override
  String get edBackSec => 'На секунду назад';

  @override
  String get edNextSec => 'На секунду вперёд';

  @override
  String get edFit => 'Весь трек';

  @override
  String get edFileName => 'Имя файла';

  @override
  String get edExists => 'Файл уже существует. Выберите другое имя.';

  @override
  String get edSplitHint => 'Поставьте курсор внутри фрагмента';

  @override
  String get edTabEdit => 'Правка';

  @override
  String get edTabSegment => 'Фрагмент';

  @override
  String get edTabQuick => 'Обработка';

  @override
  String get edExport => 'Экспорт';

  @override
  String get edRippleDelete => 'Вырезать со сдвигом';

  @override
  String get edDeleteGap => 'Удалить, оставить паузу';

  @override
  String get edDuplicate => 'Дублировать';

  @override
  String get edLoopN => 'Повторить…';

  @override
  String get edLoopTitle => 'Повторить выделение';

  @override
  String get edReverse => 'Задом наперёд';

  @override
  String get edMerge => 'Склеить песни…';

  @override
  String get edMergeTitle => 'Добавить в конец';

  @override
  String edAddN(Object n) {
    return 'Добавить $n';
  }

  @override
  String get edAutoTrim => 'Убрать тишину по краям';

  @override
  String get edRemoveSilence => 'Убрать тишину внутри';

  @override
  String get edNormalize => 'Нормализовать пики';

  @override
  String get edLoudness => 'Выровнять громкость…';

  @override
  String get edLoudnessTitle => 'Целевая громкость';

  @override
  String get edNothingToDo => 'Здесь нечего делать';

  @override
  String get edRingtone => 'Сохранить как рингтон';

  @override
  String get edRingtoneSet => 'Поставить на звонок';

  @override
  String get edRingtoneDone => 'Рингтон установлен';

  @override
  String get edRingtoneAllow =>
      'Разрешите Prism менять системные настройки и нажмите ещё раз';

  @override
  String get edRingtoneSave => 'Сохранить рингтон';

  @override
  String get edMakingRingtone => 'Создание рингтона…';

  @override
  String get edRenderingPreset => 'Подготовка живого пресета…';

  @override
  String get edRenderingPreview => 'Подготовка прослушивания…';

  @override
  String get edLoopSel => 'Петля по выделению (L)';

  @override
  String get edFollow => 'Следовать за курсором';

  @override
  String get edSnapZero => 'Привязка к нулю сигнала';

  @override
  String get edSnapBeats => 'Привязка к долям';

  @override
  String get edSnapSilence => 'Привязка к тишине';

  @override
  String get edZoomIn => 'Приблизить (+)';

  @override
  String get edZoomOut => 'Отдалить (-)';

  @override
  String edSegmentN(Object n, Object total) {
    return 'Фрагмент $n из $total';
  }

  @override
  String get edRamp => 'Плавное изменение скорости';

  @override
  String get edRampTo => 'Скорость в конце';

  @override
  String get edVolume => 'Громкость';

  @override
  String get edCrossfadeNext => 'Кроссфейд со следующим';

  @override
  String get edCurve => 'Кривая';

  @override
  String get edCurveLinear => 'Линейная';

  @override
  String get edCurveSmooth => 'Плавная';

  @override
  String get edCurveS => 'S-образная';

  @override
  String get edCurveFast => 'Быстрый старт';

  @override
  String get edCurveSlow => 'Медленный старт';

  @override
  String get edEq => 'Эквалайзер';

  @override
  String get edMid => 'СЧ';

  @override
  String get edHigh => 'ВЧ';

  @override
  String get edGate => 'Шумовой гейт';

  @override
  String get edGateHint => 'Глушит всё, что тише заданного уровня';

  @override
  String get edGateLevel => 'Уровень';

  @override
  String get edVbr => 'Переменный битрейт (VBR)';

  @override
  String edVbrQuality(Object q) {
    return 'Качество $q (0 лучшее, 9 самый маленький файл)';
  }

  @override
  String edBitrate(Object kbps) {
    return '$kbps кбит/с';
  }

  @override
  String edWavBits(Object bits) {
    return '$bits бит';
  }

  @override
  String edFlacLevel(Object n) {
    return 'Сжатие $n';
  }

  @override
  String get edApplyEq => 'Применить общий эквалайзер';

  @override
  String get edKeepTags => 'Сохранить теги и обложку';

  @override
  String get edKeepCover => 'Оставить обложку';

  @override
  String get edOverwrite => 'Заменить оригинал (копия сохранится)';

  @override
  String edOverwriteDone(Object path) {
    return 'Оригинал заменён. Копия: $path';
  }

  @override
  String edOverwriteUnsupported(Object ext) {
    return 'Файлы $ext нельзя заменить, сохраните как новый трек';
  }

  @override
  String edOverwriteFailed(Object e) {
    return 'Не удалось заменить файл, оригинал возвращён: $e';
  }

  @override
  String get edHelpDesktop =>
      'Тяните — выделить, тяните край — подправить, клик — курсор, двойной клик выделяет фрагмент. Колесо — прокрутка, Ctrl+колесо — масштаб. Пробел — играть, S — разрезать, Del — вырезать со сдвигом, Shift+Del — удалить с паузой, T — обрезать, R — задом наперёд, L — петля, B — A/B, Ctrl+D — дублировать, Ctrl+A — выделить всё, Ctrl+E — экспорт, Ctrl+Z / Ctrl+Y — отмена / повтор, стрелки — курсор, + - 0 — масштаб.';

  @override
  String get edHelpTouch =>
      'Тяните — выделить, тяните край — подправить, нажатие — курсор, двойное нажатие выделяет фрагмент. Щипок — масштаб, двумя пальцами — прокрутка. Зажмите блок под волной, чтобы переместить его.';

  @override
  String lyricsError(Object e) {
    return 'Ошибка текста: $e';
  }

  @override
  String get lyricsOffsetTitle => 'Смещение текста';

  @override
  String get lyricsOffsetHint =>
      'Плюс показывает строки раньше, минус позже. Сохраняется для этой песни.';

  @override
  String get vizSensitivity => 'Чувствительность визуализатора';

  @override
  String get vizLowPower => 'Экономный визуализатор';

  @override
  String get vizLowPowerHint => '30 кадров в секунду и меньше деталей';

  @override
  String get vizLive => 'Живой спектр';

  @override
  String get vizLiveHint =>
      'Реагирует на то, что реально играет, включая стримы и эквалайзер. Android требует для этого разрешение на микрофон; Prism ничего не записывает.';

  @override
  String get vizLiveRefused =>
      'Разрешение не выдано, визуализатор продолжит анализировать файл';

  @override
  String get metaTitle => 'Исправить данные песни';

  @override
  String get metaFix => 'Исправить данные…';

  @override
  String get metaFixAlbum => 'Исправить данные этих песен';

  @override
  String get metaSearchAll => 'Найти для всех';

  @override
  String get metaSaveAll => 'Сохранить всё';

  @override
  String get metaSave => 'Сохранить в файл';

  @override
  String get metaResearch => 'Искать снова';

  @override
  String get metaNothingFound =>
      'Ничего не найдено. Попробуйте другие слова выше или введите данные вручную.';

  @override
  String get metaCandidates => 'Найдено';

  @override
  String get metaUseCover => 'Использовать эту обложку';

  @override
  String metaSavedN(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Сохранено $count песни, копии оригиналов оставлены',
      many: 'Сохранено $count песен, копии оригиналов оставлены',
      few: 'Сохранено $count песни, копии оригиналов оставлены',
      one: 'Сохранена $count песня, копия оригинала оставлена',
    );
    return '$_temp0';
  }

  @override
  String metaSaveFailed(Object e) {
    return 'Не удалось сохранить: $e';
  }

  @override
  String get yandexChanged =>
      'Яндекс Музыка ответила неожиданно. Официального API у неё нет, поэтому это может сломаться в любой момент. Экспортируйте плейлист в CSV или JSON и импортируйте файл.';

  @override
  String get yandexNeedsToken =>
      'Поделитесь доступной ссылкой из Яндекс Музыки или выберите экспорт CSV или JSON.';

  @override
  String get yandexPlaylist => 'Плейлист Яндекс Музыки';

  @override
  String get yandexLikes => 'Любимые песни (Яндекс Музыка)';

  @override
  String get yandexLabel => 'Яндекс Музыка';

  @override
  String get yandexDescribe =>
      'Экспериментальная поддержка публичных ссылок. Можно импортировать файл экспорта.';

  @override
  String get yandexTokenTitle => 'Ваш токен Яндекс Музыки';

  @override
  String get yandexTokenSteps =>
      'Нужен только для ваших плейлистов и лайков; публичные ссылки работают без него.\n\n1. Откройте инструкцию ниже.\n2. Выполните шаги для браузера, войдя в свой аккаунт Яндекса.\n3. Скопируйте токен и вставьте сюда.';

  @override
  String get yandexOpenGuide => 'Открыть инструкцию (сообщество)';

  @override
  String get yandexToken => 'Токен';

  @override
  String get yandexTokenPrivate =>
      'Токен даёт доступ к вашему аккаунту Яндекса: никому его не передавайте. Prism хранит его в защищённом хранилище системы и отправляет только на api.music.yandex.net.';

  @override
  String regionBlocked(Object service) {
    return '$service недоступен из вашей страны или сети (блокирует сам сервис). Экспортируйте плейлист в CSV или JSON и импортируйте файл.';
  }

  @override
  String get setUpYandexToken => 'Вставить токен';

  @override
  String get shareTitle => 'Поделиться плейлистом';

  @override
  String shareHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Отправьте этот код другу. В нём названия $count песни, без аудио и путей к файлам; Prism найдёт их в его библиотеке или подключённых сервисах.',
      many:
          'Отправьте этот код другу. В нём названия $count песен, без аудио и путей к файлам; Prism найдёт их в его библиотеке или подключённых сервисах.',
      few:
          'Отправьте этот код другу. В нём названия $count песен, без аудио и путей к файлам; Prism найдёт их в его библиотеке или подключённых сервисах.',
      one:
          'Отправьте этот код другу. В нём название $count песни, без аудио и путей к файлам; Prism найдёт её в его библиотеке или подключённых сервисах.',
    );
    return '$_temp0';
  }

  @override
  String get shareLong =>
      'Код длинный, некоторые мессенджеры могут его обрезать. Если так, отправьте файл.';

  @override
  String get shareSaveFile => 'Сохранить файл .liner';

  @override
  String get shareSaved => 'Файл сохранён';

  @override
  String get shareButton => 'Поделиться';

  @override
  String get shareBadCode =>
      'Код повреждён или обрезан. Попросите его ещё раз или файл .liner.';

  @override
  String get shareNewerVersion =>
      'Этот код создан более новой версией Prism. Обновите приложение, чтобы открыть его.';

  @override
  String get shareTooBig => 'Этот плейлист слишком большой.';

  @override
  String get shareEmpty => 'В этом коде нет песен.';

  @override
  String get shareDefaultName => 'Плейлист от друга';

  @override
  String get shareRecognized => 'Плейлист от друга';

  @override
  String orderSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Выбрано $count',
      many: 'Выбрано $count',
      few: 'Выбрано $count',
      one: 'Выбрана $count',
    );
    return '$_temp0';
  }

  @override
  String get orderMoveTop => 'В начало';

  @override
  String get orderMoveBottom => 'В конец';

  @override
  String get orderSelect => 'Выбрать несколько';

  @override
  String get orderSort => 'Сортировка';

  @override
  String get orderCustom => 'Мой порядок';

  @override
  String orderSortedHint(Object by) {
    return 'Сортировка: $by. Ваш порядок сохранён.';
  }

  @override
  String get orderBackToCustom => 'Вернуть мой порядок';

  @override
  String get orderKeepThis => 'Сделать моим порядком';

  @override
  String get wrapPreview => 'В процессе';

  @override
  String get wrapLatest => 'Последние завершённые';

  @override
  String get wrapArchive => 'Архив';

  @override
  String get wrapMono => 'Монохром Prism';

  @override
  String get wrapCover => 'Цвета обложки';

  @override
  String get wrapTheme => 'Текущая тема';

  @override
  String get wrapReplay => 'Посмотреть снова';

  @override
  String get wrapSummary => 'Музыка в цифрах';

  @override
  String get wrapDiscoveries => 'Открытия';

  @override
  String get wrapRepeat => 'На повторе';

  @override
  String get wrapDays => 'Дни прослушивания';

  @override
  String get wrapPeak => 'Месяц с максимумом музыки';

  @override
  String get wrapStyle => 'Как ты слушаешь';

  @override
  String get wrapNight => 'Полуночник';

  @override
  String get wrapNightRule =>
      'Больше половины запусков с 00 до 06 при 10 и более прослушиваниях';

  @override
  String get wrapExplorer => 'Первооткрыватель';

  @override
  String get wrapExplorerRule => 'Впервые прослушано 20 или больше треков';

  @override
  String get wrapDaily => 'Каждый день';

  @override
  String get wrapDailyRule => 'Музыка звучала хотя бы 7 дней подряд';

  @override
  String get wrapRepeatRule => 'Один трек звучал хотя бы в 5 разных дней';

  @override
  String get wrapCurrent => 'Текущая карточка';

  @override
  String get wrapFinal => 'Итоговый постер';

  @override
  String get wrapAll => 'Все карточки';

  @override
  String get wrapSave => 'Сохранить PNG';

  @override
  String get wrapTime => 'Время прослушивания';

  @override
  String get wrapArtists => 'Исполнители';

  @override
  String get wrapNow => 'Этот период';

  @override
  String get wrapMost => 'Больше всего времени за музыкой';

  @override
  String get wrapFallback => 'Нет обложки · монохром';

  @override
  String get wrapDailyChart => 'Музыка по дням';

  @override
  String get wrapMonthlyChart => 'Музыка по месяцам';

  @override
  String get wrapYearlyChart => 'Музыка по годам';

  @override
  String get statsToday => 'Сегодня';

  @override
  String get statsActivity => 'Активность';

  @override
  String get statsStorage => 'Размер файлов';

  @override
  String get statsHeard => 'Прослушанные песни';

  @override
  String get statsPrevious => 'Предыдущий период';

  @override
  String get statsNext => 'Следующий период';

  @override
  String get statsSearch => 'Песня или исполнитель';

  @override
  String get statsClock => 'Время';

  @override
  String get statsSort => 'Сортировка';

  @override
  String get statsInsights => 'Главное за период';

  @override
  String get statsRepeat => 'Повторное прослушивание';

  @override
  String get statsTodayHero => 'Сегодня вы слушали музыку';

  @override
  String get statsMinutes => 'Минуты';

  @override
  String get statsFirst => 'Впервые услышали';

  @override
  String get statsByYear => 'Годы';

  @override
  String get statsNewVsRepeat => 'Новое и повторы';

  @override
  String statsNewVsRepeatNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песни услышаны впервые',
      many: '$count песен услышаны впервые',
      few: '$count песни услышаны впервые',
      one: '$count песня услышана впервые',
    );
    return '$_temp0';
  }

  @override
  String get statsNewPlays => 'Открытия';

  @override
  String get statsRepeatPlays => 'Знакомые песни';

  @override
  String get statsStoryPlay => 'Показать как историю';

  @override
  String get statsSaveImage => 'Сохранить карточку как картинку';

  @override
  String get statsImageSaved => 'Картинка сохранена';

  @override
  String statsMinutesUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'минуты',
      many: 'минут',
      few: 'минуты',
      one: 'минута',
    );
    return '$_temp0';
  }

  @override
  String statsDaysInARow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'дня подряд',
      many: 'дней подряд',
      few: 'дня подряд',
      one: 'день подряд',
    );
    return '$_temp0';
  }

  @override
  String get statsWrappedNew => 'Вы открыли для себя';

  @override
  String statsNewSongsUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'новые песни',
      many: 'новых песен',
      few: 'новые песни',
      one: 'новую песню',
    );
    return '$_temp0';
  }

  @override
  String get bgMesh => 'Сетка цветов';

  @override
  String get bgMeshDesc => 'Мягкие цвета медленно перетекают друг в друга.';

  @override
  String get bgAurora => 'Северное сияние';

  @override
  String get bgAuroraDesc => 'Занавеси света плывут по тёмному небу.';

  @override
  String get bgBlobs => 'Жидкие капли';

  @override
  String get bgBlobsDesc =>
      'Формы сливаются и делятся, как в лавовой лампе, и надуваются от басов.';

  @override
  String get bgGradient => 'Градиент';

  @override
  String get bgGradientDesc =>
      'Неподвижный градиент. Выберите пресет ниже. После отрисовки не тратит энергию.';

  @override
  String get bgStarfield => 'Звёздное поле';

  @override
  String get bgStarfieldDesc =>
      'Звёзды дрейфуют на разной глубине, а по небу изредка пролетают метеоры.';

  @override
  String get bgRain => 'Дождь';

  @override
  String get bgRainDesc => 'Тонкий падающий дождь. Мышь работает как ветер.';

  @override
  String get bgSnow => 'Снег';

  @override
  String get bgSnowDesc => 'Снежинки падают слоями.';

  @override
  String get bgImage => 'Моя картинка';

  @override
  String get bgImageDesc =>
      'Ваша картинка за приложением. Ниже можно размыть и затемнить.';

  @override
  String get bgVideo => 'Моё видео';

  @override
  String get bgVideoDesc =>
      'Первые 30 секунд вашего видео как беззвучная петля, 12 кадров в секунду.';

  @override
  String get bgChooseImage => 'Выбрать картинку…';

  @override
  String get bgChooseVideo => 'Выбрать видео…';

  @override
  String get bgPreparingVideo => 'Подготовка видео…';

  @override
  String get bgVideoFailed =>
      'Не удалось прочитать это видео на этом устройстве.';

  @override
  String get bgPresets => 'Пресеты';

  @override
  String get bgDim => 'Затемнение';

  @override
  String get bgParallax => 'Параллакс';

  @override
  String get bgParallaxHint => 'Фон немного сдвигается вслед за мышью';

  @override
  String get bgBatterySaver => 'Экономия батареи';

  @override
  String get bgBatterySaverHint =>
      '20 кадров в секунду, меньше деталей, без размытия и матовых панелей';

  @override
  String get bgPresetDusk => 'Сумерки';

  @override
  String get bgPresetOcean => 'Океан';

  @override
  String get bgPresetForest => 'Лес';

  @override
  String get bgPresetEmber => 'Угли';

  @override
  String get bgPresetIce => 'Лёд';

  @override
  String get bgPresetGraphite => 'Графит';

  @override
  String get bgPresetRose => 'Роза';

  @override
  String get bgPresetNight => 'Ночь';

  @override
  String get bgDensity => 'Плотность';

  @override
  String get bgSize => 'Размер';

  @override
  String get updateCheck => 'Проверить обновления';

  @override
  String get updateAuto => 'Проверять при запуске';

  @override
  String get updateAutoHint =>
      'Раз в день спрашивает у GitHub последнюю версию';

  @override
  String get updateChecking => 'Проверка обновлений…';

  @override
  String updateNone(Object version) {
    return 'У вас последняя версия ($version)';
  }

  @override
  String updateFailed(Object reason) {
    return 'Не удалось проверить обновления: $reason';
  }

  @override
  String updateAvailable(Object version) {
    return 'Вышла версия $version';
  }

  @override
  String get updateHowTo =>
      'Скачайте новый установщик или APK и установите поверх этой версии. Библиотека и настройки сохранятся.';

  @override
  String get updateOpen => 'Открыть страницу загрузки';

  @override
  String get privacy => 'Приватность';

  @override
  String get privacyNoLocationTitle =>
      'Prism не определяет ваше местоположение';

  @override
  String get privacyNoLocationText =>
      'Нет аналитики, телеметрии, рекламы и отчётов о сбоях. Нет идентификатора устройства. У Prism нет своих аккаунтов и серверов.';

  @override
  String get privacyPermsTitle => 'Разрешения Android';

  @override
  String get privacyPermMusic => 'Музыка и аудиофайлы';

  @override
  String get privacyPermMusicWhy =>
      'Чтобы читать вашу музыку. Запрашивается, когда вы добавляете папку.';

  @override
  String get privacyPermPlayback => 'Воспроизведение в фоне';

  @override
  String get privacyPermPlaybackWhy =>
      'Чтобы музыка играла при выключенном экране.';

  @override
  String get privacyPermNotify => 'Уведомления';

  @override
  String get privacyPermNotifyWhy => 'Только уведомление плеера с кнопками.';

  @override
  String get privacyPermInternet => 'Интернет и состояние сети';

  @override
  String get privacyPermInternetWhy =>
      'Для запросов из списка ниже и чтобы знать, есть ли сеть.';

  @override
  String get privacyPermMic => 'Микрофон (только живой визуализатор)';

  @override
  String get privacyPermMicWhy =>
      'Android относит свой визуализатор к микрофону. Запрашивается, только когда вы его включаете. Prism ничего не записывает.';

  @override
  String get privacyPermRingtone =>
      'Изменение системных настроек (только рингтон)';

  @override
  String get privacyPermRingtoneWhy =>
      'Чтобы поставить рингтон из редактора. Вы разрешаете это на системном экране, когда пользуетесь функцией.';

  @override
  String get privacyPermsFooter =>
      'Никогда не запрашиваются: местоположение, Bluetooth, данные Wi-Fi, состояние телефона, контакты, аккаунты, рекламный идентификатор.';

  @override
  String get privacyWindowsTitle => 'Windows';

  @override
  String get privacyWindowsText =>
      'Не требует особых разрешений и не использует службу определения местоположения Windows. До версии 1.2 одна библиотека запускала её при старте, поэтому Windows могла показывать, что Prism использует местоположение. Prism не читал и не отправлял результат, эта библиотека удалена. Горячие клавиши регистрируются по одной комбинации: Prism слышит только их и никогда не видит другие нажатия.';

  @override
  String get privacySentTitle => 'Что покидает устройство';

  @override
  String get privacySentFooter =>
      'Каждый сервер видит ваш IP-адрес, как при любом запросе в интернет. Prism никогда не выясняет, где находится этот адрес.';

  @override
  String get privacySentUpdates => 'Проверка обновлений: GitHub';

  @override
  String get privacySentUpdatesWhat =>
      'Отправляется версия приложения. Автоматически, отключается в разделе «О программе».';

  @override
  String get privacySentInfo => 'Недостающие данные: Apple, Deezer';

  @override
  String get privacySentInfoWhat =>
      'Отправляются название и исполнитель. Автоматически, отключается в разделе «Библиотека».';

  @override
  String get privacySentLyrics => 'Тексты песен: LRCLIB';

  @override
  String get privacySentLyricsWhat =>
      'Отправляются название, исполнитель, альбом и длина песни, для которой вы открыли текст.';

  @override
  String get privacySentFonts => 'Шрифт: Google Fonts';

  @override
  String get privacySentFontsWhat =>
      'Шрифт приложения скачивается один раз. Ничего о вас и вашей музыке не отправляется.';

  @override
  String get privacySentImport =>
      'Импорт: Spotify, YouTube, SoundCloud, Deezer, Apple Music, Яндекс Музыка';

  @override
  String get privacySentImportWhat =>
      'Только при импорте: ссылка, которую вы указали. Скопированная ссылка остаётся на устройстве, пока вы не нажмёте «Импорт». Фото или скриншот читается прямо на устройстве: сама картинка никуда не отправляется, найденные названия песен ищутся как при любом импорте.';

  @override
  String get privacySentOnline => 'Поиск и прослушивание онлайн';

  @override
  String get privacySentOnlineWhat =>
      'Выбранные сервисы получают текст запроса. YouTube, SoundCloud и Audius также получают запросы на воспроизведение. В каталогах доступны Apple Music, Deezer и Spotify. Поиск на сайте открывает выбранный сервис.';

  @override
  String get privacySentFixer =>
      'Исправление данных: MusicBrainz, Cover Art Archive, Apple, AcoustID';

  @override
  String get privacySentFixerWhat =>
      'Когда вы им пользуетесь: название, исполнитель, альбом. AcoustID только с вашим ключом.';

  @override
  String get privacySentTogether =>
      'Совместное прослушивание: публичные серверы или ваш Wi-Fi';

  @override
  String get privacySentTogetherWhat =>
      'Во время сеанса: что играет и имя, которое вы указали. Без имени вы показываетесь как «Кто-то», а не именем компьютера.';

  @override
  String get privacySentDiscord => 'Статус в Discord';

  @override
  String get privacySentDiscordWhat =>
      'Discord получает статус, данные песни и общедоступные ссылки. В сеансе может быть видно число участников. Режим «Приватно» скрывает трек и группу. При поиске обложек Apple и Deezer получают название и исполнителя.';

  @override
  String get privacyFullText => 'Подробнее о конфиденциальности';

  @override
  String get privacyContinue => 'Продолжить';

  @override
  String get vizLiveAskTitle => 'Android спросит про микрофон';

  @override
  String get vizLiveAskText =>
      'Живой визуализатор использует Visualizer API, который Android относит к микрофону. Prism читает только звук, который играет сам. Ничего не записывается и не отправляется.';

  @override
  String get removeFromPrism => 'Убрать из Prism';

  @override
  String get removeFromPrismHint => 'Файл останется на диске';

  @override
  String removeFromPrismAsk(String title) {
    return 'Убрать «$title» из Prism?';
  }

  @override
  String get removeFromPrismText =>
      'Песня попадёт в корзину в библиотеке. Файл останется на диске. Удаление и восстановление синхронизируются.';

  @override
  String get removeFromPrismDone => 'Убрано из Prism. Файл остался на диске.';

  @override
  String get undoAction => 'Отменить';

  @override
  String get removedSongs => 'Корзина';

  @override
  String removedSongsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песен скрыто в Prism',
      few: '$count песни скрыты в Prism',
      one: '$count песня скрыта в Prism',
      zero: 'Ничего не убрано',
    );
    return '$_temp0';
  }

  @override
  String get removedSongsHelp =>
      'Верните песни с историей и плейлисты с их порядком. Файлы остаются на диске. Для старых удалений доступен только повторный поиск.';

  @override
  String get restoreAction => 'Вернуть';

  @override
  String get importSupported =>
      'Spotify, YouTube, SoundCloud, Яндекс Музыка, Apple Music или Deezer. Доступ зависит от сервиса.';

  @override
  String get importFileOrDrop =>
      'Или перетащите сюда файл: CSV, JSON, M3U, .liner';

  @override
  String get importFileHint => 'Или выберите файл: CSV, JSON, M3U, .liner';

  @override
  String get importDropHere => 'Отпустите, чтобы импортировать';

  @override
  String get importClipboardAsk => 'Импортировать этот плейлист?';

  @override
  String get importRecent => 'Недавние импорты';

  @override
  String get importResync => 'Синхронизировать';

  @override
  String get importSynced => 'Синхронизация с источником';

  @override
  String get importAccept => 'Песня верная';

  @override
  String importAcceptAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Принять все $count',
      few: 'Принять все $count',
      one: 'Принять $count',
    );
    return '$_temp0';
  }

  @override
  String get importReview => 'Проверка';

  @override
  String get importReviewEmpty =>
      'Проверять нечего. Песни, в которых Prism не уверен, будут ждать здесь.';

  @override
  String importReviewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песен на проверку',
      few: '$count песни на проверку',
      one: '$count песня на проверку',
    );
    return '$_temp0';
  }

  @override
  String get importReviewHint => 'Одно нажатие, чтобы принять или исправить';

  @override
  String get importAdvanced => 'Дополнительно: подключить аккаунт';

  @override
  String get importAdvancedHint =>
      'Необязательно. Только для личных плейлистов, любимых треков и длинных списков Spotify.';

  @override
  String get importNotConnected => 'Не подключено';

  @override
  String get importOneScreenHint => 'Из ссылки или файла, на одном экране';

  @override
  String get importOnlyLibrarySearched =>
      'Поиск шёл только по вашей библиотеке. Если включить YouTube, Prism поищет остальное там.';

  @override
  String get importFindOnYoutube => 'Найти остальное на YouTube';

  @override
  String get importSearchAgain => 'Снова поискать ненайденные песни';

  @override
  String get importStepsSpotify =>
      'Для личных плейлистов и любимых треков. Публичные ссылки уже работают.\n1. Откройте developer.spotify.com/dashboard и создайте приложение с Web API.\n2. Добавьте redirect URI http://127.0.0.1:43821/callback.\n3. Скопируйте Client ID.\n4. В разделе «Онлайн-сервисы» нажмите «Создать файл», вставьте его как spotify.clientId, нажмите «Обновить», затем подключитесь.';

  @override
  String get importStepsYoutube =>
      'Для личных плейлистов и понравившихся видео. Публичные ссылки уже работают.\n1. Откройте console.cloud.google.com и создайте проект с YouTube Data API v3.\n2. Добавьте себя тестовым пользователем на экране согласия OAuth.\n3. Создайте OAuth-клиент типа Desktop app.\n4. В разделе «Онлайн-сервисы» нажмите «Создать файл», вставьте youtube.oauthClientId и youtube.oauthClientSecret, нажмите «Обновить», затем подключитесь.';

  @override
  String get importStepsSoundcloud =>
      'Ссылкам SoundCloud это нужно, либо экспортируйте плейлист в файл.\n1. Откройте soundcloud.com/you/apps и зарегистрируйте приложение. SoundCloud может потребоваться его одобрить.\n2. Добавьте redirect URI http://127.0.0.1:43822/callback.\n3. В разделе «Онлайн-сервисы» нажмите «Создать файл», вставьте soundcloud.clientId и soundcloud.clientSecret, нажмите «Обновить».';

  @override
  String get importStepsYandex => 'Только публичные ссылки и файлы экспорта.';

  @override
  String get importErrorOffline =>
      'Похоже, нет интернета. Проверьте подключение и попробуйте снова.';

  @override
  String importErrorSlowDown(String service) {
    return '$service просит подождать. Подождите несколько минут и попробуйте снова.';
  }

  @override
  String importErrorServer(String service) {
    return 'У $service сейчас проблемы. Попробуйте позже.';
  }

  @override
  String get importErrorPrivate =>
      'Этот плейлист закрыт или удалён. Сделайте его публичным или экспортируйте в файл и импортируйте его.';

  @override
  String importErrorRegion(String service) {
    return '$service не отвечает из вашей страны или сети. Экспортируйте плейлист в файл CSV или JSON и импортируйте его.';
  }

  @override
  String importErrorAccount(String service) {
    return 'Этот список закрыт, поэтому $service нужен ваш аккаунт. Подключите его или экспортируйте файл.';
  }

  @override
  String importErrorNeedsKey(String service) {
    return 'Для ссылок $service требуется одобренное приложение. Можно импортировать файл экспорта.';
  }

  @override
  String importErrorCantRead(String service) {
    return 'Не удалось прочитать страницу $service. Возможно, она изменилась. Экспортируйте плейлист в файл и импортируйте его.';
  }

  @override
  String importErrorFile(String problem) {
    return '$problem Prism читает файлы CSV, JSON, M3U и .liner.';
  }

  @override
  String importErrorFileGone(String path) {
    return 'Файла больше нет по адресу $path. Выберите его снова.';
  }

  @override
  String get importErrorUnknown =>
      'При чтении что-то пошло не так. Попробуйте экспортировать плейлист в файл.';

  @override
  String importSkipNotFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Пропустить $count ненайденных',
      few: 'Пропустить $count ненайденные',
      one: 'Пропустить $count ненайденную',
    );
    return '$_temp0';
  }

  @override
  String get seekBarCustomize => 'Настроить полосу перемотки';

  @override
  String get seekBarOwnColor => 'Свой цвет';

  @override
  String get seekBarOwnColorHint => 'Выключено: полоса следует теме';

  @override
  String get seekBarColor => 'Цвет';

  @override
  String get seekBarSize => 'Высота';

  @override
  String get seekBarDensity => 'Количество полос';

  @override
  String get seekBarThickness => 'Толщина';

  @override
  String get seekBarDim => 'Яркость непроигранной части';

  @override
  String get seekBarReact => 'Реакция на музыку';

  @override
  String get seekBarHead => 'Показывать указатель';

  @override
  String get seekBarTimes => 'Показывать время';

  @override
  String get seekBarReset => 'Сбросить настройки полосы';

  @override
  String get importDownloadAsk => 'Откуда скачивать?';

  @override
  String get importDownloadTerms =>
      'Включает поиск и воспроизведение на YouTube. Скачивание нарушает правила YouTube и может перестать работать. Сохраняйте только музыку, на которую у вас есть разрешение. В Windows Prism может обновлять yt-dlp с GitHub.';

  @override
  String get importSaveExplanation =>
      'При импорте Prism отправит названия и исполнителей выбранным сервисам. Подтверждённые записи попадут в «Песни». Выбор запомнится. Возможен расход трафика.';

  @override
  String get importAudiusHint =>
      'Только треки с разрешением автора на бесплатное скачивание.';

  @override
  String get importSaveOff =>
      'Пока только сверка. Нажмите для выбора источника.';

  @override
  String importSaveNeeds(String sources) {
    return 'Для найденных песен включите скачивание из $sources.';
  }

  @override
  String get importChooseSources =>
      'Выбрать источники и найти пропущенные песни';

  @override
  String get importLocalOnlyNote =>
      'Списки из личного аккаунта сверяются только с файлами на устройстве. Для поиска в сети импортируйте скриншот или публичный список.';

  @override
  String get importOnlyLibrary => 'Искать только в библиотеке';

  @override
  String get importDownloadSwitch => 'Скачивать песни';

  @override
  String get importDownloadSwitchHint =>
      'С YouTube, автоматически. Только для личного использования.';

  @override
  String get importDownloadSongs => 'Скачать песни';

  @override
  String get importTryAgainSongs => 'Повторить для несохранённых песен';

  @override
  String importDownloading(int done, String title) {
    return 'Сохранено: $done. Сейчас: $title';
  }

  @override
  String importDownloaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песен сохранено в библиотеке',
      few: '$count песни сохранены в библиотеке',
      one: '$count песня сохранена в библиотеке',
      zero: 'Нечего сохранять',
    );
    return '$_temp0';
  }

  @override
  String importDownloadFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Не удалось сохранить $count песен.',
      few: 'Не удалось сохранить $count песни.',
      one: 'Не удалось сохранить $count песню.',
    );
    return '$_temp0';
  }

  @override
  String get togetherFindOnYoutube => 'Найти недостающие песни на YouTube';

  @override
  String get togetherOr => 'или';

  @override
  String importRetryIn(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Сам попробует снова через $minutes минут.',
      few: 'Сам попробует снова через $minutes минуты.',
      one: 'Сам попробует снова через $minutes минуту.',
    );
    return '$_temp0';
  }

  @override
  String get youtubeBlocksThisSong =>
      'YouTube не даёт сохранить эту песню, и другие загрузки тоже не сохраняются.';

  @override
  String get windowMinimize => 'Свернуть';

  @override
  String get windowMaximize => 'Развернуть';

  @override
  String get windowRestore => 'Свернуть в окно';

  @override
  String get ytdlpCheckFailed =>
      'Скачанный yt-dlp не совпал с официальной контрольной суммой, Prism не стал его использовать.';

  @override
  String ytdlpBlockedByAntivirus(String folder) {
    return 'Антивирус заблокировал yt-dlp, через который Prism сохраняет песни. Добавьте эту папку в исключения и попробуйте снова: $folder';
  }

  @override
  String get ytdlpCertificateRefused =>
      'Защищённое соединение с YouTube отклонено. Если антивирус проверяет HTTPS, разрешите Prism и yt-dlp и попробуйте снова.';

  @override
  String get bgTouch => 'Касание';

  @override
  String get tapsAlsoSendAWaveMusic =>
      'Касания тоже запускают волну. Для реакции на музыку каждая песня анализируется один раз, при первом запуске.';

  @override
  String get touchAndTapTheScreen => 'Касайтесь экрана';

  @override
  String get bgStylesSubtitle =>
      'Живые или спокойные, от обложки до звёздного неба. Могут реагировать на музыку';

  @override
  String dupSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'У $count песни есть копии.',
      many: 'У $count песен есть копии.',
      few: 'У $count песен есть копии.',
      one: 'У $count песни есть копии.',
    );
    return '$_temp0 Лучшая копия каждой отмечена: нажмите на другую, чтобы оставить её.';
  }

  @override
  String dupCleanUp(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Убрать $count лишней копии',
      many: 'Убрать $count лишних копий',
      few: 'Убрать $count лишние копии',
      one: 'Убрать $count лишнюю копию',
    );
    return '$_temp0';
  }

  @override
  String get dupMoveNote =>
      'Плейлисты, лайки и прослушивания переходят к копии, которую вы оставляете. Лишние уходят из Prism и больше не сканируются.';

  @override
  String get dupDeleteFiles => 'Ещё и удалить лишние файлы';

  @override
  String get dupDeleteFilesWindows =>
      'Они попадут в Корзину, их можно будет вернуть.';

  @override
  String get dupDeleteFilesAndroid =>
      'Удалить можно только песни, которые сохранил сам Prism. Остальные файлы останутся на телефоне, Prism просто перестанет их показывать.';

  @override
  String dupCleanedUp(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Убрано $count лишней копии',
      many: 'Убрано $count лишних копий',
      few: 'Убраны $count лишние копии',
      one: 'Убрана $count лишняя копия',
    );
    return '$_temp0';
  }

  @override
  String dupFilesKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count файла остались на телефоне',
      many: '$count файлов остались на телефоне',
      few: '$count файла остались на телефоне',
      one: '$count файл остался на телефоне',
    );
    return '$_temp0';
  }

  @override
  String dupInLibrary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дубликата',
      many: '$count дубликатов',
      few: '$count дубликата',
      one: '$count дубликат',
    );
    return '$_temp0';
  }

  @override
  String get dupKept => 'Оставлена';

  @override
  String get dupKeepThis => 'Оставить эту копию';

  @override
  String dupCleanUpAsk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Убрать $count лишней копии?',
      many: 'Убрать $count лишних копий?',
      few: 'Убрать $count лишние копии?',
      one: 'Убрать $count лишнюю копию?',
    );
    return '$_temp0';
  }

  @override
  String get tourWelcomeTitle => 'Добро пожаловать в Prism';

  @override
  String get tourWelcomeBody =>
      'Слушайте свою музыку офлайн без рекламы и регистрации. При поиске текстов в сети Prism передаёт сервису сведения о песне. Подробнее в разделе «Настройки → Приватность».\n\nКороткий обзор поможет начать.';

  @override
  String get tourMusicTitle => 'Добавьте музыку';

  @override
  String get tourMusicBody =>
      'Покажите Prism папки с песнями. Он сам найдёт каждую песню, с обложками, альбомами и исполнителями, и будет замечать новые файлы.\n\nДругие папки можно добавить позже: Настройки, Медиатека.';

  @override
  String get tourUseMusicFolder => 'Взять папку «Музыка»';

  @override
  String get tourChooseFolder => 'Выбрать папку';

  @override
  String tourFolderAdded(String folder) {
    return 'Добавлено: $folder. Песни уже ищутся.';
  }

  @override
  String get tourPlayerTitle => 'Плеер';

  @override
  String get tourPlayerBodyDesktop =>
      'Двойной щелчок по песне включает её. Внизу: пуск, следующая, перемешивание, повтор и громкость (громкость запоминается).\n\nСправа: что играет дальше и текст песни. Щелчок по обложке открывает большой вид. Правый щелчок по полосе перемотки меняет её вид. Медиаклавиши и значок в трее тоже работают.';

  @override
  String get tourPlayerBodyPhone =>
      'Нажмите на песню, чтобы включить её. Нажмите на маленький плеер внизу, чтобы открыть большой: текст, очередь, скорость, эквалайзер и другое.\n\nУправление есть на экране блокировки и в уведомлении.';

  @override
  String get tourPlaylistsTitle => 'Плейлисты и импорт';

  @override
  String get tourPlaylistsBody =>
      'Создавайте плейлисты на странице «Плейлисты» или через меню песни.\n\nЕсть плейлисты в Spotify, YouTube, Deezer или Apple Music? Вставьте ссылку в «Плейлисты», «Импорт»: Prism найдёт песни в медиатеке и в сети.';

  @override
  String get tourYoursTitle => 'Под себя';

  @override
  String get tourYoursBodyDesktop =>
      'В настройках: темы и цвета, живые фоны, эквалайзер, выравнивание громкости, статус в Discord и другое. «Слушать вместе» даёт друзьям слышать одну песню одновременно.\n\nПри закрытии окна Prism остаётся в трее. Тур можно открыть снова в Настройках.';

  @override
  String get tourYoursBodyPhone =>
      'В настройках: темы и цвета, живые фоны, эквалайзер, выравнивание громкости и другое. «Слушать вместе» даёт друзьям слышать одну песню одновременно.\n\nТур можно открыть снова в Настройках.';

  @override
  String get tourSkip => 'Пропустить';

  @override
  String get tourBack => 'Назад';

  @override
  String get tourNext => 'Далее';

  @override
  String get tourDone => 'Начать слушать';

  @override
  String get tourShowAgain => 'Приветственный тур';

  @override
  String get tourShowAgainHint => 'Короткое знакомство с первого запуска';

  @override
  String get importSavedFileBroken =>
      'Файл неполный или не читается. Prism удалил повреждённую копию.';

  @override
  String serviceUnreachableInternetWorks(String service) {
    return 'Интернет есть, но $service отсюда недоступен. Возможно, он заблокирован или замедлен в этой сети; обычно помогает VPN. Локальные песни играют.';
  }

  @override
  String get updateNow => 'Обновить';

  @override
  String get updateLater => 'Позже';

  @override
  String get updateDownloadApk => 'Скачать обновление';

  @override
  String get updateWindowsHint =>
      'Prism скачает обновление, установит его поверх этой версии и сам откроется снова. Музыка, плейлисты и настройки останутся. Ничего удалять не нужно.';

  @override
  String get updateAndroidHint =>
      'Браузер скачает новую версию. Откройте файл и нажмите «Обновить»: музыка, плейлисты и настройки останутся.';

  @override
  String updateDownloading(String percent) {
    return 'Скачивается обновление… $percent %';
  }

  @override
  String get updateInstalling =>
      'Устанавливается. Prism закроется и через мгновение сам откроется снова.';

  @override
  String get updateBroken =>
      'Загрузка пришла повреждённой, поэтому ничего не установлено. Попробуйте ещё раз.';

  @override
  String updatedTo(String version) {
    return 'Prism обновлён до версии $version';
  }

  @override
  String get highPriorityTitle => 'Плавно, даже когда ПК загружен';

  @override
  String get highPrioritySubtitle =>
      'Prism получает чуть больше процессорного времени, чем обычные программы, поэтому музыка и анимации не заикаются, когда игры или браузер нагружают ПК.';

  @override
  String togetherInviteText(String code) {
    return 'Слушай со мной в Prism! Открой Prism → «Слушать вместе» и введи код $code';
  }

  @override
  String togetherChangedBy(String name) {
    return 'Музыку меняет $name';
  }

  @override
  String togetherOnlyHostControls(String host) {
    return 'В этой сессии музыкой управляет только $host';
  }

  @override
  String togetherHostCantFind(String host) {
    return 'Этой песни нет у хоста ($host), и найти её онлайн не получилось';
  }

  @override
  String get togetherCopyInvite => 'Скопировать приглашение';

  @override
  String get togetherInviteCopied => 'Скопировано: вставьте в любой чат';

  @override
  String get togetherFriendsControl => 'Друзья могут управлять музыкой';

  @override
  String get togetherFriendsControlHint =>
      'Пауза, пропуск, перемотка и добавление песен — для всех';

  @override
  String get togetherYouCanControl =>
      'Ваши пауза, пропуск и «Играть следующей» меняют музыку у всех.';

  @override
  String get togetherStatusFinding => 'ищет песню';

  @override
  String get togetherStatusMissing => 'нет этой песни';

  @override
  String get togetherJoinTitle => 'Присоединиться к другу';

  @override
  String get togetherHostLabel => 'ведущий';

  @override
  String togetherJoinFromClipboard(String code) {
    return 'В буфере обмена приглашение Prism. Присоединиться к сеансу $code?';
  }

  @override
  String get ok => 'ОК';

  @override
  String hzValue(String value) {
    return '$value Гц';
  }

  @override
  String get eqDb => 'дБ';

  @override
  String get eqRegionSubBass => 'Суббас';

  @override
  String get eqRegionBass => 'Бас';

  @override
  String get eqRegionLowMids => 'Низ. сред.';

  @override
  String get eqRegionMids => 'Середина';

  @override
  String get eqRegionPresence => 'Присутствие';

  @override
  String get eqRegionBrilliance => 'Воздух';

  @override
  String get eqCompare => 'Зажать для сравнения';

  @override
  String get eqCompareHint =>
      'Удерживайте, чтобы услышать песню без эквалайзера';

  @override
  String get eqComparingWithout => 'Без эквалайзера';

  @override
  String get eqCurveHint =>
      'Тяните точку вверх или вниз. Двойное нажатие сбросит усиление.';

  @override
  String eqMayDistort(String db) {
    return 'Пик +$db дБ. Возможны искажения.';
  }

  @override
  String get eqFixVolume => 'Исправить';

  @override
  String get eqSimple => 'Просто';

  @override
  String get eqDetailed => 'Подробно';

  @override
  String get eqPresets => 'Пресеты';

  @override
  String get eqToneBass => 'Бас';

  @override
  String get eqToneMids => 'Середина';

  @override
  String get eqToneTreble => 'Верха';

  @override
  String get eqToneBassHint => 'бочка, басовая линия';

  @override
  String get eqToneMidsHint => 'голос, гитары';

  @override
  String get eqToneTrebleHint => 'тарелки, чёткость';

  @override
  String get eqBassBoostHint => 'больше низа';

  @override
  String get eqPreampHint => 'громкость до эквалайзера';

  @override
  String get eqAuto => 'Авто';

  @override
  String get eqReset => 'Сбросить';

  @override
  String get eqTypeExact => 'Щёлкните, чтобы ввести точное значение';

  @override
  String eqBandRange(String max) {
    return 'От -$max до +$max';
  }

  @override
  String khzValue(String value) {
    return '$value кГц';
  }

  @override
  String get dropMusicHere => 'Отпустите песни, папки или плейлист';

  @override
  String get dropMusicHint =>
      'Песни и папки сразу попадут в медиатеку; файлы плейлистов и ссылки импортируются.';

  @override
  String get dropAdding => 'Добавляем в медиатеку…';

  @override
  String dropAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count песни в медиатеке',
      many: '$count песен в медиатеке',
      few: '$count песни в медиатеке',
      one: '$count песня в медиатеке',
    );
    return '$_temp0';
  }

  @override
  String get dropNothingNew =>
      'Среди перетащенного нет песен, которые Prism умеет играть.';

  @override
  String bgCrashedOff(String name) {
    return 'В прошлый раз Prism закрылся, когда рисовал фон «$name», поэтому снова стоит «Обложка». Графика этого телефона его не тянет.';
  }

  @override
  String get bgAsciiSmoke => 'ASCII-дым';

  @override
  String get bgAsciiSmokeDesc =>
      'ASCII-символы закручиваются в клубы дыма. Басы сгущают дым, а высокие частоты подчёркивают мелкие завихрения.';

  @override
  String get bgAsciiDonut => 'ASCII-пончик';

  @override
  String get bgAsciiDonutDesc =>
      'Вращающееся кольцо из символов. Крутится быстрее на басах и раздувается там, где музыка громче; наклоняется к мыши, клик раскручивает его.';

  @override
  String get bgRidges => 'Звуковой пейзаж';

  @override
  String get bgRidgesDesc =>
      'Линии долины уходят вдаль. Каждый гребень повторяет частоты песни, а курсор поднимает вершину.';

  @override
  String get bgGalaxy => 'Галактика';

  @override
  String get bgGalaxyDesc =>
      'Камера облетает спиральную галактику. Басы подсвечивают ядро, высокие ноты бегут по рукавам.';

  @override
  String get bgNumberOfRidges => 'Количество линий';

  @override
  String get bgLineWidth => 'Толщина линий';

  @override
  String get bgSpectrumNote =>
      'Фон реагирует на весь спектр музыки с устройства. При потоковом воспроизведении он движется сам.';

  @override
  String get bgLyrics => 'Текст песни';

  @override
  String get bgLyricsDesc =>
      'Строки поднимаются вслед за вокалом. Если текста нет, на экране остаётся название песни.';

  @override
  String get bgTextSize => 'Размер текста';

  @override
  String get bgLyricsDemo1 => 'У каждой песни есть слова';

  @override
  String get bgLyricsDemo2 => 'они всплывают, когда их поют';

  @override
  String get bgLyricsDemo3 => 'и танцуют вместе с музыкой';

  @override
  String get bgLyricsDemo4 => 'а потом уплывают в темноту';

  @override
  String get importResumesOnNetworkChange =>
      'Продолжит сам и раньше, как только изменится подключение, например включится VPN.';

  @override
  String get photoButton => 'Фото';

  @override
  String get photoPickTitle => 'Скриншоты или фото плейлиста';

  @override
  String get photoHint =>
      'Или скриншот или фото плейлиста: Prism прочитает в нём названия песен, прямо на телефоне';

  @override
  String get photoHintDrop =>
      'Или скриншот или фото плейлиста (можно перетащить сюда): Prism прочитает в нём названия песен, прямо на этом ПК';

  @override
  String photoReading(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Читаю названия песен на $count картинках…',
      many: 'Читаю названия песен на $count картинках…',
      few: 'Читаю названия песен на $count картинках…',
      one: 'Читаю названия песен на картинке…',
    );
    return '$_temp0';
  }

  @override
  String get photoCantRead =>
      'Prism не смог прочитать эту картинку. Попробуйте скриншот в PNG или JPG.';

  @override
  String get photoNoSongs =>
      'На картинке не нашлось названий песен. Лучше всего подходит скриншот самого списка: названия с исполнителями, не слишком мелко.';

  @override
  String photoListName(String date) {
    return 'С фото, $date';
  }

  @override
  String get matchNotMusic => 'не песня (фильм, разговор или обзор)';

  @override
  String get matchTooLong => 'слишком длинное для этой песни';

  @override
  String get matchTooShort => 'намного короче песни (отрывок или другая песня)';

  @override
  String get matchOtherName => 'другая песня этого исполнителя';

  @override
  String get hotkeyPlayPause => 'Пуск / пауза';

  @override
  String get hotkeyNext => 'Следующая песня';

  @override
  String get hotkeyPrevious => 'Предыдущая песня';

  @override
  String get hotkeyVolumeUp => 'Громче';

  @override
  String get hotkeyVolumeDown => 'Тише';

  @override
  String get hotkeyMute => 'Без звука / со звуком';

  @override
  String get hotkeySeekForward => 'Вперёд на 10 с';

  @override
  String get hotkeySeekBack => 'Назад на 10 с';

  @override
  String get hotkeyLyricsWindow => 'Показать / скрыть плавающий текст';

  @override
  String get hotkeyShowPrism => 'Показать / скрыть Prism';

  @override
  String get keySpace => 'Пробел';

  @override
  String get hotkeysTitle => 'Горячие клавиши';

  @override
  String get hotkeysFooter =>
      'Работают везде, даже когда Prism скрыт или открыта игра. Внутри Prism ещё: пробел включает и ставит на паузу, Ctrl + стрелки переключают песни и меняют громкость.';

  @override
  String get hotkeysEnabled => 'Горячие клавиши';

  @override
  String get hotkeysEnabledSubtitle => 'Управлять музыкой из любого приложения';

  @override
  String get hotkeyTaken =>
      'Эти клавиши уже заняты другим приложением: выберите другие';

  @override
  String get hotkeyNone => 'Нет';

  @override
  String get hotkeysReset => 'Вернуть стандартные клавиши';

  @override
  String get hotkeyPressKeys =>
      'Нажмите нужные клавиши, например Ctrl + Alt + клавиша.';

  @override
  String get hotkeyNeedsModifier =>
      'Добавьте Ctrl, Alt, Shift или Win: одна клавиша перестала бы работать во всех других приложениях.';

  @override
  String get hotkeyClear => 'Без клавиши';

  @override
  String get lyricsWindowTitle => 'Плавающий текст';

  @override
  String get lyricsWindowFooter =>
      'Перетащите окно или его границы. Колесо меняет размер текста, Ctrl + колесо меняет прозрачность. Правый клик открывает меню.';

  @override
  String get lyricsWindowShow => 'Показывать плавающий текст';

  @override
  String get lyricsWindowShowSubtitle => 'Всегда сверху, полупрозрачный';

  @override
  String get lyricsWindowSeeThrough => 'Прозрачность';

  @override
  String get lyricsWindowTextSize => 'Размер текста';

  @override
  String get lyricsWindowLocked => 'Клики проходят сквозь него';

  @override
  String get lyricsWindowLockedSubtitle =>
      'Тогда его нельзя передвинуть: выключите здесь, чтобы передвинуть';

  @override
  String get lyricsWindowLock => 'Закрепить (клики проходят сквозь)';

  @override
  String get lyricsWindowBigger => 'Текст крупнее';

  @override
  String get lyricsWindowSmaller => 'Текст мельче';

  @override
  String get lyricsWindowMoreSeeThrough => 'Прозрачнее';

  @override
  String get lyricsWindowLessSeeThrough => 'Менее прозрачно';

  @override
  String get lyricsWindowButton => 'Плавающий текст';

  @override
  String get errorCopied =>
      'Скопировано. Вставьте это в сообщение разработчику.';

  @override
  String get errorCopyTooltip => 'Скопировать ошибку';

  @override
  String get errorCopyButton => 'Скопировать ошибку';

  @override
  String get errorLog => 'Журнал ошибок';

  @override
  String get errorLogHint =>
      'Ошибки хранятся только на этом устройстве. Скопируйте их или сохраните в текстовый файл и отправьте разработчику. В них могут быть названия песен и файлов.';

  @override
  String get errorCopyAll => 'Скопировать все ошибки';

  @override
  String get errorCopyAllHint => 'Потом вставьте их в сообщение разработчику';

  @override
  String get errorSaveFile => 'Сохранить в текстовый файл';

  @override
  String get errorSaved => 'Сохранено';

  @override
  String get errorPopups => 'Показывать ошибки с кнопкой «Скопировать»';

  @override
  String get errorPopupsHint =>
      'Если что-то сломалось, появится короткое сообщение; «Скопировать» кладёт подробности в буфер обмена';

  @override
  String get errorClear => 'Очистить журнал';

  @override
  String get errorNone => 'Ошибок пока нет';

  @override
  String get errorProblems => 'Проблемы';

  @override
  String get errorLogSubtitleNone => 'Ничего не сломалось';

  @override
  String errorLogSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ошибки, скопируйте их для разработчика',
      many: '$count ошибок, скопируйте их для разработчика',
      few: '$count ошибки, скопируйте их для разработчика',
      one: '$count ошибка, скопируйте её для разработчика',
    );
    return '$_temp0';
  }

  @override
  String get errorSomethingBroke =>
      'Prism записал ошибку в журнал. Если она повторится, можно скопировать отчёт для разработчика.';

  @override
  String get playerCantPlay => 'Эту песню не удалось включить, она пропущена';

  @override
  String get tagsKeptInPrism =>
      'Сохранено в Prism (в такой файл нельзя записать данные песни)';

  @override
  String get tagsFormatKeptInPrism =>
      'В такой файл нельзя записать данные песни. Prism сохранит изменения у себя в медиатеке.';

  @override
  String get lyricsTiming => 'Сдвиг текста, все песни';

  @override
  String get lyricsTimingHint =>
      'Bluetooth-наушники играют чуть позже: сдвиньте текст позже, чтобы совпало. Каждую песню можно сдвинуть и отдельно в панели текста. Нажмите, чтобы сбросить.';

  @override
  String get lyricsTimingExact => 'Без сдвига';

  @override
  String lyricsTimingEarlier(String s) {
    return 'раньше на $s с';
  }

  @override
  String lyricsTimingLater(String s) {
    return 'позже на $s с';
  }

  @override
  String get bgHoliday => 'Праздник';

  @override
  String get bgHolidayDesc =>
      'Снег падает среди заснеженных елей. Гирлянды мерцают в такт музыке, а курсор подхватывает снежинки.';

  @override
  String get bgHalloween => 'Хэллоуин';

  @override
  String get bgHalloweenDesc =>
      'По лунному лесу стелется туман. В тыквах мерцают свечи, а мимо луны изредка пролетают летучие мыши.';

  @override
  String get volumeStyleLine => 'Линия';

  @override
  String get volumeStylePill => 'Толстая полоса';

  @override
  String get volumeStyleBars => 'Столбики';

  @override
  String get volumeControl => 'Регулятор громкости';

  @override
  String get volumeControlHint =>
      'Также можно нажать правой кнопкой на громкость в нижней панели';

  @override
  String get volumePerSong => 'Запоминать громкость каждой песни';

  @override
  String get volumePerSongHint =>
      'Песня начинается с громкости, которую вы ставили, пока она играла. У остальных громкость не меняется';
}
