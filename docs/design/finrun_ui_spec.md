# «ФинБег» — UI-спека: стиль «настольная игра 90-х»

Эталон: `finrun_ui_90s.html` (открывается в браузере, экраны 390×844).
Превью: `01_country.png`, `02_board.png`, `03_event.png`, `04_results.png`, `00_all_screens.png`.
Шрифты: `fonts/` — Russo One, Underdog, Rubik Mono One, Rubik (все с кириллицей, OFL).

## 1. Токены (перенос в `lib/ui/theme.dart`)

| Токен | HEX | Где |
|---|---|---|
| paper | `#F2E2BE` | фон экрана |
| paper2 | `#E7D2A6` | карточки, панели |
| paper3 | `#DCC48F` | неактивное, дорожки прогресса |
| ink | `#1A140C` | обводка 3 px, тени, текст |
| red | `#D7263D` (тёмный `#A81B30`) | событие, главная кнопка |
| navy | `#1F4E8C` (тёмный `#143561`) | рынок |
| gold | `#F0B429` (тёмный `#C98A0B`) | получка, деньги |
| teal | `#1E8E7E` (тёмный `#12665B`) | сделки, активы |
| pink | `#D9557E` (тёмный `#A83660`) | траты |
| green | `#3B8C3B` | доход, плюс |
| purple | `#6C3FA6` | навыки |

## 2. Типографика

| Роль | Шрифт | Размер (390×844) | Начертание |
|---|---|---|---|
| Логотип | Russo One | 24 (на доске 17) | letter-spacing 1, тень 2.5 px ink |
| Заголовок экрана | Russo One | 15–22 | letter-spacing 1.2–2 |
| Кнопка | Russo One | 18–19 | letter-spacing 1.6–2 |
| Деньги / счётчики | Rubik Mono One | 10–13 (итог 38) | — |
| Текст карточки | Underdog | 14 | line-height 1.35 |
| Подписи, метки | Rubik | 7–10 | weight 700–900 |

## 3. Правила стиля

- Всё с обводкой `3 px solid #1A140C` (мелкие элементы — 2.5 px).
- Тень жёсткая, без размытия: `Offset(5, 5)`, цвет `ink` с 90 % alpha; у мелких плиток — 2–3 px.
- Скругления: плитки 6–8, карточки 10–16, кнопки 12, «стакан» — без скруглений.
- Нажатие кнопки: сдвиг вниз на 4 px и уменьшение нижней тени с 6 px до 2 px.
- Фон — бумага + штриховка `repeating-linear-gradient(0deg, rgba(120,90,40,.045) 0 1px, transparent 1px 3px)`.
- Центр доски — «солнце» из `repeating-conic-gradient` (`#FBE3A0` / `#F3CE72`, шаг 9°).
- Иконки — только глифы/`CustomPaint`, эмодзи-шрифт не подключаем (нет в Android-сборке по умолчанию).

## 4. Сетка экрана (390×844)

| Блок | Высота |
|---|---|
| статус-бар (рисует система, в макете — заглушка) | 26 |
| топбар: лого + пилюли «месяц», «деньги» | 39 |
| 4 плитки показателей | 43 |
| полоса цели «Свобода %» | 34 |
| доска 6×6 (клетка 56×58, зазор 4, отступ 10) | 376 |
| журнал (2 строки) | 41 |
| 4 плитки активов | 38 |
| тикер рынка | 28 |
| кнопка «Бросить кубик» | 71 |
| нижняя навигация | 45 |

## 5. Доска

- Сетка 6×6, периметр = 20 клеток, центр (2/2…6/6) — «солнце», кубик, токен.
- Нумерация по часовой от левого верхнего угла; «Получка» на клетках 0 и 10.
- Раскладка типов: 2 получки, 5 сделок, 6 событий, 4 траты, 3 рынка.
- Токен игрока — круг 26 px, `red`, буква имени, `z-index` поверх клетки.

## 6. Перенос во Flutter

```dart
// theme.dart
class Ink {
  static const c = Color(0xFF1A140C);
  static const paper = Color(0xFFF2E2BE);
  static const paper2 = Color(0xFFE7D2A6);
  static const red = Color(0xFFD7263D);
  static const gold = Color(0xFFF0B429);
  static const teal = Color(0xFF1E8E7E);
  static const navy = Color(0xFF1F4E8C);
  static const pink = Color(0xFFD9557E);
}
const hardShadow = [BoxShadow(color: Color(0xE61A140C), offset: Offset(5,5), blurRadius: 0)];
const boxBorder = Border.fromBorderSide(BorderSide(color: Ink.c, width: 3));
```

- `HardButton` — `AnimatedContainer` с `BoxShadow` внизу и сдвигом на 4 px при `onTapDown`.
- `BoardCell` — `Container` с `BoxDecoration(border, borderRadius, boxShadow)`; центр — `Transform.rotate` кубика.
- Шрифты кладём в `assets/fonts/` и подключаем в `pubspec.yaml` (все 4 — с кириллицей).

## 7. Что стоит проверить на устройстве

- Контраст `paper` / `ink` — 13:1, ок.
- Тени без размытия дешёвы в отрисовке — можно не кэшировать.
- Клетка 56×58 dp: на 360 dp ширины сжимается до ~52 — текст 6 pt остаётся читаемым,
  но лучше заложить `LayoutBuilder` и масштабировать подпись вместе с клеткой.
