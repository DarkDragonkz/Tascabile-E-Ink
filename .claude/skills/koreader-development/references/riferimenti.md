Verificato su LibriMela `2ade17c`, Tascabile `e70b214`, KOReader v2026.07.2.

# Riferimenti: koreader-development

I numeri di riga valgono per i commit indicati sopra. Se il codice cambia, cerca il simbolo.

## KOReader: simboli usati dai due plugin

Percorsi relativi all'albero di KOReader, sorgenti in `C:\Users\kirol\.koreader-luals\api\v2026.07.2\`.

| File | Simbolo | Riga | Nota |
|---|---|---|---|
| `frontend/pluginloader.lua` | `PluginLoader:_discover` | 174 | cartelle che finiscono in `.koplugin`; plugin disattivati e `plugins_disable_external` |
| `frontend/pluginloader.lua` | `PluginLoader:_load` | 231 | cartella del plugin in testa a `package.path` (242), `dofile` di `main.lua` (244), campi di `_meta.lua` copiati (253–262), `package.path` rimesso com'era (269) |
| `frontend/pluginloader.lua` | avviso su `name` in `_meta.lua` | 259 | «name in _meta.lua, is deprecated and will be ignored» |
| `frontend/pluginloader.lua` | `PluginLoader:loadPlugins` | 273 | dopo il caricamento la cartella di ogni plugin torna **in coda** a `package.path` (284–287); ordine per percorso (289) |
| `frontend/pluginloader.lua` | `sandboxPluginEventHandlers`, `HandlerSandbox:call` | 158, 131 | ogni funzione `on…` del modulo del plugin gira in `pcall`/`xpcall`, l'errore va nel log |
| `frontend/pluginloader.lua` | `PluginLoader:createPluginInstance` | 479 | `pcall(plugin.new, …)`: un errore in `init` lascia il plugin senza istanza |
| `frontend/pluginloader.lua` | `getPluginInstance`, `isPluginLoaded` | 573, 567 | |
| `frontend/pluginloader.lua` | `stopPluginInstance`, `deletePluginSettings` | 556, 533 | metodi facoltativi `stopPlugin`, `deletePluginSettings`; campi `settings_file`, `settings_key` |
| `frontend/apps/filemanager/filemanager.lua` | `FileManager:init`, ciclo dei plugin | 396, 418–429 | salta i plugin con `is_doc_only` (419) |
| `frontend/apps/reader/readerui.lua` | ciclo dei plugin | 464–475 | passa `dialog`, `view`, `ui`, `document` |
| `frontend/ui/widget/widget.lua` | `Widget:extend`, `Widget:new` | 26, 40 | `new` chiama `_init` e `init` (45–46) |
| `frontend/ui/widget/container/widgetcontainer.lua` | `WidgetContainer` | 19 | `:free` e memoria: vedi skill `luajit-performance` |
| `frontend/ui/widget/container/inputcontainer.lua` | `InputContainer`, `:registerTouchZones` | 48, 137 | |
| `frontend/ui/uimanager.lua` | `UIManager:show`, `:close` | 156, 215 | `close` manda `FlushSettings` e `CloseWidget` al widget (223–225) |
| `frontend/ui/uimanager.lua` | campi letti dai widget mostrati | 173, 178, 271 | `toast`, `modal`, `invisible`; anche `covers_fullscreen`, `disable_double_tap` |
| `frontend/ui/uimanager.lua` | `scheduleIn`, `nextTick`, `unschedule` | 335, 353, 440 | |
| `frontend/ui/uimanager.lua` | `setDirty` | 581 | il refresh: vedi skill `eink-ui-engineering` |
| `frontend/ui/uimanager.lua` | `sendEvent`, `broadcastEvent` | 884, 964 | |
| `frontend/ui/event.lua` | `Event:new` | 30 | |
| `frontend/dispatcher.lua` | `Dispatcher:registerAction`, `:removeAction` | 660, 673 | |
| `frontend/apps/reader/modules/readermenu.lua` | `ReaderMenu:registerToMainMenu` | 529 | |
| `frontend/apps/filemanager/filemanagermenu.lua` | `FileManagerMenu:registerToMainMenu` | 1133 | |
| `frontend/apps/reader/modules/readerstatus.lua` | `ReaderStatus:onEndOfBook` | 38 | avvolto sull'istanza da Tascabile |

## Differenze fra le versioni di KOReader

| Tema | v2026.03 | v2026.07.2 |
|---|---|---|
| Nome del plugin | `plugin_module.name or` la cartella (`_load`, riga 207); poi **tutti** i campi di `_meta.lua`, `name` compreso, sovrascrivono il modulo | dalla cartella; `name` in `_meta.lua` è ignorato con un avviso nel log |
| `package.path` dopo il caricamento | cartella del plugin aggiunta in coda (`loadPlugins`, righe 239–242) | uguale (284–287) |

Il controllo di v2026.03 è stato fatto l'08/12/2026 sul clone `~/koreader` in WSL, che ha i
tag `v2026.03`, `v2026.07`, `v2026.07.1` e `v2026.07.2`. Il commento di `_meta.lua` di
LibriMela («newer nightlies ignore it») è più vecchio della v2026.07.2: anche la stabile lo
ignora già.

## Struttura dei due plugin

| Cosa | LibriMela | Tascabile |
|---|---|---|
| `_meta.lua` | `name`, `fullname`, `description`, `version` | `fullname`, `description` |
| Classe del plugin | `main.lua:74`, `WidgetContainer:extend{ name = "librimela", is_doc_only = false, version }` | `main.lua:25`, `WidgetContainer:extend({ name = "tascabile", is_doc_only = false })` |
| `init` | `LibriMela:init` (`main.lua:176`): `initReader` se c'è `self.ui.document`, altrimenti `initFileManager` | stato condiviso fra le istanze in `shared` (`main.lua:31`) |
| `package.path` | nessuna modifica | `main.lua:13–16`: cartella del plugin in testa, solo se manca (di fatto non scatta: riga sotto) |
| Moduli caricati subito | vedi skill `luajit-performance` («Avvio: require pigri») | vedi skill `luajit-performance` |
| Commento sul PluginLoader | — | `main.lua:4–8` e `AGENTS.md` §3: «aggiunge la cartella solo durante il caricamento». È vero per `_load`, ma `loadPlugins` la rimette in coda (tabella sopra). Il prepend di `main.lua` non scatta: durante il `dofile` la cartella è già in testa (`_load`, riga 242), quindi `package.path:find(plugin_dir .. "/?.lua", 1, true)` la trova; e alla riga 269 `_load` rimette comunque `package.path` com'era. Dedotto dal codice, non provato nell'emulatore. |
| Nomi dei campi che UIManager legge | — | avvertenza in `tascabile/ui/app.lua:33` |

## Hook

### Elenco e controllo (LibriMela)

| File | Simbolo o riga | Cosa |
|---|---|---|
| `src/koreader/plugins/librimela.koplugin/librimela/hooks.lua` | `H.hook` (14), `H.unhook` (24) | `H.hook` restituisce `false` se la classe o il metodo mancano; `H.unhook` va dal più recente e rimette l'originale solo se lo slot contiene ancora il wrapper |
| `librimela/dialogs.lua` | `DL._hooks` (508), `DL.install` (516), `installAll` (526), `DL.uninstall` (611), `DL.installed` (617) | schema di riferimento: guardia, `pcall`, tutto o niente, `after` con `DL.enabled()` |
| `librimela/touch_menu.lua`, `librimela/annotations.lua` | `TMR._hooks`, `AN._hooks` | stesso helper |
| `librimela/reader_tab.lua` | `RT._orig`, `RT._mine` (700–708), `RT.install` (719) | originali per classe, senza `hooks.lua` |
| `main.lua` | `standaloneOn` (143), `installClassHooks` (148), `installDrawer` (161), `installStandaloneHooks` (171) | ordine: `touch_menu`, `annotations`, `dialogs`, poi la tendina, che avvolge `TouchMenu.updateItems` sopra `touch_menu` |
| `main.lua` | `LibriMela.HOOK_MODULES` (1320), `hookStatusLines` | stato degli hook nella Diagnostica |
| `tools/test_librimela.lua` | blocco «Metodi di KOReader agganciati» (2138–2195, fino a `end`), `mods` (2154) | installa `dialogs`, `touch_menu`, `annotations` e `reader_tab` su classi che registrano, scrive l'elenco con `LM_WRITE_HOOKS=1` (2182), lo confronta (2187) |
| `tools/koreader-hooks.txt` | 44 metodi | generato, non si scrive a mano |
| `tools/check_koreader_hooks.py` | `defines`, `parents`, `has_method` (`MAX_DEPTH = 6`) | controllo statico sul testo del sorgente, segue `Parent:extend` |
| `.github/workflows/ci.yml` | job `koreader-hooks` (45–67) | clone parziale di ogni tag di `tools/koreader-versions.txt`, poi `check_koreader_hooks.py` |

### Metodi privati agganciati

Sono i più esposti ai cambi di KOReader. Il test controlla che gli ultimi tre (`readermenu`,
`keyvaluepage`, `button`) restino nell'elenco (`tools/test_librimela.lua`, 2189–2190).

| Modulo di KOReader | Metodo |
|---|---|
| `apps/filemanager/filemanagermenu` | `_getTabIndexFromLocation` |
| `apps/reader/modules/readermenu` | `_getTabIndexFromLocation` |
| `ui/widget/keyvaluepage` | `_populateItems` |
| `ui/widget/button` | `_undoFeedbackHighlight` |

### Hook su istanze (fuori dall'elenco della CI)

| Plugin | Istanza e metodo | Dove |
|---|---|---|
| LibriMela | `fm.onHome` del FileManager (originale in `fm._lm_orig_onHome`) | `ARCHITECTURE.md`, «Hook»; `Glue.unhookHomeIcon` |
| LibriMela | `onCloseWidget` della sola finestra dell'ospite (D47) | `integration/ui.lua` |
| Tascabile | `status.onEndOfBook` di `ReaderStatus` | `Tascabile:install_chapter_end`, `main.lua:412–424` |

## Versioni di KOReader supportate

| | LibriMela | Tascabile |
|---|---|---|
| Regola | D83: stabili degli ultimi 12 mesi, controllo in CI | stessa decisione (`AGENTS.md` §1, `NEXT_TASKS.md` §5) |
| Elenco | `tools/koreader-versions.txt`: v2026.03, v2026.07, v2026.07.1, v2026.07.2 | nessuno; `README.md` e `docs/SIMPLEUI.md` citano solo v2026.07.1 |
| Minimo scritto anche in | `main.lua` (intestazione), `README.md`, `docs/06-installazione.md`, `docs/08-matrice-compatibilita.md` | — |

## luacheck

| | LibriMela | Tascabile |
|---|---|---|
| File | `.luacheckrc` | `.luacheckrc` |
| `std` | `luajit` | `luajit` |
| Globali in lettura | `G_reader_settings`, `G_defaults` | `G_reader_settings`, `G_defaults` |
| Esclusi | `dist/**`, `tools/audit/**`, `**/.old/**` | `dist/**` |
| Controllo di sintassi, comandi della CI | vedi skill `koreader-emulator-testing` | vedi skill `koreader-emulator-testing` |

## Lua Language Server (configurazione locale, fuori dai repository)

| Voce | Valore |
|---|---|
| Cartella | `C:\Users\kirol\.koreader-luals\` (`README.md`, `koreader.luarc.json`, `lsp-probe.js`, `defs/koreader-globals.lua`, `api/v2026.07.2/`) |
| Versione | Lua Language Server 3.19.2, installato con winget (`LuaLS.lua-language-server`) |
| Librerie | `api/v2026.07.2/frontend`, `base`, `plugins`, `reader.lua`, `setupkoenv.lua`, `datastorage.lua`, `defaults.lua`, `defs` |
| Cartelle ignorate | `dist`, `tools`, `tests`, `.old`, `fixtures`, `.git`, `.claude`: gli stub dei test ridefiniscono le classi di KOReader |
| Globali ammessi | `G_reader_settings`, `G_defaults`, `PLUGIN_DIR` |
| Severità | `lowercase-global` a Warning; i controlli sui tipi (`need-check-nil`, `undefined-field`, `inject-field`…) a Information |

## Documenti di lavoro

| Documento | LibriMela | Tascabile |
|---|---|---|
| Regole per gli assistenti | `CLAUDE.md` | `AGENTS.md` |
| Stato | `docs/development/CHECKPOINT.md` | `docs/development/CHECKPOINT.md` |
| Lavori decisi | `docs/development/NEXT_TASKS.md` | `docs/development/NEXT_TASKS.md` |
| Decisioni | `docs/development/DECISIONS.md` (D1–D85) | «Decisioni di design» in `CHECKPOINT.md`; ADR-001–ADR-011 in `docs/ARCHITETTURA.md` |
| Limiti accettati | `docs/development/KNOWN_LIMITATIONS.md` | `docs/development/KNOWN_LIMITATIONS.md` |
| Architettura | `docs/development/ARCHITECTURE.md`, `NATIVE_MENUS.md` | `docs/ARCHITETTURA.md` |
| Storia | `docs/archivio/`, `dist/` | `docs/archivio/`, `dist/` |
