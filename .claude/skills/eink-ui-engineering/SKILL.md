---
name: eink-ui-engineering
description: Aspetto e schermo e-ink di LibriMela e Tascabile E-Ink su Kindle Paperwhite e Colorsoft. Usala quando tocchi colori, grigi, palette o l'accento arancio; uno stile (Mela, Scaffale, Indice, Kindle); spazi, misure o caratteri di una schermata; il refresh (`setDirty`, lampeggi, ghosting); il bianco e nero (`isColorEnabled`); quando qualcosa non entra nello schermo o cambia fra Paperwhite e Colorsoft. Vale anche per richieste brevi come «sistema il colore di…», «è troppo chiaro», «lampeggia», «sul Paperwhite non si legge».
---

# Interfaccia e-ink di LibriMela e Tascabile

Regole visive comuni ai due plugin. Il criterio che decide ogni scelta è la **leggibilità
e-ink**: testo nero pieno, pochi elementi, pochi flash. Dove i plugin divergono, segui quello che
stai toccando e non copiare la regola dell'altro senza chiedere.

## Gusti dell'utente (vincoli)

- **Apple Books è l'ispirazione; la leggibilità e-ink decide.** In conflitto vince il contrasto.
- **Gli stili restano tutti.** Mela è il predefinito; Tascabile ha anche Scaffale e Indice. Lo
  stile **Kindle** è deciso per tutti e due (D80) e non è ancora nel codice.
- **Kindle:** bianco, nero, pochi grigi, nessun accento. Palette B «Kindle morbido» (D85).
- **Accento arancio di Mela solo con i colori accesi** (Colorsoft); sul Paperwhite inchiostro
  nero (D81, aggiornata dall'utente l'08/12/2026).
- **Copertine a colori sul Colorsoft anche nello stile Kindle:** in grigio va solo l'interfaccia.
- **Le scelte di gusto le fa l'utente** (colori, spazi, cosa mostrare, i grigi esatti): prepara
  alternative affiancate in foto dall'emulatore, mai dai mockup HTML, e chiedi.

## Principi e-ink

- **Interfaccia ferma:** niente animazioni, trasparenze, ombre, sfocature, ridisegni a tempo. Tutto
  paginato. Un ridisegno nasce da un'azione dell'utente o dall'arrivo di dati (copertine).
- **Pagina del libro in grigi neutri (r = g = b).** Sul Colorsoft un fondo colorato fa lampeggiare
  ogni cambio pagina (misurato sul dispositivo, `docs/03-design-system.md`). La Seppia è pagina
  bianca più luce calda.
- **Testo sempre in grigi pieni**, anche sul Colorsoft: i glifi colorati perdono nitidezza. Il
  colore va solo dove porta informazione (avanzamento, novità, evidenziazioni, grafici).
- **Stati con segno e parola**, mai solo con il colore: in bianco e nero il colore sparisce.
- **Notte = inversione di KOReader.** LibriMela non ha una seconda tavolozza (D36) e dentro
  LibriMela nemmeno Tascabile (D45). I colori cromatici si dipingono già invertiti, così restano
  se stessi. Tascabile da solo usa invece la sua palette Scuro, già invertita (`Theme.new`).

## Palette e grigi

- **Scala a 16 livelli.** Ogni grigio nuovo è un multiplo di `0x11` (`#000000` … `#FFFFFF`):
  KOReader ragiona a quei passi (`BB.COLOR_GRAY_*`, dithering a 16 livelli). Molti valori di Mela
  oggi sono fuori scala: un'occasione per arrotondarli, solo con l'accordo dell'utente.
- **Un solo posto per colori e misure: è deciso, non c'è ancora.** In LibriMela le palette sono
  quattro più molti colori letterali; Tascabile ha la sua copia. Il modulo unico viene prima, poi
  lo stile Kindle (`NEXT_TASKS.md` di LibriMela, punti 5 e 6). Fino ad allora:
  - prendi il colore dalla palette più vicina al codice che tocchi;
  - scrivi nel resoconto ogni valore che hai dovuto duplicare.
- **Il colore va dipinto come colore.** `paintRect` e gli sfondi dei `FrameContainer` lo riducono
  a grigio: per l'arancio servono gli helper RGB32 dei plugin (vedi i riferimenti).

## Colore o bianco e nero

KOReader ha due predicati (`frontend/device/generic/device.lua`):

- `Screen:isColorScreen()`: l'hardware è a colori;
- `Screen:isColorEnabled()`: il rendering a colori è acceso. È falso sul Paperwhite e quando
  l'utente spegne «Resa dei colori».

Accento, palette e grafici seguono **`isColorEnabled()`**, con la guardia che regge se manca:

```lua
(Screen.isColorEnabled ~= nil and Screen:isColorEnabled()) and true or false
```

Passa dall'helper unico del plugin; dove ce n'è più d'uno, usa quello esistente e non aggiungere
copie.

| | LibriMela | Tascabile |
|---|---|---|
| Helper | `UI.colorOn` (`librimela/ui.lua`); copie in `standalone/data.lua` e `comics.lua` | `Theme.screen_color` e `Theme.use_color` (`ui/theme.lua`) |
| Bianco e nero forzato dall'utente | solo «Resa dei colori» di KOReader | anche «Colori: bianco e nero» (`color_mode = "gray"`), che rende grigie pure le copertine |

L'emulatore si dichiara sempre a colori: il bianco e nero è solo simulato. La prova vera la fa
l'utente sul Paperwhite.

## Refresh

Scegli il refresh più leggero che lascia lo schermo pulito. In breve, da
`frontend/ui/uimanager.lua`:

- `"ui"` per quasi tutta l'interfaccia;
- `"flashui"` alla prima apertura di una schermata, per togliere il ghosting;
- `"full"` per un cambio di tema o immagini grandi;
- `"partial"` è pensato per il lettore e conta verso il `"full"` periodico di KOReader;
- `"fast"` e `"a2"` sono monocromatici, per casi stretti;
- il quarto argomento di `setDirty` chiede il dithering hardware (immagini, colore).

| | LibriMela | Tascabile |
|---|---|---|
| Apertura di una schermata | `"flashui"` in `onShow` | `"full"` in `App:show` |
| Ridisegno, pagina, filtro | `"ui"`, con dithering se ci sono immagini o colori | `App:refresh("flip")`, cioè `"partial"`, con un `"full"` ogni `full_refresh_every` (6) |
| Cambio di tema o di stile | un `"full"` | `App:refresh("full")` |
| Altri `"full"` | prima pagina di un fumetto a colori sul Colorsoft | chiusura della finestra |
| Dove si chiama `setDirty` | in ogni widget | solo in `App:refresh` e `App:refresh_region` (`refresh_soon` passa da `App:refresh`) |

Nel lettore il `"full"` periodico è di KOReader; LibriMela lo regola con i profili schermo di
`extras.lua`. Valori, righe e regole di promozione: `references/riferimenti.md`.

## Misure e dispositivi

- **Misure in unità logiche:** larghezza e altezza da `Screen:getWidth()` e `Screen:getHeight()`,
  lunghezze con `Screen:scaleBySize` attraverso il `px` del plugin. Ogni misura vale per tutti i
  dispositivi della matrice.
- **Ogni schermata entra in altezza su tutti i dispositivi.** Tascabile lo verifica nei test con
  `assert_fits`.
- **Dispositivi:** tutti i Paperwhite (PW3, PW4, PW5, PW 2024) e i Colorsoft (D82), in verticale;
  l'orizzontale è supportato (provato nell'emulatore). La matrice unica non c'è ancora: la risoluzione del Colorsoft è
  1272×1696 o 1264×1680 a seconda del file. Non scegliere tu: segnala la differenza.
- **Aree di tocco ampie:** in Tascabile righe da 52–64 e pulsanti da 44 unità.

## Tipografia

- **Font liberi (OFL) e quelli di KOReader**, mai i font Apple o Bookerly (`docs/04-tipografia.md`).
- **Libro (LibriMela):** profili Classico, Compatto, Arioso, Accessibile (`docs/04`).
- **Interfaccia:** sans di KOReader (`cfont`) e serif per i titoli. LibriMela usa Source Serif 4 o
  Literata; Tascabile usa Noto Serif Bold e Droid Sans Mono, a seconda dello stile.
- Testo che sembra sottile: aumenta il peso del font (+0,5); il contrasto gamma non oltre il
  secondo livello, che introduce aliasing (`docs/04`).

## Stili

| Stile | LibriMela | Tascabile |
|---|---|---|
| Mela | l'unico oggi, senza scelta | id `libreria` («Mela», A), predefinito; anche dentro LibriMela |
| Scaffale, Indice | — | B e C, in `ui/style.lua` |
| Kindle | deciso, da fare | deciso, da fare |

In Tascabile lo **stile** decide la forma (font, pulsanti, barra, griglia) e il **tema** decide i
colori; scegliere uno stile propone un tema. Il Kindle va definito una volta nella UI API di
LibriMela (D80), dopo il modulo unico. Per il contratto, vedi skill `koreader-plugin-integration`.

## Resoconto di una modifica visiva

Per ogni modifica che si vede, scrivi in quali stili e su quali risoluzioni l'hai guardata, se a
colori, in bianco e nero o di notte, e che cosa resta da guardare sul Kindle. Tascabile chiede la prova in tutti e tre gli stili, su Colorsoft e Paperwhite, a colori e in
bianco e nero (`AGENTS.md`). Per i livelli di prova e gli emulatori, vedi skill
`koreader-emulator-testing`.

## Dove leggere il resto

- `references/procedure.md`: passi per cambiare un colore, scegliere un refresh, rendere
  qualcosa dipendente dal colore, far entrare una schermata, preparare un confronto per l'utente,
  impostare lo stile Kindle.
- `references/riferimenti.md`: file e simboli con le righe, la palette Kindle B, le palette di
  oggi, la semantica dei refresh di KOReader, la matrice dei dispositivi, le insidie note.
