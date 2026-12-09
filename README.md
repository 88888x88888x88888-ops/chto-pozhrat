# Что пожрать? (Family Menu, Recipes, KBJU & Shopping)

Семейное кроссплатформенное приложение (**Windows Desktop + Android**) — удобная **оболочка для вашей семейной книги рецептов**, планирования меню на недели вперёд и праздники, расчёта **КБЖУ / похудения** и умного списка покупок **«Чё купила?»**.

> **Русский** | **[English ↓](#english)**

---

## Русский

| Windows Desktop | Android |
| :---: | :---: |
| <img src="assets/screenshot-main-ru.png" alt="Что пожрать? — Windows Desktop (RU)" width="560" /> | <img src="assets/screenshot-android-ru.png" alt="Что пожрать? — Android (RU)" width="220" /> |

### Основные возможности (v1.5.0)

- **Что нового в v1.5.0:**
  - **Обмен книгами рецептов с фото по коду (`BOOK-XXXX`), по ссылке и через общий Каталог:** публикация книг в облако Cloudflare Workers + D1 с автоматической выдачей короткого номера `BOOK-XXXX`, витриной `/book/BOOK-XXXX` для постов в Threads, загрузкой по ссылкам **Яндекс.Диска / Google Диска / GitHub / HTTPS** (`.chtobook.json`, `.docx`, `.txt`) и встроенной вкладкой **«Каталог книг»** с поиском.
  - **Мгновенная событийная синхронизация покупок («Чё купила?»):** при открытии вкладки покупок выполняется однократная автосинхронизация, а каждая отметка рассылается семье мгновенным WebSocket-сигналом через `FamilySignalHub` без постоянного 4-секундного опроса.
  - **Исправление ввода и смены кода семьи (v1.4.1):** кнопки очистки и вставки, корректное обновление кода без возврата старого значения.
  - **Живой общий список покупок (`live`) и быстрая облачная синхронизация:** автообновление списка каждые 4 секунды пока открыт экран покупок, отметка кто купил позицию (`✓ имя`), создание или вход в семью по 6-значному коду без лишних настроек.
  - **Точечный пересчёт порций по дням:** настройка гостей на любой конкретный день недели (например, только на четверг) без пересчёта всей недели и экспорт праздничного меню в покупки без дублей.
  - **Импорт семейных книг из Word (`.docx`) / `.txt` / `.md`:** встроенный парсер с фото из `word/media/` и предпросмотром рецептов перед добавлением.
  - **Семейные заметки, ресайз карточки и палитра темы:** заметки прямо в карточке и редакторе рецепта, изменение размера карточки рецепта мышкой на десктопе и настройка цвета темы по HSV-палитре на устройстве.
  - **Быстрый запуск и защита от дублей на Android:** `singleTask`, фоновый парсинг JSON, оптимизация памяти изображений.

1. **Оболочка для вашей книги рецептов (а не навязанный сборник):**
   - Мы раздаём лёгкую оболочку-конструктор (внутри только **5 стартовых примеров**, чтобы сразу потрогать интерфейс) — каждая семья собирает собственную книгу рецептов под свои вкусы и привычки.
   - **Где брать рецепты:** рецепты легко находить в **Threads** и других открытых источниках — добавлять вручную в конструкторе, вставлять текстом с фото из буфера обмена или загружать напрямую из веток Threads.
   - **Обмен книгами рецептов:** готовыми подборками и книгами (`.chtobook.json` с фото или компактным кодом `CHTOBOOK1:`) можно делиться и обмениваться с другими семьями в **Threads** — в [специальной ветке про нашу книгу рецептов](https://www.threads.com/share/EOHjN1z5F).
   - Встроенный справочник **190+ продуктов** с готовыми КБЖУ на 100 г, средним весом (`1 шт / 1 ст.л. / 1 стакан`) и русскими синонимами.
2. **Настоящий Frosted Translucent Glass UI (Windows 10/11 + Android):**
   - Нативное акриловое размытие рабочего стола (`DWMWA_SYSTEMBACKDROP_TYPE` / Acrylic), безрамочное окно с интегрированной шапкой и высоким контрастом текста.
3. **Семейные хотелки, план на несколько недель и 🎉 «Праздничный стол»:**
   - Члены семьи голосуют **«Хочу 👍»** со своих телефонов (по завершении недели отметки «Хочу» автоматически снимаются), а постоянные фавориты можно закреплять меткой **«❤️ Любимое блюдо»**; можно планировать меню на несколько недель вперёд (с переключением недель и копированием на следующую) или нажать **«🎲 Удиви меня»** / **«Автоподбор недели»**.
   - **Режим «Праздничный стол»:** учёт гостей (взрослые + дети) и **аллергий**, распределение задач на **3 дня** (`За 2 дня / За 1 день / В день X ≤ 2 ч`), делегирование шагов (`Мама / Папа / Дети`) и кнопка **«💸 Сделать на 30% дешевле»** с умными заменами продуктов.
4. **Умный список покупок «Чё купила?»**:
   - Собирает ингредиенты из выбранной недели или праздничного плана, пересчитывает порции, переводит граммы в кг, скрывает запасы и группирует товары по отделам магазина.
5. **КБЖУ и похудение для каждого члена семьи**:
   - Расчёт дневной нормы по формуле **Миффлина — Сан-Жеора**, советчик порции в граммах и график динамики веса.
6. **Свободный донат на доверии («✨ Семейный Плюс»)**:
   - Первые **50 рецептов** в семейной книге бесплатны навсегда, без рекламы и подписок. Свободный донат на любую сумму через **ЮMoney** (или бесплатно «с улыбкой», если сейчас непростой период) открывает на всех устройствах семьи экономию до 30%, импорт текстовых рецептов с фото, импорт из веток Threads и книгу более 50 рецептов без ограничений.
7. **Синхронизация устройств (`Windows + Android`)**:
   - **☁️ Через интернет (Облако) — работает «из коробки»:** встроенный облачный сервер на Cloudflare Workers + D1 синхронизирует рецепты, меню, голоса и покупки через 4G и Wi‑Fi по единому **Коду семьи** (`XXXX-XXXX-XXXX`), без настройки роутера или своего сервера.
   - **Домашний Wi‑Fi Hub:** любое устройство семьи (телефон или ПК) поднимает локальный HTTP-сервер (`:18550`) с защитой по Коду семьи; остальные устройства синхронизируются по домашнему Wi‑Fi или точке доступа.
   - **Свой сервер (`sync-server/`):** для автономного хостинга — шаблоны для **Docker / Synology NAS** и **Cloudflare Workers + D1**.

![Что пожрать? — Меню недели (RU)](assets/screenshot-menu-ru.png)

### Быстрая сборка

```powershell
flutter test
flutter build windows --release
flutter build apk --release
```

### Поддержать разработку и обратная связь

Утилита бесплатна и с открытым исходным кодом. Если она оказалась полезной и экономит вам время, вы можете поддержать выход новых бесплатных утилит для Windows и Android:

- Поставьте звезду (`★ Star`) этому репозиторию — это сильно помогает другим пользователям найти утилиту.
- Донат / Поддержка автора (ЮMoney): [Поддержать разработку](https://yoomoney.ru/fundraise/1LP6PQKIMJN.261125)
- Загляните в наш общий каталог релизов: [88888x88888x88888-ops/apps-catalog](https://github.com/88888x88888x88888-ops/apps-catalog) ([Веб-витрина](https://88888x88888x88888-ops.github.io/apps-catalog/))
- Нашли баг или есть идея для новой функции? Создайте [Issue](https://github.com/88888x88888x88888-ops/chto-pozhrat/issues).

---

## English

| Windows Desktop | Android |
| :---: | :---: |
| <img src="assets/screenshot-main-en.png" alt="What's to Eat? — Windows Desktop (EN)" width="560" /> | <img src="assets/screenshot-android-en.png" alt="What's to Eat? — Android (EN)" width="220" /> |

**Что пожрать?** (*"What's to Eat?"*) is a cross-platform (**Windows Desktop + Android**) **shell for your personal family cookbook**, multi-week & **3-day Holiday Feast planner** with guest allergen filtering and **30% budget swaps**, **KBJU / weight-loss tracker**, and an aisle-grouped shopping checklist, styled in **Frosted Translucent Glass (`RU | EN`)**.

### Key Features (v1.5.0)

- **New in v1.5.0:**
  - **Cloud cookbook sharing (`BOOK-XXXX`), URL import & public Catalog:** publish cookbooks with deduplicated photos to Cloudflare Workers + D1 for a short `BOOK-XXXX` code and `/book/BOOK-XXXX` Threads preview card, import from **Yandex Disk / Google Drive / GitHub / HTTPS** links (`.chtobook.json`, `.docx`, `.txt`), or browse the built-in **Community Catalog**.
  - **Event-driven shopping list sync:** syncs once on opening the Shopping tab, then pushes checkbox toggles across all family devices immediately via WebSocket (`FamilySignalHub`) without constant 4-second full polling.
  - **Smooth family code editing & switching (v1.4.1):** fixed old family code snap-back when clearing the input field, added clear & clipboard paste buttons, and eliminated stale-state overwrite when joining a new family.
  - **Live shared shopping list & simpler cloud family sync:** 4-second live polling while viewing the Shopping tab, member attribution (`✓ name`), and instant 6-character family code creation/join.
  - **Day-targeted guest scaling:** Adjust servings for individual weekdays (e.g., Thursday guests only) without overwriting the rest of the week, plus duplicate-free Holiday Feast shopping export.
  - **Word (`.docx`) / `.txt` / `.md` cookbook import:** Offline importer supporting embedded `word/media/` photos and selective recipe preview.
  - **Family notes, desktop resizable recipe dialog & theme picker:** Inline notes in recipe details/editor, mouse edge/corner dialog resizing on desktop, and device-local HSV theme color customization.
  - **Android startup & memory hardening:** `singleTask` duplicate-process guard, background JSON decoding, and bounded image cache width.

- **Cookbook Shell — Built Around Your Family's Own Recipes:** Instead of forcing a pre-packaged static cookbook, the app ships as a lightweight shell with **5 starter examples**. Find recipes in **Threads** and other open sources (add via builder, text+photo paste, or Threads thread import) and **exchange full cookbooks (`.chtobook.json` packs with photos or compact `CHTOBOOK1:` codes) in our [dedicated Threads thread](https://www.threads.com/share/EOHjN1z5F)**.
- **190+ Product Nutrition Catalog:** Built-in Russian/English nutrition database with common unit weights and automatic KBJU calculation per serving and per 100g.
- **Family Voting, Multi-Week Planner & Holiday Feast Mode:** Vote *"Want 👍"* on dishes (weekly votes automatically clear once the week ends) while permanently marking staples as **❤️ Favorite dish**, plan multiple weeks ahead, use *"Surprise me"* auto-fill, or split holiday prep across `-2 / -1 / Day 0` with member delegation and cheaper ingredient swaps.
- **Aisle-Grouped Shopping List:** Aggregates ingredients across chosen weeks/days or holiday menus, converts units, hides pantry staples, and supports manual items.
- **Pay-What-You-Want Trust Unlock (`Family Plus`):** First 50 recipes are free forever with zero ads or subscriptions. Supporting with any amount (or unlocking with a smile) enables 30% budget swaps, text+photo import, Threads import, and unlimited recipes across all family devices via zero-config Cloud Sync (Cloudflare Workers + D1), Home Wi‑Fi Hub, or self-hosted Docker/NAS sync.

### Support & Feedback

- Give this repository a `★ Star` to help others discover the utility.
- Support development (YooMoney): [Donate](https://yoomoney.ru/fundraise/1LP6PQKIMJN.261125)
- Explore our catalog of other free releases: [88888x88888x88888-ops/apps-catalog](https://github.com/88888x88888x88888-ops/apps-catalog)
- Found a bug or have a feature idea? Open an [Issue](https://github.com/88888x88888x88888-ops/chto-pozhrat/issues).
