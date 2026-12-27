# Передача проекта «ФинБег» (v0.9, 27.12.2026)

Игра про финансовую грамотность на Flutter (Web + Android): 12 стран, 24 месяца, 2 действия в месяц,
2 режима — классика (по умолчанию) и «Расширенные финансы» (флаг на экране персонажа).

**Состояние:** v0.9 — реализованы все 9 этапов системного дизайна §13 (ТЗ:
`docs/design/finbeg_system_design_1798283458.docx`). `flutter analyze` — 0, `flutter test` — 138/138,
`node ../tools/gen-balance.mjs --check` — OK (220 констант). Публичная веб-версия:
https://landlos1.github.io/finrun/ (этот репозиторий, ветка `main`: в корне статика Pages, рядом
исходники `app/`, `data/`, `docs/`, `tools/`).

## Карта кода

- `app/lib/game/engine.dart` — движок: состояние партии, поле 28 клеток, получка/месяц, кредит
  (аннуитет, DTI/PTI ≤ 40%), навыки и проверки, сделки preview→confirm, события (веса, кулдаун,
  лимит негативных подряд), отчёт-мост капитала.
- `app/lib/game/events.dart` — колода: 63 карточки (18 ядровых §4 + национальные + ситуативные),
  веса из `events.cardWeights`.
- `app/lib/ui/` — экраны: `home_screen.dart`, `character_screen.dart` (режимы, тумблеры, стартовые
  навыки), `game_screen.dart` (доска 8×8, карточки, вкладки Рынок/Навыки/Дневник), `dialogs.dart`
  (кредит, акции, золото, бизнес, авто), `credit_panel.dart` (встроенный кредит в окне покупки),
  `report_tab.dart` (expanded), `result_view.dart`, `theme.dart`.
- `data/balance.json` — **единственный источник чисел** (220 констант + реестр единиц `units.map`).
  После правок: `node tools/gen-balance.mjs` (из корня) → обновляет `app/lib/data/balance_data.dart`
  и `docs/balance.js`; проверка: `node tools/gen-balance.mjs --check` (вызывается и в тестах).
- `data/dependencies.csv` — реестр зависимостей D01–D120 (6 полей без запятых внутри; тест проверяет).
- `docs/03_prototype.md` — история обновлений 1–14; `docs/events.md` — каталог 63 карточек
  (генерируется: `cd app && dart run tool/dump_events.dart`); `docs/dependencies_v3.md`,
  `docs/design/` (ТЗ и макеты), `docs/screenshots/` (56 скриншотов).
- `release/` — архивы исходников v0.9 и для ревью, `archive/` — v0.5–v0.8. APK локально
  `release/finrun-1.0.0-release.apk` (47,6 МБ, в репозиторий не входит).
- `tools/` — генераторы, аналитика ВБ, `serve.mjs`, `phone.ps1`, `steps/` (CDP-скрипты проверки UI).

## Проверка

```powershell
cd app
flutter pub get
flutter analyze
flutter test          # 138 тестов, ~10 c
node ../tools/gen-balance.mjs --check
flutter run -d chrome # или flutter build web --release --no-wasm-dry-run
flutter build apk --release
```

- `events_test.dart` — все варианты всех доступных карточек × 12 стран × 2 режима × (богатое
  состояние / без денег) + инварианты `balance.json` и `gen-balance --check`.
- `v09_board_cards_test.dart` — поле 28 клеток, «Отдых», 18 карточек §4, веса ядра, анимация/пропуск,
  тумблер на экране персонажа.
- `monte_carlo_test.dart` — 100 000 розыгрышей на сложность; `simulation_test.dart` — партии.

## Правила, которые нельзя ломать

- Классика (`expanded=false`) — по умолчанию; механики v3 включаются только флагом «Расширенные
  финансы» (`expanded=true`).
- Транзакции: preview → confirm → apply once. Повторное подтверждение (`confirmTrade`) и устаревшее
  предложение возвращают `false` без списаний; `purchaseWithLoan` — 2 действия, откат при ошибке.
- Деньги: `cash` не уходит в минус (нехватка уходит в долг / неоплаченные счета); мошенники
  списывают только наличные и вклад (`loseToScam`); разовые доходы — через `creditOneOff` (после
  налогов, не входят в пассив и цель свободы).
- Числа не хардкодить в карточках — только `balance.json` (`cards`, `events`, `car`, …) + `gen-balance`.
- Новая карточка: id + вес в `events.cardWeights` (иначе упадёт тест покрытия), новые константы — с
  единицей в `units.map`, затем `node tools/gen-balance.mjs`, затем тест.
- Поле: `boardSize = 28`, кольцо по периметру 8×8; углы 0/7/14/21 — «Получка».

## Что проверено и что осталось

- Проверено: веб-версия в Chrome (390×844), APK v0.9 на Samsung SM-A515F (Android 13): поле 28
  клеток, тумблер «Пропускать анимацию хода», быстрый ход. В RuStore не публиковалось.
- Обязательные этапы §13 закончены — v0.9 является финальным релизом по ТЗ.
- Возможные направления следующей итерации (не начато, согласовать с заказчиком): сохранение
  партии, публикация в RuStore, расширение каталога событий/стран, локализация, звук, больше
  сценариев обучения.
