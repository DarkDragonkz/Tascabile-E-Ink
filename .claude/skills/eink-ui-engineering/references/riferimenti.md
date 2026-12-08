# Riferimenti tecnici: interfaccia e-ink

Verificato su LibriMela `2ade17c`, Tascabile `e70b214`, KOReader v2026.07.2.

Percorsi di LibriMela relativi a `src/koreader/plugins/librimela.koplugin/`; di Tascabile relativi
a `tascabile.koplugin/tascabile/`; di KOReader relativi all'albero dei sorgenti. Test (`tests/`,
`tools/`), script e documenti sono relativi alla radice del repository.

## Documenti di design

| Documento | Cosa contiene | Attenzione |
|---|---|---|
| LibriMela `docs/03-design-system.md` | principi, temi di lettura, misura del lampeggio sul Colorsoft, Seppia a luce calda, evidenziazioni, spaziature, componenti condivisi di LibriMela 4 | §3: l'accento è un punto aperto (`#FF9500` di Apple Books o `#E8590C` del codice) |
| LibriMela `docs/04-tipografia.md` | font inclusi (OFL), profili del libro, consigli e-ink | |
| LibriMela `docs/08-matrice-compatibilita.md` | dispositivi e schermo provati, con il livello di prova | solo Colorsoft e PW5 |
| LibriMela `docs/development/DECISIONS.md` | D36, D37, D45, D56, D57, D60, D62 (aspetto); D80–D85 (decisioni dell'08/12/2026) | |
| Tascabile `docs/DESIGN.md` | stili, principi e-ink, palette dei temi, tipografia, componenti, wireframe | **in parte superato:** chiama lo stile A «Libreria» con il tema Paper e la tabella delle palette non ha Mela. Fanno fede `ui/style.lua` e `ui/theme.lua` |
| Tascabile `docs/development/CHECKPOINT.md`, «Decisioni di design» | Mela = stile A, colore di richiamo, coerenza voluta con LibriMela | |
| Tascabile `docs/development/NEXT_TASKS.md` | §1 matrice dei dispositivi, §2 stile Kindle, §3 accento | |

## Palette B «Kindle morbido» (D85): decisa, non implementata

Valori sulla scala a 16 livelli. Nessun accento. Copertine a colori sul Colorsoft. Ruoli uniti
dalla tabella di D85 e da quella di Tascabile `NEXT_TASKS.md` §2 (stessi valori).

| Ruolo | Valore |
|---|---|
| Sfondo | `#FFFFFF` |
| Superfici (schede, fondi dei campi) | `#EEEEEE` |
| Separatori e bordi | `#AAAAAA` |
| Binario (barre, segmentati, interruttori spenti) | `#DDDDDD` |
| Testo primario | `#000000` |
| Testo secondario | `#666666` |
| Testo terziario, segnaposto, disabilitato | `#999999` |
| Selezione, elemento attivo | `#333333`, testo bianco |
| Avanzamento | `#333333` su `#DDDDDD` |

Scelta dall'utente fra tre varianti provate nell'emulatore (A essenziale, B morbida, C Mela
arrotondata). Le foto del confronto non sono nei repository. Motivo concreto: con Mela le righe
`#D6D6D6`/`#E2E2E2` sul bianco sono quasi invisibili (contrasto 1,3–1,5:1) e le schede `#F2F2F2`
velano lo sfondo (LibriMela `NEXT_TASKS.md`, punto 6).

## Palette e token di oggi

### LibriMela

| Simbolo | File:riga | Contenuto |
|---|---|---|
| `UI.COLOR` | `librimela/ui.lua:57` | `ink`, `text2`, `fill`, `card`, `border`, `rule` |
| `UI.SIZE` | `librimela/ui.lua:65` | misure logiche dei componenti |
| `UI.px` | `librimela/ui.lua:67` | `Screen:scaleBySize` |
| `UI.ACCENT`, `UI.TRACK` | `librimela/ui.lua:77-78` | arancio `#E8590C`, binario `#D2D2D2` |
| `UI.paintHex` | `librimela/ui.lua:92` | `nil` in grigi; colore cromatico invertito di notte |
| `UI.colorOn` | `librimela/ui.lua:98` | helper del bianco e nero |
| `UI.accent` | `librimela/ui.lua:106` | accento da dipingere oppure `nil` (allora inchiostro) |
| `W.C`, `W.px` | `librimela/standalone/widgets.lua:33`, `:40` | palette delle schermate autonome |
| `W.HEAT`, `W.HEAT_COLOR`, `W.CHART_COLOR`, `W.CHART_GREY` | `librimela/standalone/widgets.lua:460-466` | grafici, arancio solo a colori |
| `W.colorOn` | `librimela/standalone/widgets.lua:468` | delega a `UI.colorOn` |
| `W.fill` | `librimela/standalone/widgets.lua:478` | rettangolo pieno: `paintRectRGB32` a colori |
| `TMR.COLOR` | `librimela/touch_menu.lua:49` | menu di KOReader ridisegnati |
| `API.COLORS`, `API.FONT_SIZES`, `API.LENGTHS` | `librimela/integration/ui.lua:56`, `:63`, `:65` | token della UI API |
| `API.tokens` | `librimela/integration/ui.lua:75` | token passati agli ospiti, con `colors.highlight = UI.ACCENT` |
| `Data.colorOn` | `librimela/standalone/data.lua:182` | copia del controllo del colore |
| `C.canFullColor` | `librimela/comics.lua:131` | dithering hardware più colore acceso |
| `Typo.fontFile` | `librimela/typography.lua:92` | file di un font incluso |

Nel codice di `librimela/` ci sono 157 colori esadecimali scritti nei file, su 90 righe (50 valori
distinti, commenti compresi). Fuori scala, per
esempio: `#EFEFEF`, `#E2E2E2`, `#BDBDBD`, `#D6D6D6`, `#F2F2F2`, `#CFCFCF`, `#6B6B6B`, `#1C1C1C`.

### Tascabile

| Simbolo | File:riga | Contenuto |
|---|---|---|
| `Theme.PALETTES` | `ui/theme.lua:22` | `mela`, `paper`, `bianco`, `contrast`, `simpleui`, `librimela`, `dark`; chiavi `bg`, `surface`, `card`, `text`, `text2`, `accent`, `on_accent`, `separator`, `border`, `track` |
| `Theme.ORDER` | `ui/theme.lua:76` | temi sceglibili dall'utente |
| `Theme.HIGHLIGHT`, `Theme.HIGHLIGHTS` | `ui/theme.lua:82-83` | colore di richiamo per tema (`#E8590C` per Mela) |
| `Theme.highlight_color` | `ui/theme.lua:96` | `nil` in bianco e nero (allora inchiostro) |
| `Theme.luminance`, `Theme.contrast_ratio` | `ui/theme.lua:105`, `:111` | BT.601 come KOReader; contrasto WCAG |
| `Theme.new` | `ui/theme.lua:139` | tema pronto: testo sempre in grigio, notte = Scuro invertito |
| `Theme.screen_color`, `Theme.use_color` | `ui/theme.lua:177`, `:185` | helper unico del bianco e nero |
| `Style.DEFS`, `Style.ORDER`, `Style.DEFAULT` | `ui/style.lua:32`, `:94`, `:95` | stili `libreria` (Mela), `scaffale`, `indice`; interni `simpleui`, `librimela` |
| `C.px` | `ui/components.lua:36` | `Screen:scaleBySize` |
| `C.tint` | `ui/components.lua:352` | tinta con `colorblitFromRGB32` |
| `color_mode` | `storage/settings.lua:15` | `auto` oppure `gray` |

### Controlli nei test

| Plugin | Dove | Cosa |
|---|---|---|
| Tascabile | `tests/test_ui_smoke.lua:716-718` | contrasto: testo ≥ 7:1, testo secondario ≥ 4,5:1, pulsante principale ≥ 3:1 |
| Tascabile | `tests/test_ui_smoke.lua:1021` | sfondi, superfici, testi e separatori in grigi neutri |
| Tascabile | `tests/test_ui_smoke.lua:840-841` | tre stili × 1264×1680 e 1072×1448, a colori e in bianco e nero |
| LibriMela | `tools/test_standalone.lua:2544-2560` | `W.colorOn`, scale dei grafici con e senza `isColorEnabled` |

`assert_fits` e lo stub di KOReader (risoluzione, `S.COLOR`): vedi skill
`koreader-emulator-testing`.

## Refresh

### KOReader (`frontend/ui/uimanager.lua`)

| Simbolo | Riga | Cosa fa |
|---|---|---|
| `DEFAULT_FULL_REFRESH_COUNT` | 17 | 6 |
| spiegazione dei tipi di refresh | 477-520 | quando usare ciascuno; il quarto argomento è il suggerimento di dithering |
| `UIManager:setDirty(widget, refreshtype, refreshregion, refreshdither)` | 581 | `widget` di finestra, `"all"` o `nil`; `refreshtype` anche come funzione |
| `UIManager:setRefreshRate(rate, night_rate)` | 718 | imposta `FULL_REFRESH_COUNT` e salva `full_refresh_count` e `night_full_refresh_count` |
| `refresh_modes` | 1060 | ordine per fondere due richieste: `a2` < `fast` < `ui` < `partial` < `[ui]` < `[partial]` < `flashui` < `flashpartial` < `full` |
| `UIManager:_refresh` | 1122 | un `"full"` senza regione azzera il contatore |
| `avoid_flashing_ui` | 1141 | impostazione dell'utente: `flashui` → `ui`, `flashpartial` → `partial`, `partial` con regione → `ui` |
| promozione | 1163-1175 | il contatore conta i `"partial"` modulo N (`FULL_REFRESH_COUNT`) e promuove quando arriva a N-1. Dopo un azzeramento il primo lampo cade al (N-1)-esimo `"partial"`, poi uno ogni N. Senza regione la promozione è `"full"`, con una regione è `"flashui"`. Solo un `"full"` senza regione azzera il contatore (riga 1135) |

`FULL_REFRESH_COUNT` viene da `full_refresh_count`, o da `night_full_refresh_count` di notte, nelle
impostazioni globali. Quindi anche i `"partial"` con regione di Tascabile contano nel contatore di
KOReader, oltre che nel proprio (lettura del sorgente, non osservato sul Kindle).

### LibriMela

| Dove | Riga | Refresh |
|---|---|---|
| `Home:refresh`, `Home:onShow` (`standalone/home.lua`) | 350, 355 | `"ui"` / `"flashui"`, dithering con immagini o colori; stesso schema in `library.lua`, `history.lua`, `booklist.lua`, `insights.lua`, `more.lua`, `search.lua`, `updates.lua` |
| `reader_tab.lua` | 686-690 | tendina: `"flashui"` la prima volta, poi `"ui"` |
| `sheet.lua`, `panel.lua` | 134-138, 172; 277-304 | `"ui"` sulla zona del foglio o del pannello |
| `Themes.refresh`, `Themes.disableNow` (`themes.lua`) | 220, 377 | `"full"` dopo un cambio di tema |
| `C.installRefresh` (`comics.lua`) | 85-99 | `"full"` alla prima pittura di una pagina di fumetto, solo con l'opzione `comic_color_refresh`, `hasKaleidoWfm`, colore acceso, dithering e `refresh_on_pages_with_images` spento |
| `X.SCREEN_PROFILES` (`extras.lua`) | 43-51, 80-84 | profili del lettore: Pulito 4/3, **Bilanciato 8/6** (predefinito), Minimo 12/8 pagine (giorno/notte). Li applica `UIManager:setRefreshRate(day, night)`, cioè `full_refresh_count` globale: vale anche per le schermate degli altri plugin |

### Tascabile (`ui/app.lua`)

| Simbolo | Riga | Refresh |
|---|---|---|
| `App:refresh(mode)` | 393 | `nil` → `"ui"`; `"flip"` → `"partial"`, e `"full"` ogni `full_refresh_every`; `"full"` → `"full"` e contatore a zero. Dentro SimpleUI o LibriMela la regione è tutto lo schermo |
| `App:refresh_region` | 420 | `"ui"` sulla zona di un widget |
| `App:refresh_soon` | 437 | raggruppa le copertine in arrivo: un ridisegno dopo 0,8 s |
| `App:show`, `App:close` | 566, 633 | `"full"` |
| `App:set_theme`, `App:set_style`, `App:set_color_mode` | 195, 204, 217 | `"full"` |
| `full_refresh_every` | `storage/settings.lua:27` | 6; scelte 1, 3, 6, 10, Mai in `ui/screens/more.lua:319-320` |

## Colore: KOReader

| Simbolo | File:riga | Cosa fa |
|---|---|---|
| `hasColorScreen = no` | `frontend/device/generic/device.lua:122` | predefinito: bianco e nero |
| `screen.isColorScreen`, `screen.isColorEnabled` | `frontend/device/generic/device.lua:264-271` | `isColorEnabled` legge `color_rendering`, altrimenti vale `isColorScreen` |
| `hasColorScreen = yes` | `frontend/device/sdl/device.lua:83` | l'emulatore è sempre a colori |
| `dither_o8x8` | `base/ffi/blitbuffer.lua:243` | dithering a 16 livelli (passi di 0x11) |
| `BB_mt.__index:paintRectRGB32` | `base/ffi/blitbuffer.lua:1827` | rettangolo a colori |
| `BB.gray(level)` | `base/ffi/blitbuffer.lua:2639` | 0 = bianco, 1 = nero |
| `BB.COLOR_WHITE` … `BB.COLOR_BLACK` | `base/ffi/blitbuffer.lua:2710-2725` | 16 grigi da `0xFF` a `0x00` |

La riduzione a 16 livelli sul pannello la fa il controller e-ink: non è nel sorgente di KOReader,
quindi è da verificare. Un valore sulla scala arriva al pannello senza arrotondamenti.

## Dispositivi

| Dispositivo | Classe KOReader (`frontend/device/kindle/device.lua`) | Risoluzione | Colore | dpi |
|---|---|---|---|---|
| Colorsoft | `KindleColorSoft` (1204), `hasColorScreen`, `canHWDither` | **da unificare:** 1272×1696 (LibriMela `tools/emulatore.sh`, dal `crash.log`; Tascabile `scripts/emu-iso.sh`) oppure 1264×1680 (Tascabile `scripts/emulatore.sh`, stub dei test, `docs/DESIGN.md`) | sì | 300 |
| Paperwhite 3 | `KindlePaperWhite3` | 1072×1448 (solo Tascabile `scripts/emulatore.sh`) | no | 300 |
| Paperwhite 4 | `KindlePaperWhite4` | 1072×1448 (come sopra) | no | 300 |
| Paperwhite 5 | `KindlePaperWhite5`, `KindlePaperWhite5SE` | 1236×1648 (script dei due repo; commento in `device.lua:797`) | no | 300 |
| Paperwhite 2024 | da verificare: forse `KindlePaperWhite6` (1129) | da verificare | no | da verificare (300 se è `KindlePaperWhite6`) |

KOReader non scrive le risoluzioni nelle classi: le legge dal framebuffer. La matrice unica è un
lavoro aperto in tutti e due i `NEXT_TASKS.md`. Dove compaiono oggi: Colorsoft nell'emulatore e
sul Kindle; PW5 come risoluzione nell'emulatore (`docs/08-matrice-compatibilita.md`); 1072×1448 nei
test di Tascabile (`tests/test_ui_smoke.lua`) e in `scripts/emulatore.sh`. Nessun Paperwhite vero
è stato provato (LibriMela `KNOWN_LIMITATIONS.md` K-05, Tascabile K9).

## Insidie note

- **Colori e `nil`:** confronto di un colore con `nil` (D62): vedi skill `luajit-performance`.
- **Colori ridotti a grigio:** `paintRect` e gli sfondi dei `FrameContainer` dipingono il grigio
  del colore. Per l'arancio: `W.fill` o `UI.Track` in LibriMela, `C.tint` in Tascabile.
- **Icone di notte:** invertire un'icona con `ImageWidget.invert` inverte anche il suo riquadro.
  Gli interruttori accesi di LibriMela hanno varianti bianche `-on.svg` (D37).
- **Libre Baskerville:** il file corsivo upstream si registra come Regular ed è stato tolto
  (`docs/04-tipografia.md`).
- **Accento in bianco e nero:** diventa inchiostro nero in tutti e due i plugin. È la scelta
  dell'utente dell'08/12/2026, che ha aggiornato D81 (prima diceva «grigio scuro»).
