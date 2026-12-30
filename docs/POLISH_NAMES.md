# Polish food names for the proofreader

The names in `assets/foods/polish-names.tsv` that the translator (software: Claude, claude-opus-5-6) is least sure of, for step M8.3. All others may be wrong as well. **What to do:** read a group, look at the examples, and write down a better word. A correction is made by hand in that file, for all names with the word; `test/data/polish_names_test.dart` then checks them. "In all" counts the names with that question.

## Two ways of braising

gedünstet and geschmort are both "duszony". German keeps them apart: gently in little liquid, or browned first. In all: 600.

| Code | German | Polish |
|---|---|---|
| T041152 | Aal gedünstet | Węgorz duszony |
| F514152 | Kiwi gedünstet | Kiwi duszone |
| G530152 | Okra gedünstet | Okra duszona |

## "Konserve"

"Konserve" is "z puszki", although it can be a jar. In all: 214.

| Code | German | Polish |
|---|---|---|
| G898400 | Ajvar Konserve | Ajwar z puszki |
| G560900 | Tomate Konserve | Pomidor z puszki |

## "Präserve"

"Präserve" (fish that keeps for a short time in the fridge) is "półkonserwa". In all: 6.

| Code | German | Polish |
|---|---|---|
| T710800 | Edelkrebs/Flusskrebs, Präserve | Rak szlachetny (rzeczny), półkonserwa |
| T815900 | Krabben in Dillcreme, Präserve | Krewetki w sosie koperkowym, półkonserwa |

## "Grundsauce"

"Grundsauce" (the plain white or brown sauce that others are made of) is "sos podstawowy". In all: 171.

| Code | German | Polish |
|---|---|---|
| X320053 | Grundsauce hell/weiß | Sos podstawowy jasny (biały) |
| X320063 | Grundsauce hell/weiß, vegan | Sos podstawowy jasny (biały), wegański |
| X358453 | Grundsauce hell/weiß mit Sahne | Sos podstawowy jasny (biały) ze śmietanką |

## "Kompott"

"Kompott" is cooked fruit eaten with a spoon, not the drink. So it is "duszone (deser)" and never plain "kompot". "(deser)" keeps it apart from the fruit that is only stewed ("gedünstet"), which usually has no added sugar. In all: 67.

| Code | German | Polish |
|---|---|---|
| Y836312 | Mangokompott | Mango duszone (deser) |
| Y8A3020 | Apfelkompott | Jabłka duszone (deser) |
| Y840843 | Birnenkompott | Gruszki duszone (deser) |

## "Grütze", "Flammeri", "Pudding"

"Grütze", "Flammeri", "Pudding" for desserts are "kisiel z kawałkami owoców" and "budyń". Is that what people expect? In all: 57.

| Code | German | Polish |
|---|---|---|
| Y834143 | Nusspudding | Pudding orzechowy |
| Y835463 | Plumpudding | Plum pudding (angielski pudding bożonarodzeniowy) |
| Y855053 | Rote Grütze | Kisiel z czerwonych owoców (Rote Grütze) |
| Y869143 | Hefepudding | Pudding drożdżowy |

## Raw and scalded sausages

They keep their German name with an explanation. Is the explanation right, and is there a usual Polish name? In all: 32.

| Code | German | Polish |
|---|---|---|
| W151000 | Mettwurst | Mettwurst do krojenia (kiełbasa surowa) |
| W191000 | Landjäger | Landjäger (suche kiełbaski surowe) |
| W241000 | Gelbwurst | Gelbwurst (kiełbasa parzona, niepeklowana) |
| W256100 | Leberkäse | Leberkäse (pieczeń z farszu) |
| W361000 | Sülzwurst | Kiełbasa w galarecie |
| W133000 | Schlackwurst | Schlackwurst (kiełbasa surowa dojrzewająca, typu serwolatka) |
| W271000 | Bierschinken | Szynkowa piwna (Bierschinken) |
| W363000 | Schwartenmagen | Schwartenmagen (salceson ze skórkami) |
| W244000 | Fleischkäse weiß | Fleischkäse biały (pieczeń z farszu, niepeklowana) |
| W117000 | Mettwurst einfach | Mettwurst zwykły (kiełbasa surowa do smarowania) |
| W331000 | Mettwurst gekocht | Mettwurst do krojenia (kiełbasa surowa), gotowany |
| Y026022 | Leberkäse gebraten | Leberkäse (pieczeń z farszu), smażony |
| W873100 | Bierschinken Konserve | Szynkowa piwna (Bierschinken) z puszki |

## Hams

Kochschinken is "szynka parzona", Schinkenspeck "szynka surowa (Schinkenspeck)" (the food has only 4 % fat), Kasseler "schab peklowany". In all: 35.

| Code | German | Polish |
|---|---|---|
| Y301822 | Kasseler Kotelett gebraten | Kotlet Kasseler (peklowany schab wędzony), smażony |
| Y302232 | Kasseler im Brotteig gebacken | Kasseler (peklowany schab wędzony) w cieście chlebowym, pieczony |
| U685100 | Schwein Hüfte/Schinkenspeck, roh | Szynka wieprzowa krzyżowa surowa |
| Y302213 | Kasseler im Blätterteig gebacken | Kasseler (peklowany schab wędzony) w cieście francuskim, pieczony |

## Butter cream that is "gestreckt"

"Gestreckt" is butter cream made to go further, for example with pudding: "rozrzedzony". Is there a confectioner's word? In all: 5.

| Code | German | Polish |
|---|---|---|
| R9A4100 | Schokobuttercreme gestreckt, für Gebäck/Torten | Krem maślany czekoladowy, bez jajek, rozrzedzony, do ciast i tortów |

## German words that are left in brackets

The bracket was taken out where the Polish words say it all. These were left, because the Polish words alone may not say which food it is. Can one go?

| Code | German | Polish |
|---|---|---|
| X552153 | Schmorgurken | Ogórki duszone (Schmorgurken) |
| M501600 | Butterkäse mind. 45 % Fett i. Tr. | Ser maślany (Butterkäse), min. 45 % tłuszczu w suchej masie |
| P752100 | Obstbrand/Obstwasser | Destylat owocowy (Obstwasser) |
| W224000 | Münchner Weißwurst | Kiełbasa biała monachijska (Weißwurst) |
| W257000 | Cabanossi gebrüht | Kabanos gruby parzony (Cabanossi) |
| T753100 | Garnele/Granat/Krabbe, roh | Krewetki (garnele), surowe |

## Endings after a German name

A sausage with a German name is "smażony" or "smażona" like the word it reminds of: Mettwurst and Bratwurst "-y", Fleischwurst and Jagdwurst "-a". Which one do people say?

| Code | German | Polish |
|---|---|---|
| W184000 | Bratwurst geräuchert | Bratwurst (kiełbaska surowa), wędzony |
| W234082 | Fleischwurst gebraten ohne Fett (Pfanne) | Fleischwurst (kiełbasa parzona, drobno mielona), smażona bez tłuszczu |

## Cuts of beef and veal

German and Polish butchers cut differently, so a cut is only the nearest one. In all: 11.

| Code | German | Polish |
|---|---|---|
| U284100 | Rind Hüfte, roh | Krzyżowa wołowa (rumsztyk), surowa |
| U452100 | Kalb Brust, roh | Mostek cielęcy surowy |
| U235100 | Rind Hochrippe, roh | Antrykot wołowy (z żebrem), surowy |
| U287100 | Rind Oberschale, roh | Zrazowa górna wołowa surowa |
| U485100 | Kalb Kugel/Nuss, roh | Kulka cielęca surowa |
| U261100 | Rind Bug/Schulter, roh | Łopatka wołowa surowa |
| U461100 | Kalb Bug/Schulter, roh | Łopatka cielęca surowa |
| U231100 | Rind Hals/Kamm/Nacken, roh | Karkówka wołowa surowa |
| U432100 | Kalb Hals/Nacken/Kamm, roh | Karkówka cielęca surowa |
| U255100 | Rind Brustkern/Mittelbrust, roh | Mostek wołowy surowy |
| U486100 | Kalb Unterschale/Schwanzstück, roh | Zrazowa dolna cielęca surowa |

## Sheep, mutton, lamb

Schaf is "owczy", Hammel "barani", Lamm "jagnięcy". In all: 52.

| Code | German | Polish |
|---|---|---|
| V514100 | Schaf Herz, roh | Serce owcze surowe |
| V524100 | Schaf Hirn, roh | Mózg owczy surowy |
| V564100 | Schaf Milz, roh | Śledziona owcza surowa |

## Fish

Is this the usual trade name? In all: 12.

| Code | German | Polish |
|---|---|---|
| T202100 | Leng roh | Molwa surowa |
| T033100 | Dornhai roh | Koleń (rekin), surowy |
| T512100 | Schleie roh | Lin surowy |
| T209100 | Seehecht roh | Morszczuk surowy |
| T313100 | Rotzunge roh | Szkarłacica surowa |
| T070100 | Seeteufel roh | Żabnica (diabeł morski), surowa |
| T633100 | Meeräsche roh | Cefal surowy |
| T201100 | Brosme/Lumb, roh | Brosma surowa |
| T307100 | Schwarzer Heilbutt roh | Halibut niebieski (grenlandzki), surowy |
| T604100 | Katfisch/Steinbeißer, roh | Zębacz surowy |
| T507100 | Pangasius/Schlankwels, roh | Panga surowa |
| T406100 | Felchen/Maräne/Renke/Schnäpel, roh | Sieja surowa |

## Cheese

Schnittkäse is "ser żółty półtwardy", Sauermilchkäse "ser z kwaśnego mleka (typu harceńskiego)", Kochkäse "ser smażony". In all: 20.

| Code | German | Polish |
|---|---|---|
| Y7A2010 | Kochkäse (selbstgemacht) | Ser smażony domowy (Kochkäse) |
| M780100 | Kochkäse < 10 % Fett i. Tr. | Ser smażony (Kochkäse), < 10 % tłuszczu w suchej masie |
| M780200 | Kochkäse mind. 10 % Fett i. Tr. | Ser smażony (Kochkäse), min. 10 % tłuszczu w suchej masie |
| M780300 | Kochkäse mind. 20 % Fett i. Tr. | Ser smażony (Kochkäse), min. 20 % tłuszczu w suchej masie |

## Sour cream

Schmand is "śmietana gęsta kwaśna", saure Sahne "śmietana kwaśna". In all: 6.

| Code | German | Polish |
|---|---|---|
| Q620000 | Sauerrahmbutter | Masło ze śmietany ukwaszonej |
| X3A9040 | Schmand-Dip mit Schnittlauch | Dip z gęstej śmietany ze szczypiorkiem |
| M172700 | Sauerrahm/Schmand, mind. 20 % Fett | Śmietana gęsta kwaśna (Schmand), min. 20 % tłuszczu |

## Regional cakes and sweets

They have a German name and an explanation, or a Polish name for a similar one. In all: 19.

| Code | German | Polish |
|---|---|---|
| D651300 | Printen | Pierniki akwizgrańskie Printen |
| X985162 | Germknödel | Germknödel (knedel drożdżowy z powidłami) |
| D650100 | Dominosteine | Kostki piernikowe Dominosteine (z galaretką i marcepanem) |
| D651500 | Printen schokoliert | Pierniki akwizgrańskie Printen w czekoladzie |
| D4A6000 | Eierschecke (Hefeteig) | Placek Eierschecke (z masą twarogową i jajeczną; ciasto drożdżowe) |
| D735100 | Spitzbuben (Mürbeteig) | Ciasteczka Spitzbuben przekładane dżemem (ciasto kruche) |
| D750100 | Amerikaner (Rührmasse) | Amerykanki z lukrem (ciasto ucierane) |
| D431400 | Donauwellen (Rührmasse) | Ciasto Donauwelle z wiśniami i kremem („fale Dunaju”; ciasto ucierane) |
| Y824243 | Scheiterhaufen gebacken | Scheiterhaufen (słodka zapiekanka z bułek z jabłkami), pieczony |
| Y813442 | Dampfnudeln süß gebraten | Pampuchy (Dampfnudeln) słodkie, smażone |
| Y813452 | Dampfnudeln salzig gebraten | Pampuchy (Dampfnudeln) słone, smażone |
| D411200 | Rehrücken (Wiener Boden hell) | Ciasto Rehrücken (podłużne, w czekoladzie; jasny biszkopt wiedeński) |
| D432100 | Rehrücken gebacken (Sandmasse) | Ciasto Rehrücken (podłużne), pieczone (ciasto piaskowe) |
| D7A7700 | Kalter Hund (Kekskuchen ohne Backen) | Blok czekoladowy z herbatnikami (bez pieczenia) |
| Y881812 | Quarkkeulchen (mit Kartoffeln) gebraten | Quarkkeulchen (placuszki twarogowe z ziemniakami), smażone |
| D770300 | Schweineohren/Schweinsohren (Blätterteig) | Palmiery (świńskie uszy; ciasto francuskie) |
| Y881842 | Quarkkeulchen (gerührter Hefeteig) gebraten | Quarkkeulchen (placuszki twarogowe z ciasta drożdżowego), smażone |
| Y890342 | Kaiserschmarren (mit Milch 3,5 % Fett) gebraten | Kaiserschmarren (omlet cesarski) z mlekiem 3,5 % tłuszczu, smażony |
| Y890512 | Kaiserschmarren (mit Milch 1,5 % Fett) gebraten | Kaiserschmarren (omlet cesarski) z mlekiem 1,5 % tłuszczu, smażony |

## Noodles and dumplings

Schupfnudeln are "kopytka szwabskie", Maultaschen "pierogi szwabskie". In all: 16.

| Code | German | Polish |
|---|---|---|
| X659012 | Schupfnudeln gegart | Schupfnudeln (kopytka szwabskie), gotowane |
| E605300 | Schupfnudeln eifrei, roh | Kluseczki z mąki (Schupfnudeln), bez jajek, surowe |
| E605200 | Schupfnudeln schwäbisch, roh | Kluseczki szwabskie z mąki (Schupfnudeln), surowe |
| E605332 | Schupfnudeln eifrei, gekocht | Kluseczki z mąki (Schupfnudeln), bez jajek, gotowane |
| X659112 | Schupfnudeln gegart, gebraten | Schupfnudeln (kopytka szwabskie), gotowane, smażone |

## Bread and grain

Knusperbrot is "pieczywo chrupkie ekstrudowane", Grünkern "zielony orkisz". Flour keeps the German type number, which is another one than in Poland. In all: 28.

| Code | German | Polish |
|---|---|---|
| C317000 | Grünkern Grütze | Kasza z zielonego orkiszu (Grünkern) łamana |
| X454443 | Grünkernmehlsuppe | Zupa z mąki z zielonego orkiszu (Grünkern) |
| C213100 | Weizen Mehl, Type 812 | Mąka pszenna, typ 812 |
| C214100 | Weizen Mehl, Type 405 | Mąka pszenna, typ 405 |
| C214200 | Weizen Mehl, Type 550 | Mąka pszenna, typ 550 |
| C223100 | Roggen Mehl, Type 815 | Mąka żytnia, typ 815 |

## Spreads

Apfelkraut is "syrop zagęszczony do chleba". In all: 2.

| Code | German | Polish |
|---|---|---|
| S142100 | Apfelkraut (ohne Zuckerzusatz) | Syrop jabłkowy zagęszczony do chleba (Apfelkraut), bez dodatku cukru |
| S142300 | Birnenkraut (ohne Zuckerzusatz) | Syrop gruszkowy zagęszczony do chleba (Birnenkraut), bez dodatku cukru |

## Drinks

Schorle is "z wodą gazowaną (szorle)", Kaffeeersatz "kawa zbożowa", Bowle "poncz". In all: 17.

| Code | German | Polish |
|---|---|---|
| P355000 | Most | Moszcz jabłkowy sfermentowany (Most), z alkoholem |
| P288100 | Erdbeerbowle | Poncz truskawkowy |
| P273100 | Rotling trocken | Wino Rotling (z białych i czerwonych winogron), wytrawne |
| N262000 | Birnensaftschorle | Sok gruszkowy z wodą gazowaną (szorle) |
| N500900 | Kaffeeersatzpulver | Kawa zbożowa (namiastka kawy), proszek |
| N500100 | Kaffeeersatz (Getränk) | Kawa zbożowa (namiastka kawy, napój) |
| N500600 | Kaffeeersatz (Getränk) mit Zucker | Kawa zbożowa (namiastka kawy, napój) z cukrem |
| N500800 | Kaffeeersatz (Getränk) mit Alkohol | Kawa zbożowa (namiastka kawy, napój) z alkoholem |
| P287000 | Kalte Ente (Bowle aus Wein und Sekt) | Poncz z wina i wina musującego (Kalte Ente) |

## Frozen vegetable mixes

Kaisergemüse is "warzywa cesarskie", Leipziger Allerlei keeps its name. In all: 3.

| Code | German | Polish |
|---|---|---|
| X518053 | Kaisergemüse gedünstet | Warzywa cesarskie (kalafior, brokuły, marchew), duszone |
| X518133 | Leipziger Allerlei gedünstet | Leipziger Allerlei (mieszanka młodych warzyw), duszona |

## Ice cream

Cremeeis is "lody kremowe (z żółtkami)". In all: 3.

| Code | German | Polish |
|---|---|---|
| S220000 | Fruchteis | Lody owocowe |
| S210000 | Cremeeis/Kremeis | Lody kremowe (z żółtkami) |
| S230000 | Rahmeis/Sahneeis | Lody śmietankowe |

## Dishes with one name as a food and as a recipe

The recipe has "(danie)" or "(przepis)" behind it, because the originals differ only a little. In all: 9.

| Code | German | Polish |
|---|---|---|
| Y843143 | Apfelmus | Mus jabłkowy (przepis) |
| X820162 | Reis gekocht | Ryż gotowany (danie) |
| Y790160 | Kräuterbutter | Masło ziołowe (przepis) |
| X513063 | Steinpilze gedünstet | Borowiki duszone (danie) |
| X5A8000 | Grüne Bohnen gekocht | Fasolka szparagowa zielona gotowana (danie) |
| X512053 | Pfifferlinge gedünstet | Kurki duszone (danie) |
| X570143 | Grüne Erbsen gedünstet | Groszek zielony duszony (danie) |
| X571143 | Grüne Bohnen gedünstet | Fasolka szparagowa zielona duszona (danie) |
| X5A9000 | Karotten/Möhren, gekocht | Marchew gotowana (danie) |
