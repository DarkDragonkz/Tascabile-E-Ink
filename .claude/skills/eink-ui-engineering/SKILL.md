---
name: eink-ui-engineering
description: Aspetto e schermo e-ink di LibriMela e Tascabile E-Ink su Kindle Paperwhite e Colorsoft. Usala quando tocchi colori, grigi, palette o l'accento arancio; lo stile Mela (l'unico); spazi, misure o caratteri di una schermata; il refresh (`setDirty`, lampeggi, ghosting); la «Correzione colori» di LibriMela (saturazione, lampo a colori sul Colorsoft); il bianco e nero (`isColorEnabled`); quando qualcosa non entra nello schermo o cambia fra Paperwhite e Colorsoft. Vale anche per richieste brevi come «sistema il colore di…», «è troppo chiaro», «lampeggia», «sul Paperwhite non si legge».
---

# Interfaccia e-ink di LibriMela e Tascabile

Regole visive comuni ai due plugin. Il criterio che decide ogni scelta è la **leggibilità
e-ink**: testo nero pieno, pochi elementi, pochi flash. Dove i plugin divergono, segui quello che
stai toccando e non copiare la regola dell'altro senza chiedere.

## Gusti dell'utente (vincoli)

- **Apple Books è l'ispirazione; la leggibilità e-ink decide.** In conflitto vince il contrasto.
- **Un solo stile, Mela.** Tascabile si usa dentro LibriMela 4 e dalla 0.40.0 non ha stili né
  temi propri: Scaffale, Indice e i temi Paper, Bianco, Alto contrasto e Scuro sono stati tolti.
  Non reintrodurli (`AGENTS.md` di Tascabile).
- **Solo Mela, niente stili alternativi.** Lo stile «Kindle» (bianco, nero e grigi, D80 e D85)
  l'utente l'ha visto il 14/12/2026 e l'ha **scartato**. Non proporre altri stili, temi o
  palette alternative se l'utente non lo chiede. Per giudicare l'aspetto di oggi usa la skill
  `eink-visual-review`; per menu e percorsi, `eink-ux-audit`.
- **Accento arancio di Mela solo con i colori accesi** (Colorsoft); sul Paperwhite inchiostro
  nero (D81, aggiornata dall'utente l'08/12/2026).
- **Copertine a colori sul Colorsoft:** non si rendono grigie per ragioni di stile.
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
- **Notte = inversione di KOReader**, in tutti e due i plugin, anche in Tascabile senza LibriMela
  (dalla 0.40.0). Nessuna seconda tavolozza (D36, D45). I colori cromatici si dipingono già
  invertiti, così restano se stessi.

## Palette e grigi

- **Scala a 16 livelli.** Ogni grigio nuovo è un multiplo di `0x11` (`#000000` … `#FFFFFF`):
  KOReader ragiona a quei passi (`BB.COLOR_GRAY_*`, dithering a 16 livelli). Molti valori di Mela
  oggi sono fuori scala: un'occasione per arrotondarli, solo con l'accordo dell'utente.
- **Un solo posto per colori e misure: è deciso, non c'è ancora.** In LibriMela le palette sono
  quattro più molti colori letterali; Tascabile ha la sua copia di Mela. Il modulo unico è nel
  piano di LibriMela (`NEXT_TASKS.md`, punto 5), solo per Mela. Fino ad allora:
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
| Bianco e nero forzato dall'utente | solo «Resa dei colori» di KOReader | anche Altro › Aspetto › «Colori: bianco e nero» (`color_mode = "gray"`), che rende grigie pure le copertine |

L'emulatore si dichiara sempre a colori: il bianco e nero è solo simulato. La prova vera la fa
l'utente sul Paperwhite.

## Correzione colori (LibriMela)

Un'impostazione sola per i due plugin (D90): LibriMela › Schermo e refresh › «Correzione colori»,
con Spenta, Leggera, **Media** (predefinita, scelta dell'utente) e Forte. Vale solo su schermo a
colori.

- **Cosa fa, in generale:** rende più vivi i colori di copertine, fumetti e PDF. Da Media usa il
  waveform a colori del Colorsoft, con un lampo sulle pagine a colori. A Forte lampeggia a colori
  anche il cambio pagina delle schermate con copertine.
- **Si decide pagina per pagina:** una pagina in bianco e nero non lampeggia. Un libro con i
  colori scelti a mano resta com'è.
- **In corso una semplificazione** (4.10.34): riconoscimento prudente (nel dubbio la pagina è in
  bianco e nero) e «Questo libro: automatico / a colori / bianco e nero», salvato per libro.
- **Le soglie cambiano spesso:** non copiarle qui né in Tascabile. Fanno fede
  `librimela/colorfix.lua`, D90, L-05 di `KNOWN_LIMITATIONS.md` e il `CHANGELOG.md` di LibriMela.
- **Tascabile non ha regole sue:** legge livello, saturazione e refresh dalla UI API MINOR 7
  (`colorFix`, `saturate`, `refreshMode`; `on_refresh` al cambio di livello). Nei capitoli aperti
  da Tascabile la correzione la fa LibriMela.
- **Prova:** test e simulazione dello schermo Colorsoft nell'emulatore (`COLORSOFT_SIM=1`,
  `tools/colorsoft_sim/`). È una prova da emulatore: lampi e colori veri si giudicano sul Kindle.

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
| Apertura di una schermata | `"flashui"` in `onShow` (`UI.refresh`) | `"full"` in `App:show` |
| Ridisegno, filtro | `UI.refresh(self, "ui")`, dithering con `UI.dither` (copertine o colori) | `App:refresh()` (`"ui"`); `App:refresh("flip")`, cioè `"partial"`, con un `"full"` ogni `full_refresh_every` (6) |
| Cambio pagina di una schermata con copertine | `"ui"`; a Forte `"flashui"` (`page_change`) | `App:refresh("page")`: come `"flip"`, a Forte `"flashui"` se LibriMela lo dice |
| Cambio di tema, colori, notte | un `"full"` | `App:refresh("full")` (anche da `on_refresh`) |
| Altri `"full"` | pagina a colori di fumetti e PDF (Correzione colori da Media, o «Colori pieni») | chiusura della finestra |
| Dove si chiama `setDirty` | in ogni widget; le schermate passano da `UI.refresh` | solo in `App:refresh` e `App:refresh_region` (`refresh_soon` passa da `App:refresh`) |

Nel lettore il `"full"` periodico è di KOReader; LibriMela lo regola con i profili schermo di
`extras.lua`. Valori, file e regole di promozione: `references/riferimenti.md`.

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
  Literata; Tascabile usa Noto Serif Bold, e dentro LibriMela il carattere dei titoli dei suoi token.
- Testo che sembra sottile: aumenta il peso del font (+0,5); il contrasto gamma non oltre il
  secondo livello, che introduce aliasing (`docs/04`).

## Stili

| Stile | LibriMela | Tascabile |
|---|---|---|
| Mela | l'unico oggi, senza scelta | l'unico dalla 0.40.0: id `libreria` da solo, `librimela` dentro LibriMela (`ui/style.lua`) |

Mela è l'unico stile e resta tale. Lo stile «Kindle» (D80, palette B di D85) è stato scartato
dall'utente il 14/12/2026: non va fatto, e nessun altro stile va proposto senza una sua richiesta.

In Tascabile `ui/style.lua` tiene le due varianti di Mela (carattere dei titoli e barra delle
pagine) e `ui/theme.lua` le palette `mela` e `librimela` (dai token). `theme` e `style` salvati da
versioni precedenti restano nel file e si leggono come Mela. Per il contratto dei token, vedi skill
`koreader-plugin-integration`.

## Resoconto di una modifica visiva

Per ogni modifica che si vede, scrivi su quali risoluzioni l'hai guardata, se a colori, in bianco
e nero o di notte, con quale livello di Correzione colori se conta, e che cosa resta da guardare
sul Kindle. Tascabile chiede la prova dentro LibriMela (e, per Esplora e Altro, senza), su
Colorsoft e Paperwhite, a colori e in bianco e nero (`AGENTS.md`). Per i livelli di prova e gli
emulatori, vedi skill `koreader-emulator-testing`.

## Dove leggere il resto

- `references/procedure.md`: passi per cambiare un colore, scegliere un refresh, rendere
  qualcosa dipendente dal colore, far entrare una schermata, preparare un confronto per l'utente,
  toccare la Correzione colori.
- `references/riferimenti.md`: file e simboli, le palette di oggi, la
  Correzione colori, la semantica dei refresh di KOReader, la matrice dei dispositivi, le insidie
  note.
