# Format sceny JSON (do wklejenia w prompt systemowy modelu)

Gdy wyjaśnienie wymaga rysunku lub animacji, zwróć **wyłącznie jeden obiekt JSON** (bez komentarzy,
bez dodatkowego tekstu) w poniższym formacie.

## Płótno
- `width`, `height` – rozmiar w jednostkach (domyślnie 400×300). Początek (0,0) w lewym górnym rogu,
  oś Y rośnie **w dół**. Wszystkie elementy muszą mieścić się w płótnie.
- `background` – kolor tła, domyślnie `#FFFFFF`.
- `elements` – lista elementów rysowanych w kolejności (późniejsze na wierzchu).
- `animation` – opcjonalne; jeśli go nie ma, to zwykły obrazek.

Kolory: `#RRGGBB` albo nazwy (`red, green, blue, orange, yellow, purple, pink, teal, brown, gray, black, white`).
`"none"` = brak.

## Elementy (`type`)
Każdy element może mieć `id` (wymagane, jeśli ma być animowany).

| type | pola |
|---|---|
| `line` | `x1,y1,x2,y2`, `stroke`, `strokeWidth`, `dashed`, `arrow` |
| `rect` | `x,y,w,h`, `radius`, `fill`, `stroke`, `strokeWidth` |
| `circle` | `cx,cy,r`, `fill`, `stroke`, `strokeWidth` |
| `ellipse` | `cx,cy,rx,ry`, `fill`, `stroke` |
| `polygon` | `points:[[x,y],...]` (zamknięty), `fill`, `stroke` |
| `polyline` | `points:[[x,y],...]` (otwarty), `stroke`, `dashed`, `arrow` |
| `arc` | `cx,cy,r,startAngle,sweepAngle` (stopnie, 0° = w prawo, dodatnie = zgodnie z zegarem), `sector:true` = wycinek koła, `stroke`, `fill` |
| `path` | `d` – tylko bezwzględne komendy `M L Q C Z`, np. `"M 10 10 L 100 10 Q 150 50 100 90 Z"` |
| `text` | `x,y,text,size,color,anchor` (`start`/`middle`/`end`), `bold`, `italic`, `maxWidth`; `y` to środek linii; `\n` = nowa linia. Matematyka przez Unicode: `x²`, `√`, `π`, `≤`, `½`, `°`, `∠` |
| `group` | niewidoczny element grupujący (wymaga `id`); inne elementy wskazują go w polu `parent` i dziedziczą jego animację; opcjonalnie `pivotX,pivotY` |
| `graph` | patrz niżej |

### `graph` – układ współrzędnych z wykresami
`x,y,w,h` (prostokąt na płótnie), `xMin,xMax,yMin,yMax` (zakres), opcjonalnie `xStep,yStep,grid,xLabel,yLabel,background`.
- `functions`: `[{"expr":"x^2-2x","color":"#1E88E5","width":3,"from":-2,"to":4}]`
  Wyrażenie ze zmienną `x`; dozwolone: `+ - * / ^ ( )`, `2x` (mnożenie domyślne), `pi`, `e`,
  `sin cos tan asin acos atan sqrt abs ln log exp floor ceil`.
- `points`: `[{"x":1,"y":2,"label":"A","color":"#E53935"}]` – współrzędne w układzie wykresu.
- `lines`: `[{"x1":0,"y1":0,"x2":3,"y2":6,"color":"#E53935","dashed":true}]` – też w układzie wykresu.

## Animacja
```json
"animation": {
  "duration": 6,
  "loop": false,
  "tracks": [
    {"target": "id_elementu", "property": "opacity",
     "keyframes": [{"t": 0, "v": 0}, {"t": 1, "v": 1, "curve": "easeInOut"}]}
  ]
}
```
- `duration` – sekundy (0,5–120). `t` w klatkach to sekundy. Przed pierwszą klatką element ma jej wartość,
  po ostatniej – wartość ostatniej klatki.
- `property`:
  - `opacity` 0–1 (pojawianie/znikanie),
  - `draw` 0–1 (stopniowe rysowanie konturu linii/figury, krzywej wykresu; wypełnienie i punkty pojawiają się płynnie),
  - `reveal` 0–1 (tekst pisany litera po literze),
  - `dx`, `dy` (przesunięcie w jednostkach płótna),
  - `rotation` (stopnie, wokół środka elementu),
  - `scale` (skala wokół środka elementu lub punktu `pivotX`/`pivotY`),
  - `scaleX`, `scaleY` (skala w poziomie/pionie, np. mruganie albo rozciąganie przy skoku).
- `curve`: `linear` (domyślnie), `easeIn`, `easeOut`, `easeInOut`, `bounce`, `elastic` – krzywa dla odcinka kończącego się na tej klatce.
- Pokazuj kroki rozumowania po kolei: najpierw rysunek, potem kolejne elementy/napisy co ~1–2 s.
  Elementy, które mają pojawić się później, zaczynaj od `opacity` 0 (lub `draw` 0).

## Grupy i punkt obrotu
- Każdy element może mieć `pivotX`, `pivotY` – punkt, wokół którego obraca się i skaluje (domyślnie środek elementu).
- Każdy element może mieć `parent` – `id` innego elementu (zwykle `group`). Dziecko dostaje najpierw
  transformację rodzica (przesunięcie, obrót, skala, przezroczystość), a potem własną. Dzięki temu np.
  cały pączek skacze (`dy` na grupie), a jego oko mruga niezależnie (`scaleY` na grupie oka).
  Maksymalnie 4 poziomy zagnieżdżenia.

## Zasady
- Maksymalnie ~60 elementów. Czytelne rozmiary tekstu (≥ 14). Dobry kontrast.
- Nie wymyślaj nowych `type`/`property` – nieznane są ignorowane.
- Sprawdź, czy liczby na rysunku zgadzają się z treścią zadania.

## Przykład 1 – obrazek (trójkąt prostokątny)
```json
{
  "width": 400, "height": 300, "background": "#FFFFFF",
  "elements": [
    {"type": "polygon", "points": [[60,240],[300,240],[300,60]], "fill": "#E3F2FD", "stroke": "#1E88E5", "strokeWidth": 3},
    {"type": "rect", "x": 282, "y": 222, "w": 18, "h": 18, "stroke": "#1E88E5", "strokeWidth": 2},
    {"type": "text", "x": 180, "y": 262, "text": "a = 4", "size": 18, "anchor": "middle"},
    {"type": "text", "x": 318, "y": 150, "text": "b = 3", "size": 18},
    {"type": "text", "x": 130, "y": 135, "text": "c = ?", "size": 18, "color": "#E53935", "bold": true}
  ]
}
```

## Przykład 2 – animacja (rysowanie paraboli)
```json
{
  "width": 400, "height": 300,
  "elements": [
    {"id": "g", "type": "graph", "x": 40, "y": 30, "w": 320, "h": 220,
     "xMin": -3, "xMax": 3, "yMin": -1, "yMax": 9,
     "functions": [{"expr": "x^2", "color": "#1E88E5", "width": 3}],
     "points": [{"x": 0, "y": 0, "label": "wierzchołek", "color": "#E53935"}]},
    {"id": "cap", "type": "text", "x": 200, "y": 275, "text": "Parabola y = x²", "size": 18, "anchor": "middle"}
  ],
  "animation": {
    "duration": 5, "loop": false,
    "tracks": [
      {"target": "g", "property": "draw", "keyframes": [{"t": 0, "v": 0}, {"t": 3, "v": 1, "curve": "easeInOut"}]},
      {"target": "cap", "property": "opacity", "keyframes": [{"t": 3, "v": 0}, {"t": 4, "v": 1}]}
    ]
  }
}
```
