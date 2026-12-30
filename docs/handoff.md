# Передача проекта «ФинБег» (v1.0, 27.12.2026)

Игра про финансовую грамотность на Flutter (Web + Android): 12 стран, 24 месяца — мягкий рубеж
(можно играть дальше), 3 действия в месяц, 2 режима — классика (по умолчанию) и «Расширенные
финансы» (флаг на экране персонажа).

**Состояние:** v1.0 — ребаланс 12 стран, открытый горизонт, единое правило свободы (3 стабильных
месяца), цель «выжить» для КНДР, экономический цикл, сделки (венчур, продажа бизнеса, франшиза,
флип, ипотека 80% LTV, рефинансирование), 16 новых карточек (всего 79), иконка-иллюстрация,
release-подпись, материалы RuStore. `flutter analyze` — 0, `flutter test` — 188/188,
`node tools/gen-balance.mjs --check` — OK (244 константы). Публичная веб-версия:
https://landlos1.github.io/finrun/ (репозиторий `github.com/landlos1/finrun`, ветка `main`:
в корне статика Pages рядом с исходниками `app/`, `data/`, `docs/`, `tools/`, `release/`).

## Карта кода

- `app/lib/game/engine.dart` — движок: состояние партии, поле 28 клеток, получка/месяц (классика
  и expanded), кредит (аннуитет, DTI/PTI ≤ 40%), навыки и проверки, сделки preview→confirm,
  события (веса, кулдаун, лимит негативных подряд), отчёт-мост капитала; v1.0: `openEnded`,
  `isTimeUp`, `finishTime`/`finishVoluntary`, `freedomMonth`, `stableMonths` в обоих режимах,
  `survivalGoal`, `cyclePhase`/`cycle*Mult`/`cycleBuyFactor`/`_tickCycle`, `buyBusinessDeal`,
  `bestBusinessIndex`, `raiseVenture`, `sellBusiness`, `startFlip`/`_tickFlip`, `mortgageRateDelta`,
  `effectiveMortgageRate`, `BusinessAsset.investorStake`.
- `app/lib/game/events.dart` — колода: 79 карточек (18 ядровых §4 + национальные + ситуативные +
  16 v1.0: `g_rate_hike`, `g_market_crash`, `g_housing_bubble`, `g_dividend_cut`, `g_expropriation`,
  `g_key_employee`, `g_lawsuit`, `g_inheritance`, `g_tax_refund`, `g_wedding`, `g_mortgage_reset`,
  `g_buy_existing_biz`, `g_franchise_offer`, `g_venture_round`, `g_ipo`, `g_flip`), веса из
  `events.cardWeights`.
- `app/lib/game/ai.dart` — нейрособытия (эксперимент, DeepSeek): промпт для генерации карточки
  «по ходу игры», `parseAiCard` (валидация + клампы: cash ±1.5 оклада, salary ±12%, stress ±12,
  skill ±1, debt/gold ±1, expense 0–60% × 1–6 мес; трата сверх наличных → `consumerDebt`),
  `buildAiEvent` (интерпретатор эффектов), `AiEvents.prefetch` (пул ≤4, таймаут 15 с, `http: ^1.2.2`).
  Ключ: `--dart-define=FINRUN_AI_KEY` (`kAiKeyFromBuild`) или поле на экране персонажа; **ключ не
  коммитить**. Любая ошибка сети → игра продолжается на обычной колоде.
- `app/lib/ui/` — экраны: `home_screen.dart` (версия `v1.0`), `character_screen.dart`,
  `game_screen.dart` (доска 8×8, тикер с фазой цикла, медаль «МЕСЯЦ N», баннер 24-го месяца
  «ПОДВЕСТИ ИТОГИ / ИГРАТЬ ДАЛЬШЕ», «ЗАВЕРШИТЬ ПАРТИЮ» в «Дневнике» с подтверждением, 3 действия),
  `dialogs.dart`, `credit_panel.dart`, `report_tab.dart`, `result_view.dart` (финалы «ЦЕЛЬ — ВЫЖИТЬ»,
  «ФИНАНСОВАЯ СВОБОДА», «БАНКРОТСТВО», «ВЫХОД ПО РЕШЕНИЮ ИГРОКА», «24 МЕСЯЦА ПОЗАДИ»),
  `demo_result_screen.dart` (`?demo=result`), `theme.dart`.
- `data/balance.json` — **единственный источник чисел** (244 константы + реестр единиц `units.map`,
  238 записей; `meta.version = 1.0`). После правок: `node tools/gen-balance.mjs` (из корня) →
  обновляет `app/lib/data/balance_data.dart` и `docs/balance.js`; проверка:
  `node tools/gen-balance.mjs --check` (вызывается и в тестах).
- `data/countries_game.json` — 12 стран (ребаланс v1.0), `tools/gen-countries-dart.mjs` →
  `app/lib/data/countries_data.dart`.
- `data/dependencies.csv` — реестр зависимостей D01–D140 (ровно 6 полей, без запятых внутри; тест
  проверяет).
- `docs/03_prototype.md` — история обновлений 1–16; `docs/qa_v1.0.md` — отчёт QA-аудита v1.0
  (дефекты логики/учёта, баланс по странам, недочёты UI, план починки); `docs/events.md` — каталог 79 карточек
  (генерируется: `cd app && dart run tool/dump_events.dart`, нужен git в PATH или mingit);
  `docs/dependencies_v3.md` — раздел «Версия 1.0»; `docs/privacy_policy.html` — политика
  конфиденциальности (она же `privacy.html` на Pages); `docs/design/` — ТЗ, макеты, иконка
  (`icon_pixel_64.png`, `icon_master.png`, `icon_512.png`, `icon_bg.png`, `icon_fg.png`);
  `docs/screenshots/` — 70 скриншотов (последние 63–70 — v1.0).
- `tools/icon_gen.py` — раскладка иконки из исходника `docs/design/icon_source.jpg` (2000×2000,
  пиксель-арт иллюстрация: бизнесмен в костюме с красным галстуком бежит за монетой «100»):
  `docs/design/icon_master.png` (1024), `icon_512.png`, `icon_master.ico`, `icon_bg/icon_fg.png`,
  `release/ru_store/icon_512.png`, `app/web/icons/*`, `favicon.png`, Android `mipmap-*` (legacy +
  adaptive foreground/background) и `mipmap-anydpi-v26/ic_launcher.xml`. Запуск:
  `python -X utf8 tools/icon_gen.py`. Adaptive: иллюстрация 68×68 в слое 108×108, фон — edge-padding.
- `release/` — `finrun-1.0.0-release.apk`, `finrun-src-v1.0.zip` (исходники), `archive/` — архивы
  v0.5–v0.9; `release/ru_store/` — `finrun-1.0.0.apk`, `finrun-1.0.0.aab`, `icon_512.png`,
  `screenshots/01…08` (1080×1920), `listing.md`, `README.md` (пошаговая инструкция и чек-лист),
  `privacy_policy.html`. APK/AAB в репозиторий GitHub не входят.
- `tools/` — `gen-balance.mjs`, `gen-countries-dart.mjs`, `icon_gen.py`, аналитика ВБ, `serve.mjs`,
  `phone.ps1`, `steps/` (CDP-скрипты проверки UI; v1.0 — `93_v10_ui.js`, `94_v10_rustore.js`,
  нейрособытия — `97_ai_events.js`).

## Ключ подписи и сборка

- Release-keystore: `D:\dev\finrun_keys\finrun-release.jks` (PKCS12, RSA 4096, alias `finrun`),
  пароли — `D:\dev\finrun_keys\CREDENTIALS.txt`. Папка **вне репозитория**, сделать резервную копию!
- `app/android/key.properties` (в `.gitignore`, не коммитить и не копировать в `deploy_web`) указывает
  на этот keystore; `app/android/app/build.gradle.kts` читает его, а без файла собирает на debug-ключе.
- Сертификат: `CN=FinBeg, OU=FinRun, O=FinRun, L=Moscow, ST=Moscow, C=RU`, SHA-256
  `31:38:A3:7D:5B:41:45:2E:16:6E:28:CA:2E:E7:4B:51:A3:D6:FD:F5:17:A7:E7:D6:F9:4B:06:03:E3:79:57:FF`.
- Сборка: `flutter build apk --release` (46,1 МБ) и `flutter build appbundle --release` (46,2 МБ).
  package `ru.finrun.finrun`, versionName `1.0.0`, versionCode `1`, minSdk 24, targetSdk 36.
  AndroidManifest: label «ФинБег», `roundIcon`, adaptive icon; splash — бумага `#F2E2BE`.

## Проверка

```powershell
. D:\dev\env.ps1
cd D:\dev\finrun\app
flutter pub get
flutter analyze
flutter test          # 188 тестов, ~12 c
node ../tools/gen-balance.mjs --check
flutter build web --release --no-wasm-dry-run
flutter build apk --release
```

- `v10_test.dart` (16 тестов): константы v1.0, открытый горизонт и добровольный финал, свобода и
  сброс стабильных месяцев, КНДР, цикл, продажа бизнеса, венчур, франшиза, флип, ипотека и
  рефинансирование, 16 карточек и их эффекты.
- `events_test.dart` — все варианты всех доступных карточек × 12 стран × 2 режима × (богатое
  состояние / без денег) + инварианты `balance.json`, `gen-balance --check`, реестр D48–D138.
- `qa_stress_test.dart` (25) — QA-аудит: фаззинг 240 партий (0 нарушений инвариантов), репро дефектов
  P0-1…P2-8 (сделки без гвардий и без стоимости действия, `flipValue` вне капитала, свобода без учёта
  платежей, `stableMonths` ≠ покрытые месяцы, interest-only ипотека, `investorStake` вне капитала,
  агрегат аренды у `market_rental`, `startFlip` без `realEstate`), балансовые таблицы «умная политика»
  и «три стратегии», 5 виджет-тестов UI (баннер рубежа, молчаливый отказ при 0 действиях, КНДР,
  вкладка «Отчёт», мгновенная победа внутри действия).
- `ai_events_test.dart` (9) — нейрособытия: парсинг и клампы `parseAiCard` (в т.ч. битые карточки),
  эффекты на партии (долг вместо минуса), ветка `drawEvent` через пул ИИ, инварианты 12 стран ×
  2 режима, виджет-тест бейджа «СОБЫТИЕ · ИИ». Живой прогон к DeepSeek:
  `dart run tool/ai_live.dart 2` (ключ из env `FINRUN_AI_KEY`) — 10 карточек, 0 нарушений.
- `v09_board_cards_test.dart`, `monte_carlo_test.dart` (100 000 розыгрышей на сложность, 79 карточек),
  `simulation_test.dart` (партии: в серии 96 партий наивной политики банкротств 1%, средний балл 26.0;
  в бизнес-симуляции 72 партии — 61 quit, 9 freedom, 2 bankrupt_overdue).
- UI v1.0 проверен через CDP (`tools/steps/93_v10_ui.js`, `94_v10_rustore.js`): главная `v1.0`,
  3 действия, тикер «ЦИКЛ РОСТ 1/20», «Дневник» → «ЗАВЕРШИТЬ ПАРТИЮ» (2 нажатия) → «ВЫХОД ПО РЕШЕНИЮ
  ИГРОКА» / «ПАРТИЯ ЗАВЕРШЕНА ВАМИ НА N-М МЕСЯЦЕ», демо-финал `?demo=result` («ФИНАНСОВАЯ СВОБОДА»,
  «СВОБОДА НА 19-М МЕСЯЦЕ»).
- APK проверен `apksigner verify` (v2, сертификат совпадает) и установлен на Samsung SM-A515F
  (Android 13): главная `v1.0` с новыми цифрами ребаланса, экран персонажа, доска с тикером
  «ЦИКЛ РОСТ 1/20» и «3 ДЕЙСТВИЯ В ЗАПАСЕ» (скриншоты `docs/screenshots/71–73_phone_v10_*.png`).
  Старая debug-подпись v0.9 заменена чистой установкой release-APK.

## Правила, которые нельзя ломать

- Классика (`expanded=false`) — по умолчанию; механики v3 включаются только флагом «Расширенные
  финансы» (`expanded=true`).
- Транзакции: preview → confirm → apply once. Повторное подтверждение (`confirmTrade`) и устаревшее
  предложение возвращают `false` без списаний; `purchaseWithLoan` — 2 действия, откат при ошибке.
- Деньги: `cash` не уходит в минус (нехватка уходит в долг / неоплаченные счета); мошенники
  списывают только наличные и вклад (`loseToScam`); разовые доходы — через `creditOneOff` (после
  налогов, не входят в пассив и цель свободы).
- Числа не хардкодить в карточках — только `balance.json` (`cards`, `events`, `car`, `cycle`, `deals`…)
  + `gen-balance`. Новая карточка: id + вес в `events.cardWeights` (иначе упадёт тест покрытия),
  новые константы — с единицей в `units.map`, затем `node tools/gen-balance.mjs`, затем тест.
- Поле: `boardSize = 28`, кольцо по периметру 8×8; углы 0/7/14/21 — «Получка».
- Свобода (обычные страны): `covered && stableMonths >= balance.baseFreedomStableMonths (3)`;
  КНДР (`survival_goal`): `gold >= monthlyExpenses × survivalPillowMonths (3)` и `totalDebt < 1` →
  `finishReason = 'survival'`. Не заменять на старую формулу. По `docs/qa_v1.0.md` планируется замена
  `stableMonths` на `coveredMonths` и учёт платежей в `covered` — до починки тесты `БАГ-03`/`БАГ-09`
  фиксируют текущее (некорректное) поведение и упадут при правке — это сигнал обновить ожидания.
- Открытый горизонт: `isTimeUp` в открытом горизонте всегда `false`; `finishTime()` только с 24-го
  месяца (`quit` в открытом горизонте, `time` в спринте `openEnded = 0`); `finishVoluntary()` → `quit`.
- Цикл: `phase = (month ~/ cycle.phaseMonths) % 4` (0 Рост → 1 Пик → 2 Спад → 3 Дно); на старте
  (месяц 0) фаза «Рост» → `cycleBusinessMult = 1.2`, `cycleStockReturnMult = 1.4` — учитывать в тестах.
- Секреты: keystore, пароли, `key.properties` — только вне git (`D:\dev\finrun_keys`,
  `app/android/key.properties` в .gitignore). При синхронизации `deploy_web` исключать `*.apk`, `*.aab`,
  `*.jks`, `key.properties`.
- Иконка: исходник `docs/design/icon_source.jpg`; раскладка только через `python -X utf8 tools/icon_gen.py`
  (LANCZOS; adaptive-слои 68/108 + edge-padding), затем пересобирать web/APK (иконки лежат в `app/web` и
  `android/.../res`).

## RuStore: что сделано и что осталось

- Подготовлено: подписанные APK и AAB, иконка 512×512, 8 скриншотов 1080×1920, `listing.md`
  (название, описания, «Что нового?», FAQ, разрешения), политика конфиденциальности, инструкция и
  чек-лист `release/ru_store/README.md`. Политика опубликована:
  https://landlos1.github.io/finrun/privacy.html.
- **Важно (правила RuStore 2026):** бета-версию можно загрузить только после публикации основной
  версии на 100% аудитории (раздел «Тестирование → Бета-тестирование» — открытый тест по ссылке);
  для закрытого теста до релиза используется «Альфа-тестирование» (список VK ID). Порядок действий —
  в `release/ru_store/README.md`, раздел 4.
- Сделано 27.12.2026: приложение создано в RuStore Консоли (id `2063816071`, разработчик `Dyshi`),
  версия 1.0.0(1) загружена и отправлена на модерацию («Ожидает модерацию», автопубликация на 100%
  после одобрения; проверка до 7 дней, иногда до 2 недель).
- Осталось после одобрения: добавить ссылку на политику конфиденциальности в «Страницу приложения»
  (редактор карточки появляется после первой публикации); при желании — загрузить бету
  (versionCode 2: `version: 1.0.0+2` в `app/pubspec.yaml` → `flutter build apk --release` →
  «Тестирование → Бета-тестирование → Загрузить») и нажать «Начать тестирование».
- «Дыши» (`D:\dev\dyshi`) — без изменений: ждёт модерацию RuStore и ссылку на счёт ЮKassa.

## Идеи следующей итерации (не начато, согласовать с заказчиком)

Сохранение партии, звук, локализация (en), достижения, ежедневные челленджи, таблица рекордов,
новые страны/события, обучение-туториал с первой партией.
