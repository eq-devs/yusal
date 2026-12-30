# Price specification dictionary

How a price list names a product so that the app can price a house with it.
The app asks `POST /client/prices/resolve` for each line by `material`,
`grade`, `diameter_mm` and `unit`; a list row is used only when all four are
the same (`productGrade` and `buildMarketRequestLines` in
`market_quotes.dart`; `NormalizeGrade` and `resolveOne` in the API's
`internal/module/pricing/resolve.go`). Nothing is matched by likeness. When
the design does not say enough, the grade is sent empty and the line stays
without a quote.

The API reads a grade without regard to case, spaces, a decimal comma,
Cyrillic letters that look Latin, and the cross in a size (`x`, `х`, `*`,
`×`). What follows a bracket is dropped.

## Products

| material | unit | grade | example |
|---|---|---|---|
| `rebar` | t | steel; `diameter_mm` apart | `A500C`, 12 |
| `concrete` | m3 | class | `B25` |
| `concrete_pump` | m3 | pumping, quoted apart from the mix | `standard` |
| `roofSheet`, `profiledSheet`, `seamSheet` | m2 | overall × cover width, thickness and coating | `1180×1100 0.5 PE` |
| `timber` | m3 | section, sort and dryness | `50×150 2 dry` |
| `brick` | pcs | size, strength and body | `250×120×65 M125 solid` |
| `blockAerated` | m3 | size as bought, density | `600×200×300 D500` |
| `blockCinder` | pcs | size, strength | `390×190×188 M50` |
| `brickSilicate`, `brickConcrete` | pcs | size, strength | `250×120×65 M150` |
| `blockFoam`, `blockPolystyrene` | pcs | size, density | `600×200×300 D600` |
| `blockSand`, `blockClaydite`, `blockCeramic` | pcs | size, strength | `390×190×188 M75` |
| `cement` | t | type and strength | `CEM I 42.5` |
| `sand` | m3 | | `natural` |
| `crushedStone` | m3 | fraction, mm | `5-20` |
| `gypsumBoard` | m2 | thickness, mm | `12.5` |
| `osb` | m2 | thickness, mm, and class | `9 OSB-3` |

Sheet supplier CSV uses `price_basis=gross` (default) or `cover`. Gross
keeps the original grade. Effective-width requests and imported grades
carry the prefix `cover:`, for example `cover:1180×1100 0.5 PE`. Exact
quotes never cross bases. Generic examples and regional rates are gross
per m², scaled by total width / cover width for effective-area billing.

`insulation` in a region's list is the price of 100 mm; the app scales it to
the thickness drawn.

### Quality words

The bricks and blocks are the app's `masonry_catalog.dart`. A density mark
(`D500`) is not a strength, and neither says that a wall may carry a load.

| | |
|---|---|
| Sheets | `0.4 PE`, `0.45 PE`, `0.5 PE`, `0.7 PE`, `0.45 PEMA`, `0.5 PEMA`, `0.5 PUR`, `0.4 Zn`, `0.5 Zn` |
| Timber | `1 dry`, `1 wet`, `2 dry`, `2 wet`, `3 wet` |
| Aerated block | `D400`, `D500`, `D600`, `D700` |
| Foam block | `D500`, `D600`, `D700`, `D800` |
| Polystyrene concrete block | `D400`, `D500`, `D600` |
| Brick | `M75 hollow`, `M100 hollow`, `M125 hollow`, `M100 solid`, `M125 solid`, `M150 solid` |
| Sand-lime brick | `M100`, `M125`, `M150`, `M200` |
| Concrete brick | `M100`, `M150`, `M200` |
| Sand-cement block | `M50`, `M75`, `M100` |
| Expanded clay block | `M35`, `M50`, `M75` |
| Large ceramic block | `M75`, `M100`, `M125`, `M150` |
| Cinder block | `M35`, `M50`, `M75`, `M100` |

## Parts priced whole

`masonryExt`, `masonryInt`, `wallIns`, `xps`, `roofIns`, `atticIns`,
`dampproof`, `roofMembrane`, `roofCover`, `cable`, `pipe`: grade `standard`,
or for the walls the unit they are laid from (`aerated`, `brick`, `cinder`).
A part priced whole is used instead of the products it is made of, never
together with them.

## Changing it

Add the words here, to `productGrade` or the lists in `cost_details.dart`,
and an example row to `testdata/materials.csv` of the API's `tool/prices`.
`test/cost/quotes_test.dart` checks this page against the code.
