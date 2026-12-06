# Что пожрать? (Family Menu, Recipes, KBJU & Shopping)

Семейное кроссплатформенное приложение (**Windows Desktop + Android**) для книги рецептов, недельного и праздничного планирования меню, расчёта **КБЖУ / похудения** и умного списка покупок **«Чё купила?»**.

> **Русский** | **[English ↓](#english)**

---

## Русский

### Основные возможности (v1.2.0)

1. **Настоящий Frosted Translucent Glass UI (Windows 10/11 + Android):**
   - Нативное акриловое размытие рабочего стола (`DWMWA_SYSTEMBACKDROP_TYPE` / Acrylic), безрамочное окно с интегрированной шапкой и высоким контрастом текста.

1. **Книга семейных рецептов (42 блюда) + «💡 Секреты шефа» (15 лайфхаков)**:
   - Встроенный справочник **170+ продуктов** с готовыми КБЖУ на 100 г, средним весом (`1 шт / 1 ст.л. / 1 стакан`) и русскими синонимами.
   - **4 режима организации книги** (переключаются в Настройках и на экране «Рецепты»): **Гибрид**, **По курсам**, **По белку** (`Курица / Индейка / Говядина / Рыба / Творог / Овощи`) и **По сценарию** (`Быстро ≤15 мин`, `ПП`, `Праздник`, `Впрок`).
   - **Конструктор + Умная вставка (Smart Paste):** вставьте скопированный текст или ветку с рецептом — парсер определит название, граммовки и посчитает КБЖУ.
   - **Раздел «Кулинарные секреты»:** рулет без трещин, картофель с хрустящей корочкой, «псевдо су-вид» для грудки, бордовый борщ и заготовки в морозилке.
2. **Семейные хотелки и план мамы (`Пн–Вс`) + 🎉 «Праздничный стол»**:
   - Члены семьи голосуют **«Хочу 👍»** со своих телефонов; мама раскладывает неделю или жмёт **«Автоподбор недели»**.
   - **Режим «Праздничный стол»:** учёт гостей (взрослые + дети) и **аллергий**, распределение задач на **3 дня** (`За 2 дня / За 1 день / В день X ≤ 2 ч`), делегирование шагов (`Мама / Папа / Дети`) и кнопка **«💸 Сделать на 30% дешевле»** с умными заменами продуктов.
3. **Умный список покупок «Чё купила?»**:
   - Собирает ингредиенты из недельного или праздничного плана, пересчитывает порции, переводит граммы в кг, скрывает запасы и группирует товары по отделам магазина.
4. **КБЖУ и похудение для каждого члена семьи**:
   - Расчёт дневной нормы по формуле **Миффлина — Сан-Жеора**, советчик порции в граммах и график динамики веса.
5. **Свободный донат на доверии («✨ Семейный Плюс»)**:
   - Базовая часть бесплатна навсегда, без рекламы и подписок. Полную коллекцию можно открыть свободным донатом через **ЮMoney** — или бесплатно с улыбкой, если сейчас непростой период.
6. **Синхронизация устройств (`Windows + Android`)**:
   - **Домашний Wi‑Fi Hub:** ПК поднимает локальный HTTP-сервер (`:18550`) с защитой по **Коду семьи**; телефоны синхронизируются автоматически (в том числе статус «Семейный Плюс» и праздничный план).
   - **Внешний сервер (`sync-server/`):** для синхронизации вне дома — шаблоны для **Docker / Synology NAS** и **Cloudflare Workers + KV**.

### Быстрая сборка

```powershell
flutter test
flutter build windows --release
flutter build apk --release
```

---

## English

**Что пожрать?** (*"What's to Eat?"*) is a cross-platform (**Windows Desktop + Android**) family app combining a shared recipe cookbook (**42 recipes + 15 chef secrets**), **4 cookbook layouts** (`Hybrid`, `By Course`, `By Protein`, `By Scenario`), weekly menu voting & **3-day Holiday Feast planner** with guest allergen filtering and **30% budget swaps**, **KBJU / weight-loss tracker**, and an aisle-grouped shopping checklist, styled in **Frosted Translucent Glass (`RU | EN`)**.

### Key Features

- **170+ Product Nutrition Catalog & Smart Paste Parser**: paste recipe text/threads to auto-extract ingredients, quantities, cooking steps, and compute calories/protein/fat/carbs per serving and per 100g.
- **Family Voting, Weekly Planner & Holiday Feast Mode**: arrange Mon–Sun × 4 daily meals or split holiday prep across `-2 / -1 / Day 0` with member delegation and smart cheaper ingredient swaps.
- **Aisle-Grouped Shopping List**: aggregates ingredients across chosen days or holiday menus, converts units, hides pantry staples, and supports manual items.
- **Pay-What-You-Want Trust Unlock (`Family Plus`)**: free core forever, zero ads/subscriptions, synced across all family devices via local LWW HTTP/Cloudflare sync.
