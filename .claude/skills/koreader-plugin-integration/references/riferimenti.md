Verificato su LibriMela `ed65ddf` (4.10.33; 4.10.34 in corso), Tascabile `46dd66c` (0.40.4), KOReader v2026.07.2

# Riferimenti: contratti fra LibriMela e Tascabile

Percorsi abbreviati: in LibriMela i moduli stanno in `src/koreader/plugins/librimela.koplugin/`,
in Tascabile in `tascabile.koplugin/`. I numeri di riga valgono per i commit qui sopra; per i
test, che cambiano spesso, si cita il nome della sezione o del test.

## Versioni attuali

| API | `API_VERSION` | `MINOR` | Dove nel codice |
|---|---|---|---|
| Content Provider API | 1 | 2 | `librimela/content/registry.lua:49` (`R.API_VERSION`) e `:265` (`R.MINOR`) |
| UI Integration API | 1 | 7 | `librimela/integration/ui.lua:24-32` |

SimpleUI non è più un canale: Tascabile si registra solo presso LibriMela (dalla 0.37.0).

## Storia delle MINOR

UI Integration API (`UI_API.md`; commento di `MINOR` in `integration/ui.lua:25-32`):

| MINOR | LibriMela | Aggiunte | Cancello in Tascabile |
|---|---|---|---|
| 1 | — | `on_refresh` in `attach` | nessuno: campo passato sempre |
| 2 | 4.0.0-alpha.13 | `largeTitle`, `groupCaption`, `searchField`, `group`, `segmented`, `roundButton`, `icon` nelle voci di `menu` | `M.blocks` |
| 3 | 4.1.0 | `switch`, `progressBar`, `emptyState`, `errorState`, `backButton`, `confirm`, `alert`, `toast`, `input`; `subtitle`/`switch` nelle righe; `count` di `roundButton` | `M.v13(name)` |
| 4 | 4.2.0 | `isTopDrawerGesture`, `openTopDrawer`, `enableTopDrawer`, `currentTab`; «Altro» porta sempre ad Altro di LibriMela | `M.v14(name)` |
| 5 | 4.10.0 | `colors.highlight` e `highlight_on` nei `tokens()`; `badge_outside` e conteggi stringa in `roundButton`; `checked` nelle voci di `menu` | `M.v15()` (solo booleano) |
| (nessuna) | 4.10.1 | icona `download`: si chiede a `iconFile("download")` | `M.LATER_ICONS`, `M.has_icon` |
| 6 | 4.10.14 | `available()`: mattoni disponibili anche dentro un libro; `active()` diventa falso nel lettore | `M.bricks_api()` (Tascabile 0.32.0): mattoni, `Sheet.menu`, icone, `v15`, `v17`; `attach` resta su `M.api()` |
| 7 | 4.10.28 | «Correzione colori»: `colorFix()`, `saturate(bb)`, `refreshMode(mode, has_images[, page_change])`; `on_refresh` anche al cambio di livello. `page_change` dalla 4.10.29 | `v17(name)` (locale), usato da `M.color_level`, `M.saturate`, `M.refresh_mode` (Tascabile 0.38.0) |

Content Provider API (`CONTENT_API.md`):

| MINOR | LibriMela | Aggiunte |
|---|---|---|
| assente (1.0) | 4.0.0-alpha | fornitore `id`, `label`, `items`, `open`, `actions`, `owns`, `menu`, `search_online`, `search_label`; voce `key`, `title`, `kind`, `caption`, `authors`, `cover_file`, `recent_time`, `added_time`, `unread`, `search_text`, `offline`. Aggiunti poi **senza** alzare la MINOR: `describe` (alpha.10, D30), `source` e `new_count` (D4.10, D66). `actions()` è ignorato dalla 4.10.25 (D89); Tascabile non lo dà più dalla 0.37.5 |
| 1 | 4.3.0 | `capabilities`, `item_actions`, `run`; voce `status`, `progress`, `storage`, `favorite` |
| 2 | 4.10.10 | voce `updated_time` |
| (nessuna) | 4.10.30 | fornitore `cover_dir`; un `cover_file` fuori da quella cartella o oltre 4 MB non si usa (`R.coverDir`, `R.coverOk`). Tascabile non dà `cover_dir`: vale la cartella predefinita `<impostazioni>/tascabile` |

## LibriMela: padrone di casa

| Cosa | File e simbolo |
|---|---|
| Caricamento dei due moduli prima degli altri plugin | `main.lua:44`, `:46` |
| Istanza di LibriMela passata all'API | `main.lua:285`, `API._setPlugin` |
| L'interfaccia di LibriMela è quella a schermo | `integration/ui.lua:58`, `API.active`; `:49`, `API.available` |
| Correzione colori per l'ospite | `integration/ui.lua:93` `API.colorFix`; `:102` `API.saturate`; `:113` `API.refreshMode` |
| Dati di stile | `integration/ui.lua:120`, `API.tokens` |
| Area dell'ospite | `integration/ui.lua:165`, `API.area` |
| Tocco su una scheda | `integration/ui.lua:178`, `API.tabAction` (pura); `:244`, `onTab` |
| Barre attorno all'ospite | `integration/ui.lua:325`, `API.attach` |
| Fine dell'ospite (involucro su `onCloseWidget` dell'istanza) | `integration/ui.lua:349`, `API._watch` |
| Notte o livello dei colori cambiati → `on_refresh` | `integration/ui.lua:366`, `API._hostChanged` |
| Foglio d'azioni | `integration/ui.lua:428`, `API.menu` |
| Mattoni protetti | `integration/ui.lua:448`, `build_piece` |
| Convalida del fornitore | `content/registry.lua:55`, `validate` |
| Registrazione (stesso `id` = sostituzione) | `content/registry.lua:72`, `R.register` |
| Voci in cache | `content/registry.lua:175`, `R.items` |
| File di un fornitore | `content/registry.lua:206`, `R.owner`; `:220`, `R.describe` |
| Cartella e controllo delle copertine | `content/registry.lua:120`, `R.coverDir`; `:160`, `R.coverOk` |
| Cache svuotata e ascoltatori | `content/registry.lua:235`, `R.changed` |
| Esecuzione di un'azione, una sola risposta | `content/registry.lua:414`, `R.run` |
| Azione con conferma nella Libreria | `standalone/nav.lua:312`, `Nav.runAction` |
| Riga di Tascabile in Altro › Aggiornamenti | `standalone/update_center.lua:77`; `standalone/updates.lua:94`, `Updates.WATCH_SECS` |
| Voce «Tascabile E-Ink» in Altro | `standalone/nav.lua:133`, `Nav.tascabileItem`; `:229`, `Nav.callable` |
| Capitolo precedente e successivo dei fumetti | `comics.lua:242`, `C.tascabile`; `:250`, `C.chapter` |
| Senza fornitore | nessun ripiego dalla 4.10.25 (D14 tolto, D89): i file di Tascabile compaiono come file normali |

## Tascabile: fornitore e ospite

| Cosa | File e simbolo |
|---|---|
| Registrazione presso LibriMela (dentro un `pcall`) | `main.lua:99-104` |
| Agganci per LibriMela | `main.lua:65` `onTascabileCheckUpdates`; `:72` `onTascabileOpenSettings`; `:79` `librimelaUpdateStatus` |
| Azioni del Dispatcher per i capitoli | `main.lua:179-180`; gestori `:560`, `:565`; file seguito `:327`, `Tascabile:tracking` |
| Ricerca del registro di LibriMela | `ui/librimela_library.lua:37`, `M.librimela_api` |
| «Da leggere», didascalia | `ui/librimela_library.lua:53`, `M.untouched`; `:60`, `M.caption` |
| Azioni dichiarate ed esecuzione | `ui/librimela_library.lua:242`, `M.item_actions`; `:313`, `M.run` |
| File di Tascabile per la tendina del lettore | `ui/librimela_library.lua:445`, `M.describe` |
| Fornitore unico, sempre 1.1 (righe 1.0 tolte nella 0.37.5) | `ui/librimela_library.lua:516`, `M.register` |
| Avviso di cambiamento a LibriMela | `ui/librimela_library.lua:557`, `M.changed`; `:565`, `M.changed_soon` |
| API di LibriMela utilizzabile ora | `ui/librimela.lua:26`, `M.api` |
| LibriMela acceso ma con un'API che Tascabile non sa usare | `ui/librimela.lua:42`, `M.refused` (0.40.4) |
| API per i mattoni | `ui/librimela.lua:55`, `M.bricks_api` |
| Involucro protetto | `ui/librimela.lua:83`, `M.safe` |
| Cancelli per MINOR | `ui/librimela.lua:99` `M.blocks`; `:112` `M.v13`; `:144` `M.v14`; `:154` `M.v15`; `:175` `v17` |
| Correzione colori | `ui/librimela.lua:183` `M.color_level`; `:197` `M.saturate`; `:207` `M.refresh_mode` |
| Scheda da accendere | `ui/librimela.lua:236`, `M.tab_for` |
| Token → palette, raggio, margine, carattere dei titoli | `ui/librimela.lua:243` `M.palette`; `:262` `M.card_radius`; `:270` `M.margin`; `:278` `M.title_font` |
| Integrazione della finestra | `ui/app.lua:82`, `App:_attach_librimela` |

## Chi protegge cosa

Chiamate di Tascabile verso LibriMela con `pcall` diretto, fuori da `M.safe`:

| Riga | Chiamata | Tabella usata |
|---|---|---|
| `ui/librimela.lua:30`, `:47` | `api.active` (`M.api`, `M.refused`) | API grezza |
| `ui/librimela.lua:61` | `api.available` o `api.active` (`M.bricks_api`) | API grezza |
| `ui/librimela.lua:132` | `api.iconFile` | API grezza |
| `ui/librimela.lua:186`, `:200`, `:210` | `api.colorFix`, `api.saturate`, `api.refreshMode` | API grezza |
| `ui/librimela.lua:221` | `api.enableTopDrawer` | già `M.safe` (doppia protezione) |
| `ui/librimela.lua:230` | `api.currentTab` | già `M.safe` (doppia protezione) |
| `ui/app.lua:87` | `api.attach` | API grezza |
| `ui/app.lua:104` | `api.setTab` | API grezza |
| `ui/app.lua:140` | `self.lm_api.tokens` | API grezza |
| `ui/app.lua:297` | `self.lm_api.update` | API grezza |
| `ui/sheet.lua:255` | `api.menu` | API grezza |

Funzioni della UI API **senza** `pcall` interno (lo dicono anche `UI_API.md`, «Versioni», e il
commento in testa a `integration/ui.lua`): `API.tokens` (`:120`), `API.area` (`:165`),
`API.iconFile` (`:151`), `API.active` (`:58`), `API.available` (`:49`) e `API.enableTopDrawer`
(`:222`). Tascabile le chiama dentro un `pcall` (tabella sopra); `area` non la chiama.

Callback dell'ospite chiamate da LibriMela:

| Callback | Protetta | Dove |
|---|---|---|
| `on_tab`, `on_reselect`, `close` | sì | `integration/ui.lua:249`, `:257`, `:259` |
| `on_refresh` | sì | `integration/ui.lua:370` |
| `on_tap`, `on_clear`, `callback`, `on_toggle`, `on_change`, `on_ok`, `on_done` dei mattoni e dei dialoghi | no: passano ai widget | `integration/ui.lua:448` e seguenti |
| `items`, `open`, `owns`, `describe`, `item_actions`, `run`, `capabilities`, `search_online` del fornitore | sì | `content/registry.lua:179`, `:252`, `:210`, `:223`, `:378`, `:429`, `:343`, `:460` |
| `done` di `run` | sì | `content/registry.lua:422` |
| `librimelaUpdateStatus` | sì | `standalone/update_center.lua:78` |

## Chi decide ogni campo

| Campo o comportamento | Lo decide | Lo mostra |
|---|---|---|
| didascalia (`caption`), «Da leggere» | Tascabile, `M.caption`, `M.untouched` | LibriMela, Libreria e Home |
| `status`, `progress`, `storage`, `unread` | Tascabile, `M.status`, `M.progress`, `M.storage`, `M.items` | LibriMela (righe, filtri, barra) |
| azioni del menu e loro conferma | Tascabile, `M.item_actions` (`confirm`, `destructive`) | LibriMela, `Nav.runAction`; le distruttive chiedono sempre conferma |
| quali file locali sono di Tascabile | Tascabile, `owns` (percorsi registrati in `library.paths` e file temporanei della lettura online) | LibriMela li esclude dalle sue liste |
| copertina di una voce | Tascabile, `cover_file` | LibriMela, solo se il file sta nella cartella delle copertine e non supera 4 MB |
| scheda accesa dentro LibriMela | Tascabile, da `host_origin` con `M.tab_for` | LibriMela, barra in basso |
| colori, caratteri, misure | LibriMela, `tokens()` | Tascabile, `M.palette` |
| livello di Correzione colori, saturazione, refresh a Forte | LibriMela, `colorFix`, `saturate`, `refreshMode` | Tascabile, copertine e cambio pagina delle sue schermate |
| ordine e filtri delle liste | LibriMela | — |

## Fatti di KOReader usati dal contratto

Righe, ordine di caricamento, `package.path` e `HandlerSandbox` del PluginLoader: vedi skill
`koreader-development`. Qui solo le conseguenze per il contratto:

| Fatto | Conseguenza |
|---|---|
| I `main.lua` dei plugin abilitati sono eseguiti tutti prima che si creino le istanze (`PluginLoader:loadPlugins`) | i due moduli dell'API, caricati in testa a `main.lua` di LibriMela, sono in `package.loaded` quando parte l'`init` di Tascabile |
| I metodi `on…` dei plugin diventano tabelle richiamabili (`HandlerSandbox`) | LibriMela riconosce gli agganci con `Nav.callable`; Tascabile assegna funzioni semplici in `init` (`main.lua`) |

## Test esistenti

LibriMela, `tools/test_standalone.lua`, sezioni:

| Sezione | Cosa copre |
|---|---|
| «Content Provider API: registry», «… lists» | registro, voci, liste |
| «Content API: describe» | `describe` |
| «Action sheet and UI Integration API (D4.5)» | foglio d'azioni, UI API; controlla `API.MINOR == 7` e `colorFix` |
| «Content Provider API 1.1: actions, status, storage» | azioni, stato, provenienza; controlla `R.MINOR == 2` |
| «Richieste 7-12 di Tascabile (UI API 1.5)» | MINOR 5 |
| «Icona download per Tascabile (4.10.1)» | `iconFile("download")` |
| «Cronologia: capitoli dei provider con il loro nome (4.10.2)» | `describe` in Cronologia |

Un altro controllo `R.MINOR == 2` sta nei test di «Aggiornati».

LibriMela, `tools/test_librimela.lua`: evento `TascabileNextChapter` e `C.tascabile` (cerca
«Tascabile's own event»).

Tascabile, `tests/test_librimela_library.lua`: finte API `fake_librimela` (MINOR 0, `:47`),
`fake_ext` (un registro come quello di SimpleUI, che deve restare ignorato, `:55`) e
`fake_librimela11` (`:529`); casi con `API_VERSION = 2`.

Tascabile, `tests/test_ui_smoke.lua`, test «LibriMela (UI Integration API 1)…», «LibriMela
1.2…», «LibriMela 1.1 o assente…», «LibriMela 1.3…», «LibriMela MINOR 6…», «LibriMela: un
errore dentro l'UI API ripiega…», «UI API 1.5…», «LibriMela 4.10.1: icona download…», «Task 8…
(token radius_card)», «0.38.0: copertine in cache saturate col livello di LibriMela…».
`tests/test_update.lua:297`: `librimelaUpdateStatus`.

## Registro delle voci comuni

`KNOWN_LIMITATIONS.md` di LibriMela, §5 «Voci condivise con Tascabile E-Ink»: ogni problema al
confine con esito, file e responsabile. Una voce nuova va lì, non in un documento di Tascabile.

## Dove i documenti non coincidono con il codice

| Documento | Dice | Il codice |
|---|---|---|
| `UI_API.md`, sezione «Tascabile» | schede «Libreria · Novità · Esplora · Altro», impostazioni «Stile senza LibriMela» e «Tema senza LibriMela» | dalla 0.40.0 Tascabile non ha Libreria, stili né temi propri; dentro LibriMela ha Esplora (con Novità) e «Impostazioni Tascabile» |
| `CONTENT_API.md`, apertura e sezione «Tascabile» | contratto uguale a quello di SimpleUI; Tascabile si registra presso «SimpleUI e/o LibriMela» | Tascabile si registra solo presso LibriMela dalla 0.37.0 |
| `CONTENT_API.md`, «API del registro» | un errore in `items`, `open`, `owns` o `actions` si registra | `actions` non si chiama più dalla 4.10.25 |
| `CONTENT_API.md`, normalizzazione | elenco delle funzioni del registro | manca `R.onDevice` (`content/registry.lua:319`) |
| principio 7 di questa skill | ogni aggiunta alza la MINOR | `describe`, `source`, `new_count` (D30, D66) e `cover_dir` (4.10.30) sono arrivati senza MINOR |
| commento di `standalone/updates.lua:9` | contratto di `librimelaUpdateStatus` in `CONTENT_API.md` | è descritto in `UI_API.md` |
