Verificato su LibriMela `2ade17c`, Tascabile `e70b214`, KOReader v2026.07.2

# Riferimenti: contratti fra LibriMela e Tascabile

Percorsi abbreviati: in LibriMela i moduli stanno in `src/koreader/plugins/librimela.koplugin/`,
in Tascabile in `tascabile.koplugin/`. I numeri di riga valgono per i commit qui sopra.

## Versioni attuali

| API | `API_VERSION` | `MINOR` | Dove nel codice |
|---|---|---|---|
| Content Provider API | 1 | 2 | `librimela/content/registry.lua:46` e `:212` |
| UI Integration API | 1 | 5 | `librimela/integration/ui.lua:21-22` |
| Estensione di SimpleUI (stesso contratto della Content API) | 1 | — | `features/library/sui_external_content` (repository di SimpleUI, non letto qui) |

## Storia delle MINOR

UI Integration API (`UI_API.md`; commento di `API.MINOR` in `integration/ui.lua:22-27`):

| MINOR | LibriMela | Aggiunte | Cancello in Tascabile |
|---|---|---|---|
| 1 | — | `on_refresh` in `attach` | nessuno: campo passato sempre |
| 2 | 4.0.0-alpha.13 | `largeTitle`, `groupCaption`, `searchField`, `group`, `segmented`, `roundButton`, `icon` nelle voci di `menu` | `M.blocks` |
| 3 | 4.1.0 | `switch`, `progressBar`, `emptyState`, `errorState`, `backButton`, `confirm`, `alert`, `toast`, `input`; `subtitle`/`switch` nelle righe; `count` di `roundButton` | `M.v13(name)` |
| 4 | 4.2.0 | `isTopDrawerGesture`, `openTopDrawer`, `enableTopDrawer`, `currentTab`; «Altro» porta sempre ad Altro di LibriMela | `M.v14(name)` |
| 5 | 4.10.0 | `colors.highlight` e `highlight_on` nei `tokens()`; `badge_outside` e conteggi stringa in `roundButton`; `checked` nelle voci di `menu` | `M.v15()` (solo booleano) |
| (nessuna) | 4.10.1 | icona `download`: si chiede a `iconFile("download")` | `M.LATER_ICONS`, `M.has_icon` |
| 6 | 4.10.14 | `available()`: mattoni disponibili anche dentro un libro; `active()` diventa falso nel lettore | `M.bricks_api()` in `ui/librimela.lua:43` (Tascabile 0.32.0): mattoni, `Sheet.menu`, icone, `v15`; `attach` resta su `M.api()` |

Content Provider API (`CONTENT_API.md`):

| MINOR | LibriMela | Aggiunte |
|---|---|---|
| assente (1.0) | 4.0.0-alpha | fornitore `id`, `label`, `items`, `open`, `actions`, `owns`, `menu`, `search_online`, `search_label`; voce `key`, `title`, `kind`, `caption`, `authors`, `cover_file`, `recent_time`, `added_time`, `unread`, `search_text`, `offline`. Aggiunti poi **senza** alzare la MINOR: `describe` (alpha.10, D30), `source` e `new_count` (D4.10, D66) |
| 1 | 4.3.0 | `capabilities`, `item_actions`, `run`; voce `status`, `progress`, `storage`, `favorite` |
| 2 | 4.10.10 | voce `updated_time` |

## LibriMela: padrone di casa

| Cosa | File e simbolo |
|---|---|
| Caricamento dei due moduli prima degli altri plugin | `main.lua:44`, `:46` |
| Istanza di LibriMela passata all'API | `main.lua:306`, `API._setPlugin` |
| L'interfaccia di LibriMela è quella a schermo | `integration/ui.lua:41`, `API.active` |
| Dati di stile | `integration/ui.lua:75`, `API.tokens` |
| Area dell'ospite | `integration/ui.lua:120`, `API.area` |
| Tocco su una scheda | `integration/ui.lua:133`, `API.tabAction` (pura); `:199`, `onTab` |
| Barre attorno all'ospite | `integration/ui.lua:257`, `API.attach` |
| Fine dell'ospite (involucro su `onCloseWidget` dell'istanza) | `integration/ui.lua:281`, `API._watch` |
| Notte dal pannello rapido → `on_refresh` | `integration/ui.lua:297`, `API._hostChanged` |
| Foglio d'azioni | `integration/ui.lua:359`, `API.menu` |
| Mattoni protetti | `integration/ui.lua:379`, `build_piece` |
| Convalida del fornitore | `content/registry.lua:52`, `validate` |
| Registrazione (stesso `id` = sostituzione) | `content/registry.lua:68`, `R.register` |
| Voci in cache | `content/registry.lua:106`, `R.items` |
| File di un fornitore | `content/registry.lua:136`, `R.owner`; `:150`, `R.describe` |
| Cache svuotata e ascoltatori | `content/registry.lua:164`, `R.changed` |
| Esecuzione di un'azione, una sola risposta | `content/registry.lua:365`, `R.run` |
| Azione con conferma nella Libreria | `standalone/nav.lua:331`, `Nav.runAction` |
| Riga di Tascabile in Altro › Aggiornamenti | `standalone/update_center.lua:77`; `standalone/updates.lua:90`, `Updates.WATCH_SECS` |
| Voce «Tascabile E-Ink» in Altro | `standalone/nav.lua:121`, `Nav.tascabileItem`; `:218`, `Nav.callable` |
| Capitolo precedente e successivo dei fumetti | `comics.lua:232`, `C.tascabile`; `:240`, `C.chapter` |
| Ripiego senza fornitore (D14) | `standalone/data.lua:1008`, `Data.externalFiles` |

## Tascabile: fornitore e ospite

| Cosa | File e simbolo |
|---|---|
| Registrazione in SimpleUI e LibriMela (dentro un `pcall`) | `main.lua:124` |
| Agganci per LibriMela | `main.lua:88` `onTascabileCheckUpdates`; `:95` `onTascabileOpenSettings`; `:102` `librimelaUpdateStatus` |
| Azioni del Dispatcher per i capitoli | `main.lua:196-197`; gestori `:562`, `:567`; file seguito `:352`, `Tascabile:tracking` |
| Ricerca del registro di LibriMela | `ui/simpleui_library.lua:39`, `M.librimela_api` |
| Ricerca dell'estensione di SimpleUI | `ui/simpleui_library.lua:50`, `M.api` |
| «Da leggere», didascalia | `ui/simpleui_library.lua:76`, `M.untouched`; `:83`, `M.caption` |
| Azioni dichiarate ed esecuzione | `ui/simpleui_library.lua:255`, `M.item_actions`; `:327`, `M.run` |
| Fornitore unico, versione 1.1 solo per LibriMela con `MINOR >= 1` | `ui/simpleui_library.lua:471`, `M.register`; `:532`, `provider_for` |
| Avviso di cambiamento a tutti gli ospiti | `ui/simpleui_library.lua:558`, `M.changed` |
| API di LibriMela utilizzabile ora | `ui/librimela.lua:26`, `M.api` |
| Involucro protetto | `ui/librimela.lua:56`, `M.safe` |
| Cancelli per MINOR | `ui/librimela.lua:72` `M.blocks`; `:85` `M.v13`; `:117` `M.v14`; `:127` `M.v15` |
| Scheda da accendere | `ui/librimela.lua:163`, `M.tab_for` |
| Token → palette, raggio, carattere dei titoli | `ui/librimela.lua:170` `M.palette`; `:190` `M.card_radius`; `:198` `M.title_font` |
| Integrazione della finestra | `ui/app.lua:107`, `App:_attach_librimela` |

## Chi protegge cosa

Chiamate di Tascabile verso LibriMela con `pcall` diretto, fuori da `M.safe`:

| Riga | Chiamata | Tabella usata |
|---|---|---|
| `ui/librimela.lua:30` | `api.active` | API grezza |
| `ui/librimela.lua:105` | `api.iconFile` | API grezza |
| `ui/librimela.lua:148` | `api.enableTopDrawer` | già `M.safe` (doppia protezione) |
| `ui/librimela.lua:157` | `api.currentTab` | già `M.safe` (doppia protezione) |
| `ui/app.lua:112` | `api.attach` | API grezza |
| `ui/app.lua:129` | `api.setTab` | API grezza |
| `ui/app.lua:164` | `self.lm_api.tokens` | API grezza |
| `ui/app.lua:335` | `self.lm_api.update` | API grezza |
| `ui/sheet.lua:209` | `api.menu` | API grezza |

Funzioni della UI API **senza** `pcall` interno, nonostante «Ogni funzione è protetta» di
`UI_API.md`: `API.tokens` (`:75`), `API.area` (`:120`), `API.iconFile` (`:106`), e anche
`API.active` (`:41`) e `API.enableTopDrawer` (`:177`). Tascabile chiama `tokens`, `iconFile`,
`active` ed `enableTopDrawer` dentro un `pcall` (tabella sopra); `area` non la chiama.

Callback dell'ospite chiamate da LibriMela:

| Callback | Protetta | Dove |
|---|---|---|
| `on_tab`, `on_reselect`, `close` | sì | `integration/ui.lua:204`, `:212`, `:214` |
| `on_refresh` | sì | `integration/ui.lua:301` |
| `on_tap`, `on_clear`, `callback`, `on_toggle`, `on_change`, `on_ok`, `on_done` dei mattoni e dei dialoghi | no: passano ai widget | `integration/ui.lua:401` e seguenti |
| `items`, `open`, `owns`, `describe`, `actions`, `item_actions`, `run`, `capabilities` del fornitore | sì | `content/registry.lua:110`, `:140`, `:153`, `:186`, `:193`, `:326`, `:384`, `:290` |
| `done` di `run` | sì | `content/registry.lua:373` |
| `librimelaUpdateStatus` | sì | `standalone/update_center.lua:78` |

## Chi decide ogni campo

| Campo o comportamento | Lo decide | Lo mostra |
|---|---|---|
| didascalia (`caption`), «Da leggere» | Tascabile, `M.caption`, `M.untouched` | LibriMela, Libreria e Home |
| `status`, `progress`, `storage`, `unread` | Tascabile, `M.status`, `M.progress`, `M.storage`, `M.items` | LibriMela (righe, filtri, barra) |
| azioni del menu e loro conferma | Tascabile, `M.item_actions` (`confirm`, `destructive`) | LibriMela, `Nav.runAction`; le distruttive chiedono sempre conferma |
| quali file locali sono di Tascabile | Tascabile, `owns` (percorsi registrati in `library.paths` e file temporanei della lettura online) | LibriMela li esclude dalle sue liste |
| scheda accesa dentro LibriMela | Tascabile, da `host_origin` con `M.tab_for` | LibriMela, barra in basso |
| colori, caratteri, misure | LibriMela, `tokens()` | Tascabile, `M.palette` |
| ordine e filtri delle liste | LibriMela | — |

## Fatti di KOReader usati dal contratto

Righe, ordine di caricamento, `package.path` e `HandlerSandbox` del PluginLoader: vedi skill
`koreader-development`. Qui solo le conseguenze per il contratto:

| Fatto | Conseguenza |
|---|---|
| I `main.lua` dei plugin abilitati sono eseguiti tutti prima che si creino le istanze (`PluginLoader:loadPlugins`) | i due moduli dell'API, caricati in testa a `main.lua` di LibriMela, sono in `package.loaded` quando parte l'`init` di Tascabile |
| I metodi `on…` dei plugin diventano tabelle richiamabili (`HandlerSandbox`) | LibriMela riconosce gli agganci con `Nav.callable`; Tascabile assegna funzioni semplici in `init` (`main.lua`) |

## Test esistenti

LibriMela, `tools/test_standalone.lua`:

| Riga | Sezione |
|---|---|
| 626 | Content Provider API: registry |
| 680 | Content Provider API: lists |
| 1271 | Content API: describe |
| 1528 | Action sheet and UI Integration API (D4.5) |
| 2993 | Content Provider API 1.1: actions, status, storage (controlla `R.MINOR == 2` a riga 2999) |
| 3412 | Richieste 7-12 di Tascabile (UI API 1.5) |
| 3463 | Icona download per Tascabile (4.10.1) |
| 3533 | Cronologia: capitoli dei provider con il loro nome (4.10.2) |
| 3810 | controllo `R.MINOR == 2` («Aggiornati») |

LibriMela, `tools/test_librimela.lua:1035-1042`: eventi `TascabileNextChapter` e `C.tascabile`.

Tascabile, `tests/test_simpleui_library.lua`: finte API a righe 50 (SimpleUI), 352
(`fake_librimela`), 433 (`fake_librimela11`); test a righe 69, 359, 392, 415, 439, 482, 504, 572,
599, 690, 753, 781.

Tascabile, `tests/test_ui_smoke.lua`: righe 1513 (UI API 1), 1662 (1.2), 1733 (fogli), 1851 (1.1
o assente), 1905 (1.3), 1978 (errore dentro l'UI API), 2013 (aggiornamenti dal foglio), 2585
(`radius_card`), 2605 (1.5), 2716 (icona download). `tests/test_update.lua:297`:
`librimelaUpdateStatus`.

## Registro delle voci comuni

`KNOWN_LIMITATIONS.md` di LibriMela, §5 «Voci condivise con Tascabile E-Ink»: ogni problema al
confine con esito, file e responsabile. Una voce nuova va lì, non in un documento di Tascabile.

## Dove i documenti non coincidono con il codice

| Documento | Dice | Il codice |
|---|---|---|
| vecchia skill `koreader-eink-mela` | in Tascabile «passa tutto» da `M.safe` | nove chiamate con `pcall` diretto (tabella sopra) |
| `UI_API.md`, «Versioni» | «Ogni funzione è protetta» | `tokens`, `area`, `iconFile`, `active`, `enableTopDrawer` senza `pcall` interno |
| `UI_API.md`, «Ciclo di vita e ripiego» | LibriMela chiama le callback dell'ospite senza `pcall` | vero solo per le callback dei mattoni; `on_tab`, `on_reselect`, `close`, `on_refresh` sono protette |
| `UI_API.md`, esempio della MINOR 4 | `pcall(require, "librimela/integration/ui")` | la regola dello stesso documento è «solo `package.loaded`, senza `require`»; Tascabile segue la regola |
| `UI_API.md`, MINOR 5 | richieste in `LIBRIMELA_API_REQUESTS.md` «del suo repository» | il file è in `docs/archivio/` di Tascabile |
| `CONTENT_API.md`, normalizzazione | elenco delle funzioni del registro | manca `R.onDevice` (`content/registry.lua:266`) |
| vecchia skill, «Per chi cambia un'API» | ogni aggiunta alza la MINOR | `describe`, `source` e `new_count` della Content API sono arrivati senza MINOR (D30, D66); dalla 1.1 la regola è rispettata |
| commento di `standalone/updates.lua:9` | contratto di `librimelaUpdateStatus` in `CONTENT_API.md` | è descritto in `UI_API.md` |
