# Tap drill chart sources

The shipped chart is calculated. It is not a copy of a maker's recommended-drill column, and it is not a cutting speed.

## Rules in the app

- Cut taps target **75%** thread: hole = major − (% × pitch / **76.98**).
- Form taps target **65%** thread: hole = major − (**0.0068** × % × pitch).
- Pitch and the major diameter are in the same unit. 76.98 is the percent form of the cut-tap constant. OSG prints the same relation as `major − 0.01299 × % / TPI`, and `1/76.98` differs from `0.01299` only past the sixth decimal.
- Inch rows (UNC, UNF) pick the nearest number, letter, or 1/64-inch drill. Metric rows pick the nearest **0.1 mm** drill. A distance tie goes to the larger drill. If a fraction and a letter are the same diameter, the fraction is shown (1/4, not E).
- The row then shows the actual percent for that drill, which often is not 75 or 65.
- 1 inch UNF is **1-12**, which is the UNF pitch in OSG USA's table. Guhring prints 1-14 instead. 1-14 is not shipped.

The chart says so on screen. Every row can be edited, hidden, or replaced.

## References

1. OSG USA, *Tapping Guide Vol. 3: Tap Drill Sizes and Pitch Diameter Limits* (2024). Cut-tap formula `Drill = Major − 0.01299 × % / TPI`, the 75/70/65/60% diameter columns, and the note that 55–65% thread is enough for most work. <https://res.cloudinary.com/osg-usa-inc/image/upload/v1717093846/Literature/03%20-%20Charts%20and%20Guides/OSG_-_Chart_-_Tap_Drill_Size_and_Pitch_Diameter_Limit_-_Vol_3_-_2024_-_IA.pdf>
2. OSG, Walter, Guhring, and Tapmatic printed cut-tap drills, compared in *Tap Drill Chart: UNC, UNF & Metric Sizes From Tool Makers* (WhatSizeBolt, updated November 23, 2026). That article says each value was checked against the maker PDF. It is the second source for the drill *name*, next to the formula sources below. <https://www.whatsizebolt.com/knowledge-hub/tap-drill-size-chart/>
3. Guhring, *Decimal Equivalents — drill sizes and popular tap drill sizes (approx. 75% of thread)*, and Guhring's note that most charts call out one drill for about 75% thread. <https://guhring.com/Tech/TapDrill/>
4. Quickoper, *Percentage of thread: the formula and where 1.299 comes from*. Shows 76.98 as `100 / (3√3/4)` rounded, and that a forming tap uses 0.0068 where a cutting tap uses 0.01299. <https://quickoper.com/machining/percentage-of-thread>
5. Jarvis Cutting Tools, forming-tap formula `hole = major − 0.0068 × (% / TPI)`, worked example 1/4-20 at 65% = 0.2279 in, nearest drill #1. The metric form is the same with pitch in millimetres. Their M8×1.25 example is 7.448 mm, nearest 7.4 mm. <https://www.jarviscuttingtools.com/forming-tap-drill-sizes>
6. Balax Thredfloer hole-size chart. Drills are chosen near 65% thread, and Balax also prints 55% and 75% holes. For 1/4-20 they stock 5.75 mm rather than #1. <https://www.suncoasttools.com/crm/pdf/BalaxFormDRSIZEENG.pdf>
7. OSG and Walter forming-tap pre-hole ranges (6HX and Walter's pilot drills), as transcribed in the WhatSizeBolt article from OSG Europe's forming-tap pages and the Walter Prototyp handbook.

`scripts/chart_reference.py` is a second implementation of the same rules. `swift test` checks all 128 shipped rows against the fixture that script writes.

## Cut taps that match the published drill

These US chart drills (Guhring and Tapmatic, and the usual shop chart for the small sizes) are the nearest inch drill to the 75% hole. The calculated diameter matches OSG USA's printed 75% column at four decimal places, except 7/8-9 UNC as noted below.

| Thread | Drill | Thread | Drill |
| --- | --- | --- | --- |
| #2-56 UNC | #50 | #2-64 UNF | #50 |
| #3-48 UNC | #47 | #3-56 UNF | #45 |
| #4-40 UNC | #43 | #4-48 UNF | #42 |
| #5-40 UNC | #38 | #5-44 UNF | #37 |
| #6-32 UNC | #36 | #6-40 UNF | #33 |
| #8-32 UNC | #29 | #8-36 UNF | #29 |
| #10-24 UNC | #25 | #10-32 UNF | #21 |
| #12-24 UNC | #16 | #12-28 UNF | #14 |
| 1/4-20 UNC | #7 | 1/4-28 UNF | #3 |
| 5/16-18 UNC | F | 5/16-24 UNF | I |
| 3/8-16 UNC | 5/16 | 3/8-24 UNF | Q |
| 7/16-14 UNC | U | 7/16-20 UNF | 25/64 |
| 1/2-13 UNC | 27/64 | 1/2-20 UNF | 29/64 |
| 9/16-12 UNC | 31/64 | 9/16-18 UNF | 33/64 |
| 5/8-11 UNC | 17/32 | 5/8-18 UNF | 37/64 |
| 3/4-10 UNC | 21/32 | 3/4-16 UNF | 11/16 |
| 7/8-9 UNC | 49/64 | 7/8-14 UNF | 13/16 |
| 1-8 UNC | 7/8 | 1-12 UNF | 59/64 |

#2 and #3 are the usual shop drills (#50, #47, #45). They were checked against the 76.98 formula and that drill list, not against an OSG 75% cell in the excerpt used here. #4-40 through 1 inch were checked against OSG's 75% diameters.

Tapmatic prints #45 for #4-40 and #44 for #4-48. Guhring prints #43 and #42, which are the nearest drills and the ones this chart uses. Tapmatic's note is that their chart assumes a jobber drill cutting about 0.003 in oversize.

Metric cut taps where the nearest 0.1 mm drill is also what OSG, Walter, Guhring, and Tapmatic print: M2×0.4 (1.6 mm), M3×0.5 (2.5 mm), M4×0.7 (3.3 mm), M5×0.8 (4.2 mm), M6×1 (5 mm), M8×1.25 (6.8 mm; Guhring prints 6.75 and Tapmatic 6.7), M10×1.5 (8.5 mm), M12×1.5 (10.5 mm), M14×1.5 (12.5 mm), M16×1.5 (14.5 mm), M18×1.5 (16.5 mm), M20×1.5 (18.5 mm), M22×1.5 (20.5 mm), M8×1 (7 mm), M10×1 (9 mm).

## Where the references disagree

The app keeps the nearest drill to the strict 75% or 65% hole. Maker charts often print nominal minus pitch, which is about 77% on the 76.98 scale, or a drill they stock.

| Thread | This chart | What the other charts print | Why |
| --- | --- | --- | --- |
| 7/8-9 UNC, calculated hole | 0.7667 in | OSG USA prints 0.7668 in | 76.98 vs OSG's rounded 0.01299. The holes differ by less than 0.00005 in, so the fourth decimal rounds the other way. The drill is still 49/64. This is the only shipped inch 75% cell with that display difference. |
| 5/8-11 UNC, actual percent | 79.4% for 17/32 | A design mockup of this screen showed 79.3% | (0.625 − 17/32) × 76.98 × 11 = 79.386%, which rounds to 79.4%. The drill matches the mockup and the US charts. |
| M2.5×0.45 | 2.1 mm (68.4%) | 2.05 mm on all four maker charts | 2.05 mm is a 0.05 mm tap drill. The chart's metric set is 0.1 mm, and 2.1 is closer than 2.0. 2.05 mm is exactly nominal minus pitch (76.98%). |
| M3.5×0.6 | 2.9 mm (77.0%) | Not in the four-chart table used here | Formula only. 2.9 mm is the usual shop drill. |
| M6×0.75 | 5.3 mm (71.8%) | Many charts print 5.25 mm (nominal minus pitch) | 5.25 mm is off the 0.1 mm grid. 5.3 mm is the nearest 0.1 mm drill to the 75% hole. |
| M12×1.75 | 10.3 mm (74.8%) | 10.2 mm (OSG, Walter, Tapmatic); 10.0 mm (Guhring) | 75% hole is 10.295 mm. 10.2 mm is the nominal-minus-pitch drill (10.25 mm) rounded down, about 79% on this scale. |
| M14×2, M16×2 | 12.1 mm and 14.1 mm (73.1%) | 12.0 mm and 14.0 mm | The 75% hole sits just above nominal minus pitch. Every cited chart prints the D−P drill. |
| M18×2.5, M20×2.5, M22×2.5 | 15.6, 17.6, 19.6 mm (73.9%) | 15.5, 17.5, 19.5 mm | Same pattern. The cited charts print nominal minus pitch. |
| M24×3 | 21.1 mm (74.4%) | 21.0 mm | Same pattern. |
| M10×1.25 | 8.8 mm (73.9%) | 8.75 mm (OSG, Walter, Guhring); 8.7 mm (Tapmatic) | 8.75 mm is nominal minus pitch and is not a 0.1 mm step. |
| M12×1.25 | 10.8 mm (73.9%) | 10.75 mm (OSG, Walter); 10.8 mm (Tapmatic); 10.5 mm (Guhring) | Nearest 0.1 mm drill matches Tapmatic. OSG and Walter print the 0.05 mm D−P size. |
| M24×2 | 22.1 mm (73.1%) | 22.0 mm | Same D−P pattern as M14×2. |
| 1/4-20 form | #1, 64.7% | Jarvis: #1 at 0.2279 in. Balax stocks 5.75 mm. OSG 6HX is 5.66–5.76 mm | The 65% hole is 0.2279 in (5.79 mm), just above OSG's published 6HX window. #1 (0.2280) is the nearest inch drill and matches Jarvis. |
| 1/2-20 UNF form | 31/64, 46.0% | OSG 6HX is 12.04–12.14 mm (about 0.474–0.478 in). The 65% hole is 0.4779 in | The nearest inch drill, 31/64 (0.484 in), is far enough above the hole that the form percent falls to 46%. A 12.1 mm drill would sit in OSG's window. The chart does not switch an inch thread onto a metric drill, because the cut-tap rows would then stop matching the US charts (1/2-13 would become 10.8 mm instead of 27/64). |
| Other inch form rows | nearest inch drill | OSG's 6HX window is often a tighter band than the gap between inch drills | Examples: 9/16-18 and 5/8-18 UNF land near 83% on 17/32 and 19/32; #3-56 UNF lands near 82% on #43. The actual percent is on the row so the gap is visible. |
| M5×0.8 form | 4.6 mm (73.5%) | OSG 6HX 4.61–4.68 mm; Walter 4.65 mm | 4.6 mm is the nearest 0.1 mm drill and sits just under OSG's window. |
| M6×1, M8×1, M10×1 form | 5.6, 7.6, 9.6 mm (58.8%) | Walter's M6 pilot is 5.55 mm, inside OSG's 5.51–5.59 mm | The 65% hole is about 5.56 mm. 5.6 mm is the nearest 0.1 mm drill and is just over the top of that window. |
| M20×2.5 form | 18.9 mm (64.7%) | OSG 6HX 18.66–18.81 mm | The 65% formula hole (18.90 mm) is already above OSG's 6HX range. 0.0068×65 = 0.442 pitches; Walter's rule of thumb is about 0.45 pitches, which is a slightly smaller hole. |

## Human decisions still open

1. Should metric rows use a 0.05 mm drill set so M2.5 lands on 2.05 mm and M10×1.25 on 8.75 mm? A full 0.05 mm set also makes M6×1 pick 5.05 mm, which no cited chart prints. The app uses 0.1 mm for that reason.
2. Should inch form-tap rows be allowed to pick a metric drill when the nearest inch drill is far from the 65% hole? 1/2-20 UNF form is the sharp case (46% on 31/64). Doing that for cut taps would disagree with the US charts and with the design mockup.
3. Should the chart instead snap to the maker-consensus drill (often nominal minus pitch, about 77%) and show that drill's actual percent? The spec asks for the nearest drill to the calculated hole, so version 1 does that and leaves the edit button for the drill a shop actually uses.
