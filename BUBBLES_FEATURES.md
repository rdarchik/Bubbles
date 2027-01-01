# Bubbles — что сделано

Неофициальный клиент Telegram на исходниках Telegram-iOS, в стиле iOS 26 «Сообщений» (Liquid Glass).
Ветка `bubbles/redesign`. Обновлено 30 декабря 2026.

## Бренд
- Название Bubbles, своя иконка (зелёная, пузырь с самолётиком; тёмный вариант).
- Убрано слово «Telegram» из приветственных экранов, системных запросов, пунктов настроек; нет альтернативных иконок.
- Нет предложений Premium: подарки в поле ввода и меню вложений, Premium-пункты в настройках скрыты.

## Список чатов
- Большой заголовок слева, как в «Сообщениях»; под ним имя папки (с premium-эмодзи).
- Кнопка «Изменить» — полным словом (в русском переводе Telegram «Изм.»).
- Закреплённые чаты — сетка 3×N из больших аватарок с именами (один или два — по центру, как в «Сообщениях»); поверх — превью непрочитанного или «печатает…»; так и в папках, со своими закрепами; порядок меняется в «Изменить». Серой подложки у закреплённых нет.
- Непрочитанное — синяя точка слева от аватарки вместо счётчика.
- Строки: аватар 48, шеврон после даты; свайпы по строке как в «Сообщениях».
- Кнопка-фильтр справа сверху: «Новое сообщение», «Новая история», выбор папки.
- Папки переключаются свайпом от края экрана или из меню.
- Удержание поля поиска внизу превращает его в папки (если их больше одной): можно вести пальцем и отпустить на нужной или отпустить сразу и нажать; касание мимо возвращает поиск. Обычный тап по-прежнему открывает поиск. Выключается в Bubbles → Список чатов → «Папки в поиске».
- Настройки ▸ Bubbles ▸ «Как в Telegram» возвращает жесты Telegram: папки — свайпом по середине списка, действия чата — от края;
  в чате влево — ответ, вправо — назад, время сообщений — от правого края.
- Истории открываются только при потягивании списка вниз.
- Поиск — поле внизу над клавиатурой. Второе поле над списком скрыто (Настройки ▸ Bubbles ▸ Поиск над списком).
- Моя карточка над чатами (Настройки ▸ Bubbles): ваш профиль над чатами, как в Контактах. Появляется, если потянуть список вниз, и прячется, когда его прокручивают; нажатие открывает профиль. По умолчанию выключено.
- Группы с темами открываются целым экраном, а не полосой поверх списка чатов.

## Нижняя панель
- Тонкая панель только из иконок в стиле iPhone Duo, 28 pt от краёв.
- Удержание: панель раздувается и показывает подписи, линза идёт за пальцем; долгое удержание — меню вкладки.
- В Чатах: широкая «Поиск» + круглая кнопка, раскрывающая вкладки.

## Чат
- Аватар собеседника над плашкой с именем (с шевроном), зелёная точка в правом нижнем углу, когда он в сети; кнопка поиска справа.
- Статус («в сети», «был(а)…») скрыт: удержание имени или аватарки раздувает плашку и показывает его, как подписи в нижней панели
  (Настройки ▸ Bubbles ▸ Всегда показывать статус).
- Значки GCONNECT у имён, как в Ghostgram: список чатов, шапка чата, имя над сообщением, контакты, профиль; нажатие поясняет значок.
  Список — с badges.gconnect.cc, с проверкой подписи (`BubblesNickBadge`; Настройки ▸ Bubbles ▸ Значки у имён).
- Свои пузыри — синий градиент, чужие — серые; углы 17,5 (пузырь в одну строку — ровный полукруг), однотонный фон.
- Свайп вправо по сообщению — ответ, влево — время у всех сообщений.
- «Доставлено» / «Прочитано» под последним своим сообщением, «Изменено» под изменённым.
- Реакции — тапбэки iMessage на углу пузыря, стикера и кружка (шесть основных, остальные по раскрытию; удержание показывает всех).
  Новая реакция — короткий «прыжок» тапбэка вместо большой анимации Telegram.
- Свой порядок реакций: Настройки ▸ Bubbles ▸ Реакции (перетаскивание, добавление, удаление, сброс; идея из Ghostgram).
- Ветки ответов как в «Сообщениях»: оригинал над ответом, отдельный экран ветки (с превью фото/видео и именами).
- Индикатор «печатает» пузырём внизу чата, пружинистая прокрутка.
- Звуки отправки, получения и реакций — системные из «Сообщений» (Настройки ▸ Bubbles ▸ Звуки как в Сообщениях).
- Тапбек поверх обоев матовый, как пузыри.
- Системные сообщения, «Непрочитанные сообщения» и «Обсуждение началось» — просто текст без плашки, как в «Сообщениях»: на фото белый с тенью, на однотонном фоне серый.
- Дата в ленте тоже просто текст; плашка у неё появляется, только когда она висит сверху поверх сообщений при прокрутке.
- В группах имя отправителя стоит над пузырём, как в «Сообщениях», своим цветом; пузырь не растягивается под длинное имя. Имя держится у пузыря и с реакцией: тапбек встаёт справа от имени, даже если имя длиннее пузыря. У фото и альбомов имя тоже сверху, верхние углы скруглены. На фото-обоях цвет имени и тень подстраиваются под место под ним: тёмное имя на тёмном бледнеет, на светлом светится. Выключается в Bubbles → «Имена над пузырями».
- Тапбеки как в iMessage: без обводки, одна реакция — кружок, твоя — цветом твоих пузырей, чужая — серая. Чуть заходят на угол пузыря, отступ над сообщением меньше.
- Хвостик пузыря по контуру «Сообщений» iOS 27: висит под нижним углом и не выходит за край пузыря; самый короткий пузырь — 42 pt.
- Удержание чата в списке: в окошке только переписка с последнего сообщения, без шапки, закрепа и стрелки вниз, как в «Сообщениях».
- У кнопки «назад» в чате нет счётчика непрочитанных.
- При записи кружка клавиатура убирается, чтобы под кружком помещалась полоска зума.
- «Снимок»: исходящие снова в пузырях (им нужны обои под ними), в личке над сообщениями подписано, кто написал (выключается «Показывать имена» прямо в «Снимке»).
- «Снимок» есть в меню сообщения (долгий тап). Его нет в секретных чатах и там, где запрещено копирование; кнопка снимка в режиме выбора в секретных чатах тоже скрыта.
- Ответ с тапбеком: цитата стоит над тапбеком во всю ширину, а не сжимается рядом с ним под ним.
- «Печатает»: слева от трёх точек иконка того, что человек делает: стикер, микрофон (голосовое), камера (кружок), фото (медиа), документ (файл).
- Ветка ответов («N ответов ›») открывается над обычной панелью ввода (+, поле, голосовое) с ответом на последнее сообщение ветки, без кнопки «Ответить»; клавиатура только по тапу в поле.
- Текст в ветке ответов — с форматированием (жирный, курсив, код, зачёркнутый, ссылки) и premium-эмодзи; спойлеры остаются скрытыми.
- Превью ссылки как в iMessage: карточка цвета пузыря (синяя у своих, серая у собеседника), картинка от края до края, под ней заголовок страницы и серый домен; без цветной полоски, названия сайта и описания. Если сообщение — одна ссылка, текст ссылки не показывается, только карточка. Ссылки с кнопкой (каналы, боты, приложения) и стикерпаки остаются телеграмными.
- Голосовые — строка как в «Сообщениях»: значок, волна, длительность.

- «N ответов ›» всегда под сообщением, у фото и видео тоже, как в «Сообщениях».
- Справа от чужого фото, видео или альбома — кнопка «сохранить в галерею» (Настройки ▸ Bubbles ▸ Кнопка сохранения у фото). Её нет там, где запрещено копирование, и в секретных чатах.
- Удержание аватарки в группе открывает превью самого профиля (цвета, летающие подарки, имя, карточки) с меню под ним, без ряда кнопок: в превью они не нажимаются (`BubblesPeerPreview.swift`).
- Всплывающие плашки («Фото сохранено», «Скопировано», отмена удаления) — из стекла, во всём приложении. Стекло тёмное в обеих темах: текст на нём белый.

## Поле ввода
- «+» слева; меню вложений из стекла вырастает из кнопки (Камера, Галерея, Стикеры, Файл, Геопозиция, Контакт, Опрос, Ещё): иконки, сетка строк, прокрутка и анимация как в «Сообщениях».
- Микрофон внутри поля, кнопка отправки — синяя стрелка.
- Запись голосового: стеклянная плашка вместо поля; удержание — запись, нажатие — голос/видео; после блокировки — живая расшифровка Telegram по центру над плашкой.
- «Отправить с эффектом» — список эффектов как в «Сообщениях».
- Панель ответа в стиле «Сообщений».

## Профиль и настройки
- Профиль v2 и Настройки v2 включены по умолчанию; переход из чата в профиль с анимацией аватарки.
- В профиле — строка «ID · DC n», нажатие копирует ID.
- Архив перенесён в Настройки.
- Настройки начинаются с большого заголовка и карточки аккаунта, как в iOS; у вкладки «Звонки» тоже большой заголовок.
- Если потянуть Настройки вниз, вместо карточки открывается шапка профиля с большим фото и летающими подарками; при прокрутке вверх возвращается карточка. Шапка всегда: Настройки ▸ Bubbles ▸ Большое фото в Настройках (по умолчанию выключено).
- Раздел Настройки ▸ Bubbles (с 1.13): логотип, название и версия, поиск по настройкам, ссылки и вкладки — Приватность,
  Сообщения, Медиа и голосовые, Оформление, Список чатов, Уведомления (и Зима до 10 января). В них:
  - вкладки Контакты, Звонки, Новости; вкладки папок;
  - свайп в камеру историй, ползунок зума кружков, превью камеры в меню вложений;
  - «Микрофон телефона»: запись голосовых и кружков не с наушников;
  - «Открывать ссылки в» (выбор браузера);
  - скрытые чаты (после Face ID), «Заблокировать сейчас», автоблокировка «Сразу»;
  - ссылки разработчиков; благодарности (Ghostgram).

## Приватность и защита
- Скрыть свой номер телефона.
- Блокировка отдельных чатов Face ID / Touch ID / паролем; скрытие чатов из списка.

## Без Premium
- Расшифровка голосовых на устройстве (и автоматически).
- Перевод сообщений на устройстве.
- Ускорение загрузки и выгрузки файлов.

## Медиа
- Видео YouTube можно свернуть в плавающий плеер.

## Скрыто до лучших времён
- Полноэкранные эффекты iMessage (конфетти, сердечки, фейерверк, шарики) — код готов,
  включается флагом `BubblesScreenEffects.isEnabled` в
  `submodules/TelegramUI/Components/Chat/ChatMessageItemView/Sources/BubblesScreenEffects.swift`.

## Не сделано
- Вылет при потягивании главного экрана вниз (жалоба из Bubbles Chat) — не воспроизведён, отложен.
- Код-пароль в переподписанной копии без App Group: исправлено в коде, на такой копии не проверено.
- Экспорт чата (HTML/JSON) — отложен.
- Расширения (уведомления, виджеты, «Поделиться») в IPA не входят: для них нужны отдельные профили подписи.
- Профиль подписи для iPhone 16 Pro действует до 11 декабря 2026 — потом пересобрать.
- Text without a plate (swiped-in time, Read/Delivered, N Replies, dates) takes its colour from the wallpaper right under it; names above bubbles and service messages get a denser halo over light parts.
- Reply threads open over the message menu's dim and blur.
- Settings ▸ Bubbles ▸ Checkmarks in Chat List: off leaves only the time beside the last message.
- Version 1.10.
- A recorded voice message waits as in Messages: a cross to discard, a round Play, grey bars and "+ 0:10", which records more onto it; the trim handles stay on the bars, and the capsule is as tall as the recording pill (66 pt, Messages' height); the chat rises above it as soon as a recording is locked.
- Hold the app icon: up to three chats, then New Message, as Messages does with people. Picked in Settings ▸ Bubbles ▸ Home Screen Contacts, the frequent contacts otherwise; locked and hidden chats never show. Symbols rather than photos: iOS drops pictures from other apps' quick actions.
- The input bar widens as the keyboard opens and narrows as it closes, the formatting bar under it in step. With nothing selected its styles go to what is typed next, the button lit (`BubblesTypingStyle`).
- Snapshot: the theme is picked in a Liquid Glass menu; Day and Night show Bubbles' own blue and grey bubbles; without a background only the messages are drawn; one time per message, in a column of its own beside its bubble.
- Swiping the chat for the times: they end at the screen's edge, clear of wide incoming bubbles, each centred on its bubble.
- Files as in Messages: a white page with a folded corner, the kind's glyph and the extension on it (a picture previews itself), a bold name of up to two lines, "Video · 1.4 MB", and a round button at the right: download, progress, then save (pictures and videos to Photos, the rest through the system's Files sheet). No save button where the chat forbids copying.
- Calls as in Messages: a large camera or phone, "Video Call" and how it went under it; a tap anywhere calls back.
- Who is typing in a group: the person's avatar beside the typing bubble, or up to three in a translucent circle. Debug builds: `BUBBLES_FAKE_TYPING=1 BUBBLES_FAKE_TYPING_PEERS=1|2|3`.
- Polls as in Messages: the question in its own bubble, every option a capsule as long as its votes, the voted one orange (in a quiz green, a wrong pick red), the voters' faces at its end; a secret poll shows percents. A poll with a description, a picture or a forward header keeps the shared bubble, with the capsules inside it. A tap votes at once and another tap takes the vote back (except in quizzes and polls that forbid it). One's own poll follows Messages closer: taller capsules in semibold, translucent over a photo, an empty circle on the options one did not pick, and a small "Add Choice ›" under them that opens into the field.
- Winter (20 December to 10 January by the device's date, every year; `BubblesWinter`): Settings ▸ Bubbles ▸ Winter, everything off by default. Snow in Chats falls behind the messages and settles in drifts on the bubbles and the input field (`BubblesSnow`; a finger brushes a drift off, a fast scroll or a shake drops the snow, a tilt slants the snowfall; none in Low Power Mode or with Reduce Motion). Snowy App Icon is a second icon (`BubblesWinter.icon`), changed back on the first launch after the season. Four winter gradients come first in Set a Color. Debug builds: `BUBBLES_WINTER=0|1`.
- The "+" menu lists only what the chat takes: Poll, Location and Contact are left out where they cannot be sent. Its Stickers icon is Messages' peeling sticker.
- The save button beside received photos is a dark 34 pt disc 12 pt from the picture, as in Messages; a tapback keeps a gap to the message above it.
- A group booster's badge stands after a name above the bubble. The blur behind the message menu starts at 30 %.
- Drawing in the "+" menu: a white page with the system drawing tools (PencilKit), undo and redo; the arrow sends the page as a photo, with the reply being written (`BubblesDrawing`).
- Image Playground and Genmoji in the "+" menu, only with Apple Intelligence on (`BubblesImagePlayground`): a picture (iOS 18.1) opens in the send preview, a Genmoji (iOS 27) goes as a sticker.
- "+" menu order: hold an item and drag it; saved for all chats (`BubblesAttachMenuOrder`).
- Apps in the "+" menu: inline bots with pill icons at the bottom of the list (Images, GIF, YouTube, Wikipedia, Classical), dragged like the other items. Tapping one puts "@bot " into the field, and what was typed becomes the query. Left out in secret chats and where a group forbids inline bots. Settings ▸ Bubbles ▸ Apps in + Menu adds one by username, removes and reorders (`BubblesInlineApps`).
- Unread pinned groups as in Messages: the people whose messages are unread, up to the last three, sit on the avatar's edge (one or two when only so many wrote; reading the chat starts over), the author of the shown message large, with the bubble coming out of them (`bubblesUnreadAuthors`). The avatars have a shadow and a thin light rim, and float, each at its own pace; at a next message its author hops and the bubble springs out of them. Still with Reduce Motion. The unread dot of a pin stands before its name. A Face ID locked pin shows no message.
- The typing bubble in the chat list and on pins carries the same icons as in the chat (voice, round video, media, file, sticker), keeps its colour apart from the theme's background, and hides the folder's name under it.
- The letters a reply quotes are filled with a moving run of black, grey and white, the rest of the text dimmed (`bubblesApplyQuoteGradient`): in the reply thread opened from that reply, for as long as it is open, and in the chat when it goes to them (2.8 s instead of 1.5). Still colours with Reduce Motion.
- The menu over selected text (Copy, Quote, Search…) and the app's other small menus look as the system's of iOS 26 and 27: a glass capsule without an arrow; the chevron opens the actions into a list with icons (`ContextMenuNode`).
