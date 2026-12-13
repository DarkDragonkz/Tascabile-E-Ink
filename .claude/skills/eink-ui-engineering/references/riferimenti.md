# Riferimenti tecnici: interfaccia e-ink

Verificato su LibriMela `ed65ddf` (4.10.33; 4.10.34 in corso), Tascabile `46dd66c` (0.40.4),
KOReader v2026.07.2.

Percorsi di LibriMela relativi a `src/koreader/plugins/librimela.koplugin/`; di Tascabile relativi
a `tascabile.koplugin/tascabile/`; di KOReader relativi all'albero dei sorgenti. Test (`tests/`,
`tools/`), script e documenti sono relativi alla radice del repository. Nei due plugin si citano
file e simbolo, non la riga: le righe cambiano a ogni release. Le righe di KOReader valgono per la
versione qui sopra.

## Documenti di design

| Documento | Cosa contiene | Attenzione |
|---|---|---|
| LibriMela `docs/03-design-system.md` | principi, temi di lettura, misura del lampeggio sul Colorsoft, Seppia a luce calda, evidenziazioni, spaziature, componenti condivisi di LibriMela 4 | §3: l'accento è un punto aperto (`#FF9500` di Apple Books o `#E8590C` del codice) |
| LibriMela `docs/04-tipografia.md` | font inclusi (OFL), profili del libro, consigli e-ink | |
| LibriMela `docs/08-matrice-compatibilita.md` | dispositivi e schermo provati, con il livello di prova; riga della Correzione colori | solo Colorsoft e PW5 |
| LibriMela `docs/development/DECISIONS.md` | D36, D37, D45, D56, D57, D60, D62 (aspetto); D80–D85 (decisioni dell'08/12/2026); D90 (Correzione colori) | D80 dice ancora «in Tascabile restano anche gli altri stili»: superata dalla 0.40.0 di Tascabile |
| LibriMela `docs/development/KNOWN_LIMITATIONS.md` | L-05 (Correzione colori), K-05 e K-13 (Paperwhite non provato) | |
| Tascabile `docs/DESIGN.md` | stile Mela, principi e-ink, palette, tipografia, componenti | allineato alla 0.40.0 |
| Tascabile `docs/development/CHECKPOINT.md`, «Decisioni di design» | Mela unico stile e tema, notte = inversione, colore di richiamo, coerenza voluta con LibriMela | |
| Tascabile `docs/development/NEXT_TASKS.md` | §1 matrice dei dispositivi, §2 stile Kindle (lo fa LibriMela), §3 accento | |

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

| Simbolo | File | Contenuto |
|---|---|---|
| `UI.COLOR`, `UI.SIZE`, `UI.px` | `librimela/ui.lua` | `ink`, `text2`, `fill`, `card`, `border`, `rule`; misure logiche; `Screen:scaleBySize` |
| `UI.ACCENT`, `UI.TRACK` | `librimela/ui.lua` | arancio `#E8590C`, binario `#D2D2D2` |
| `UI.paintHex` | `librimela/ui.lua` | `nil` in grigi; colore cromatico invertito di notte |
| `UI.colorOn` | `librimela/ui.lua` | helper del bianco e nero |
| `UI.dither`, `UI.refresh` | `librimela/ui.lua` | la regola unica di dithering e refresh delle schermate (4.10.19) |
| `UI.accent` | `librimela/ui.lua` | accento da dipingere oppure `nil` (allora inchiostro) |
| `W.C`, `W.px` | `librimela/standalone/widgets.lua` | palette delle schermate autonome |
| `W.HEAT`, `W.HEAT_COLOR`, `W.CHART_COLOR`, `W.CHART_GREY` | `librimela/standalone/widgets.lua` | grafici, arancio solo a colori |
| `W.colorOn`, `W.fill` | `librimela/standalone/widgets.lua` | delega a `UI.colorOn`; rettangolo pieno, `paintRectRGB32` a colori |
| `TMR.COLOR` | `librimela/touch_menu.lua` | menu di KOReader ridisegnati |
| `API.COLORS`, `API.FONT_SIZES`, `API.LENGTHS` | `librimela/integration/ui.lua` | token della UI API |
| `API.tokens` | `librimela/integration/ui.lua` | token passati agli ospiti, con `colors.highlight = UI.ACCENT` |
| `Data.colorOn` | `librimela/standalone/data.lua` | copia del controllo del colore (delega a `UI.colorOn`) |
| `C.canFullColor` | `librimela/comics.lua` | dithering hardware più colore acceso |
| `Typo.fontFile` | `librimela/typography.lua` | file di un font incluso |

Nel codice di `librimela/` ci sono 145 colori esadecimali scritti nei file, su 80 righe (50 valori
distinti, commenti compresi). Fuori scala, per
esempio: `#EFEFEF`, `#E2E2E2`, `#BDBDBD`, `#D6D6D6`, `#F2F2F2`, `#CFCFCF`, `#6B6B6B`, `#1C1C1C`.

### Tascabile

| Simbolo | File | Contenuto |
|---|---|---|
| `Theme.PALETTES` | `ui/theme.lua` | `mela` e `librimela` (riempita dai token di LibriMela); chiavi `bg`, `surface`, `card`, `text`, `text2`, `accent`, `on_accent`, `separator`, `border`, `track` |
| `Theme.ORDER` | `ui/theme.lua` | solo `mela` |
| `Theme.HIGHLIGHT`, `Theme.HIGHLIGHTS` | `ui/theme.lua` | colore di richiamo `#E8590C` per `mela` e `librimela` |
| `Theme.highlight_color` | `ui/theme.lua` | `nil` in bianco e nero (allora inchiostro); già invertito di notte |
| `Theme.luminance`, `Theme.contrast_ratio` | `ui/theme.lua` | BT.601 come KOReader; contrasto WCAG |
| `Theme.new` | `ui/theme.lua` | tema pronto: testo sempre in grigio, palette chiara; un nome sconosciuto vale `mela` |
| `Theme.screen_color`, `Theme.use_color` | `ui/theme.lua` | helper unico del bianco e nero |
| `Style.DEFS`, `Style.DEFAULT`, `Style.get` | `ui/style.lua` | `libreria` (Mela da solo) e `librimela` (dentro LibriMela); un id sconosciuto vale `libreria` |
| `App:_load_theme` | `ui/app.lua` | dentro LibriMela palette, raggio, margine, accento e titoli dai token; notte = `Screen.night_mode` |
| `M.palette`, `M.highlight`, `M.title_font` | `ui/librimela.lua` | token → palette, arancio e `highlight_on`, carattere dei titoli |
| `C.px`, `C.tint` | `ui/components.lua` | `Screen:scaleBySize`; tinta con `colorblitFromRGB32` |
| `color_mode`, `theme`, `style` | `storage/settings.lua`, `Settings.DEFAULTS` | `color_mode` `auto` oppure `gray`; `theme` e `style` non si usano più ma restano nel file |

### Controlli nei test

| Plugin | Dove | Cosa |
|---|---|---|
| Tascabile | `tests/test_ui_smoke.lua`, «tema: contrasto del testo sufficiente in tutti i temi» | per ogni palette: testo ≥ 7:1, testo secondario ≥ 4,5:1, pulsante principale ≥ 3:1 |
| Tascabile | `tests/test_ui_smoke.lua`, «tema: niente seppia (v0.8.2): grigi neutri…» | sfondi, superfici, testi e separatori in grigi neutri |
| Tascabile | `tests/test_ui_smoke.lua`, «UI: Mela × Colorsoft e Paperwhite, a colori e in bianco e nero…» | 1264×1680 e 1072×1448, a colori e in bianco e nero |
| LibriMela | `tools/test_standalone.lua`, controlli «no colour API: greys» e «colour rendering on: orange scale» | `W.colorOn`, scale dei grafici con e senza `isColorEnabled` |

`assert_fits` e lo stub di KOReader (risoluzione, `S.COLOR`): vedi skill
`koreader-emulator-testing`.

## Correzione colori

Le soglie del riconoscimento non sono qui di proposito: cambiano spesso (4.10.29-4.10.34). Leggile
in `librimela/colorfix.lua` e in D90, L-05 e `CHANGELOG.md`.

| Cosa | Dove |
|---|---|
| Livelli e predefinito | `CF.LEVELS`, `CF.DEFAULT = "medium"`, impostazione `color_fix` (`librimela/colorfix.lua`) |
| Lettore: saturazione, verdetto per pagina, waveform e lampo | `CF.install`, `CF.isColorBB` (`colorfix.lua`); installato in `main.lua` per i documenti a pagine, accanto a `Comics.installRefresh` |
| Scelta fatta a mano nel libro (vince) | `CF.noteChoice`, `CF.handChosen`; chiave del libro `librimela_color_choice` |
| «Questo libro» (4.10.34) | `CF.bookMode`, `CF.setBookMode`; chiave del libro `librimela_color_book` |
| Lampo a colori sulle pagine | anche con l'opzione `comic_color_refresh` («Colori pieni: refresh completo a ogni pagina») |
| Schermate con copertine | `CF.refreshMode`, `CF.saturate`; `UI.refresh` con `page_change` |
| UI API MINOR 7 | `API.colorFix`, `API.saturate`, `API.refreshMode`; `on_refresh` al cambio di livello (`API._hostChanged`), in `integration/ui.lua`; documento: `UI_API.md`, «Aggiunte della MINOR 7» |
| Tascabile | `M.color_level`, `M.saturate`, `M.refresh_mode` (`ui/librimela.lua`); usati in `App:rebuild` (copertine, livello nella chiave della cache) e in `App:refresh("page")` |
| Test | LibriMela `tools/test_librimela.lua`, `tools/test_standalone.lua`; Tascabile `tests/test_ui_smoke.lua`, test «0.38.0»…«0.38.3» |
| Simulazione dello schermo (solo sviluppo, mai nello zip) | `tools/colorsoft_sim/` (modello del pannello, waveform, `boot.lua`), avvio con `COLORSOFT_SIM=1 tools/emulatore.sh start`; test `tools/test_colorsoft_sim.lua`; libri sintetici `tools/colorsoft_sim/manga_sintetici.py` |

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
impostazioni globali. Quindi anche i `"partial"` di Tascabile contano nel contatore di
KOReader, oltre che nel proprio (lettura del sorgente, non osservato sul Kindle).

### LibriMela

| Dove | Refresh |
|---|---|
| `UI.refresh` (`librimela/ui.lua`), usato da `home.lua`, `library.lua`, `history.lua`, `booklist.lua`, `insights.lua`, `more.lua`, `search.lua`, `updates.lua` in `standalone/` | `"flashui"` in `onShow`, `"ui"` per i ridisegni, dithering con `UI.dither`; a Forte il cambio pagina con copertine (`_page_change`) diventa `"flashui"` |
| `reader_tab.lua` (tendina) | `"flashui"` la prima volta, poi `"ui"` |
| `sheet.lua`, `panel.lua` | `"ui"` sulla zona del foglio o del pannello |
| `Themes.refresh`, `Themes.disableNow` (`themes.lua`) | `"full"` dopo un cambio di tema |
| `C.installRefresh` (`comics.lua`) | `"full"` alla prima pittura di una pagina di fumetto con «Colori pieni»: opzione `comic_color_refresh`, `hasKaleidoWfm`, dithering del documento, colore acceso |
| `CF.install` (`colorfix.lua`) | `"full"` all'arrivo su una pagina a colori, da Media (con `comic_color_refresh`) |
| `X.SCREEN_PROFILES` (`extras.lua`) | profili del lettore: Pulito 4/3, **Bilanciato 8/6** (predefinito, `X.DEFAULT_SCREEN_PROFILE`), Minimo 12/8 pagine (giorno/notte). Li applica `UIManager:setRefreshRate(day, night)`, cioè `full_refresh_count` globale: vale anche per le schermate degli altri plugin |

### Tascabile (`ui/app.lua`)

| Simbolo | Refresh |
|---|---|
| `App:refresh(mode)` | `nil` → `"ui"`; `"flip"` e `"page"` → `"partial"`, e `"full"` ogni `full_refresh_every`; `"page"` a Forte, con copertine e colori, → `"flashui"` (`M.refresh_mode`); `"full"` → `"full"` e contatore a zero. Dentro LibriMela la regione è tutto lo schermo |
| `App:refresh_region` | `"ui"` sulla zona di un widget (dentro LibriMela: tutto) |
| `App:refresh_soon` | raggruppa le copertine in arrivo: un ridisegno dopo 0,8 s |
| `App:show`, `App:close` | `"full"` |
| `App:set_color_mode`, `on_refresh` di `App:_attach_librimela` | `"full"` |
| `full_refresh_every` | 6 (`Settings.DEFAULTS`); scelte 1, 3, 6, 10, Mai in Altro › Aspetto (`ui/screens/more.lua`) |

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
| Colorsoft | `KindleColorSoft` (1204), `hasColorScreen`, `canHWDither` | **da unificare:** 1272×1696 (LibriMela `tools/emulatore.sh`, dal `crash.log`, e `docs/08`; Tascabile `scripts/emu-iso.sh`) oppure 1264×1680 (Tascabile `scripts/emulatore.sh`, stub dei test, `docs/DESIGN.md`) | sì | 300 |
| Paperwhite 3 | `KindlePaperWhite3` | 1072×1448 (Tascabile `scripts/emulatore.sh` e stub dei test) | no | 300 |
| Paperwhite 4 | `KindlePaperWhite4` | 1072×1448 (come sopra) | no | 300 |
| Paperwhite 5 | `KindlePaperWhite5`, `KindlePaperWhite5SE` | 1236×1648 (script dei due repo; commento in `device.lua:797`) | no | 300 |
| Paperwhite 2024 | da verificare: forse `KindlePaperWhite6` (1129) | da verificare | no | da verificare (300 se è `KindlePaperWhite6`) |

KOReader non scrive le risoluzioni nelle classi: le legge dal framebuffer. La matrice unica è un
lavoro aperto in tutti e due i `NEXT_TASKS.md` (LibriMela punto 4, Tascabile §1). Dove compaiono
oggi: Colorsoft nell'emulatore e sul Kindle; PW5 come risoluzione nell'emulatore
(`docs/08-matrice-compatibilita.md`); 1072×1448 nei test di Tascabile (`tests/test_ui_smoke.lua`) e
in `scripts/emulatore.sh`. Nessun Paperwhite vero è stato provato (LibriMela `KNOWN_LIMITATIONS.md`
K-05, Tascabile K9).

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
- **Stili e temi vecchi di Tascabile:** `theme` e `style` salvati prima della 0.40.0 restano nel
  file delle impostazioni e si leggono come Mela. Non cancellarli: una versione precedente li
  ritrova.
- **Copertine e Correzione colori:** in Tascabile il livello fa parte della chiave della cache
  delle copertine; una copertina grigia, o con «Colori: bianco e nero», non si satura mai.
