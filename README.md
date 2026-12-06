# Что пожрать? (Family Menu, Recipes, KBJU & Shopping)

Семейное кроссплатформенное приложение (**Windows Desktop + Android**) для книги рецептов, недельного планирования меню, расчёта **КБЖУ / похудения** и умного списка покупок **«Чё купила?»**.

> **Русский** | **[English ↓](#english)**

---

## Русский

### Основные возможности

1. **Книга семейных рецептов + быстрый ввод без рутины**:
   - Встроенный справочник **140+ продуктов** с готовыми КБЖУ на 100 г, средним весом (`1 шт / 1 ст.л. / 1 стакан`) и русскими синонимами.
   - **Конструктор за 30 секунд:** быстрые чипы частых продуктов, автодополнение и живой расчёт КБЖУ на всё блюдо, 100 г и 1 порцию.
   - **Умная вставка (Smart Paste):** вставьте скопированный текст или ветку с рецептом — парсер сам определит название, время, порции, граммовки (`300 г`, `1.5 ст.л.`, `полстакана`, `2 шт`), сопоставит с базой продуктов и посчитает КБЖУ.
2. **Семейные хотелки и план мамы (`Пн–Вс`)**:
   - Члены семьи ставят отметку **«Хочу на неделе 👍»** понравившимся рецептам прямо со своих телефонов.
   - Мама видит топ желаний всей семьи, может в 1 клик нажать **«Автоподбор недели»** или вручную распределить блюда по дням (`Завтрак / Обед / Ужин / Перекус`).
3. **Умный список покупок «Чё купила?»**:
   - Собирает ингредиенты на выбранные дни недели (3 дня, вся неделя и др.), пересчитывает порции, переводит граммы в кг, скрывает «домашние запасы» (соль/перец/вода) и группирует товары по отделам магазина.
4. **КБЖУ и похудение для каждого члена семьи**:
   - Индивидуальный расчёт нормы калорий и БЖУ по формуле **Миффлина — Сан-Жеора** (дефицит / поддержание / набор), советчик точной порции в граммах и график динамики веса.
5. **Синхронизация между устройствами (`Windows + Android`)**:
   - **Домашний Wi‑Fi Hub:** Windows‑приложение поднимает встроенный HTTP-сервер (`:18550`) с защитой по 6-значному **Коду семьи** — телефоны синхронизируются с ПК по локальному Wi‑Fi без облака.
   - **Внешний сервер (`sync-server/`):** для синхронизации вне дома (например, прямо в магазине по 4G) — готовый лёгкий сервер для **Docker / Synology NAS** и **Cloudflare Workers + KV**.

### Быстрая сборка

```powershell
flutter test
flutter build windows --release
flutter build apk --release
```

---

## English

**Что пожрать?** (*"What's to eat?"*) is a cross-platform (**Windows Desktop + Android**) family app combining a shared recipe cookbook, weekly menu voting & planner, **KBJU / weight-loss tracker**, and an aisle-grouped shopping checklist, styled in **Frosted Translucent Glass (`RU | EN`)**.

### Key Features

- **140+ Russian Product Nutrition Catalog & Smart Paste Parser**: paste recipe text/threads to auto-extract ingredients, quantities, cooking steps, and compute calories/protein/fat/carbs per serving and per 100g.
- **Family Voting & Weekly Planner**: family members vote for dishes they want this week; the planner auto-fills or arranges Mon–Sun × 4 daily meals with live daily macro totals.
- **Aisle-Grouped Shopping List**: aggregates ingredients across chosen days, converts units, hides pantry staples, and supports manual items.
- **Multi-Device Sync (`LWW` merge)**: built-in Windows LAN HTTP server (`:18550`) over home Wi‑Fi plus standalone `sync-server/` templates for Docker/Synology NAS and Cloudflare Workers.
