# Trovare schermate, menu e gesti nel codice di un plugin KOReader

L'inventario si fa dal codice e si controlla nell'emulatore: il codice dice cosa esiste, lo
schermo dice cosa si vede davvero e in che ordine. Cerca con `grep -rn` su una copia del tag.

## Dove si aggancia l'interfaccia

| Cosa cercare | Che cosa trovi |
|---|---|
| `registerToMainMenu`, `addToMainMenu(menu_items)` | le voci del plugin nel menu in alto di KOReader (lettore e gestore file). L'ordine finale sta in `frontend/ui/elements/reader_menu_order.lua` e `filemanager_menu_order.lua` di KOReader, o nell'ordine che il plugin riscrive. |
| `sub_item_table`, `sub_item_table_func` | sottomenu: ogni livello in più è un tocco in più |
| `checked_func`, `enabled_func`, `separator`, `hold_callback` | spunte, voci disattivate, separatori, azioni nascoste nel tocco lungo |
| `Dispatcher:registerAction` | azioni assegnabili a gesti e scorciatoie: esistono solo se l'utente le imposta (non contarle come percorso normale) |
| `registerTouchZones`, `ges = "tap"`/`"hold"`/`"swipe"` | zone di tocco dirette sullo schermo del lettore |
| `onShowX`/`onX` + `UIManager:sendEvent` / `broadcastEvent` | eventi che aprono schermate da altri punti |
| `key_events` con `Back`/`Close` | cosa fa il tasto indietro |

## Tipi di widget (cosa vede l'utente)

| Widget KOReader | Come appare | Nota per l'analisi |
|---|---|---|
| `TouchMenu` | menu in alto a schede, con pagine | profondità = numero di `sub_item_table` annidati |
| `Menu` | elenco a pagine a tutto schermo | conta le pagine da scorrere |
| `ButtonDialog` (e i fogli dei plugin) | finestra o foglio con pulsanti | ogni foglio aperto da un foglio è un livello |
| `ConfirmBox`, `MultiConfirmBox` | domanda sì/no | conferma: giustificata solo se l'azione è distruttiva |
| `InputDialog` | campo di testo con tastiera | apre la tastiera: digitazione + ridisegno grande |
| `InfoMessage` | avviso che resta finché lo tocchi (o con `timeout`) | senza `timeout` è un tocco in più |
| `Notification` | avviso breve in alto che sparisce | non costa tocchi |
| `SpinWidget`, `DoubleSpinWidget` | selettore numerico | più tocchi per arrivare al valore |
| `KeyValuePage` | pagina di coppie nome/valore | tipica di statistiche e informazioni |

## Ridisegni

- `UIManager:show(widget, tipo)` e `UIManager:setDirty(widget, tipo)`: il `tipo` è quello della
  tabella in `metodo.md` §2. Quando manca, KOReader usa il default del widget.
- I plugin spesso li avvolgono in un helper: cercalo prima di contare a mano.
- Un `UIManager:close(w)` seguito da `show` di un'altra schermata costa di solito due ridisegni.

## Nei due plugin di questo progetto

- **LibriMela** (`src/koreader/plugins/librimela.koplugin/`): schermate proprie in
  `librimela/standalone/` (Home, Libreria, Cronologia, Statistiche/«insights», Cerca, Altro,
  Aggiornamenti), navigazione in `standalone/router.lua` e `standalone/nav.lua`, fogli in
  `librimela/sheet.lua` e `standalone/quick.lua`, pannello del lettore in `librimela/panel.lua` e
  `controls.lua`, menu in alto in `librimela/touch_menu.lua`, impostazioni in `settings.lua` e
  `config_panel.lua`, azioni in `main.lua` (`Dispatcher:registerAction`), ridisegni in
  `UI.refresh` (`librimela/ui.lua`). Le schede esterne (come Esplora di Tascabile) passano dalla
  UI API (`docs/development/UI_API.md`) e da `librimela/integration/ui.lua`.
- **Tascabile E-Ink** (`tascabile.koplugin/`): tutte le schermate in `tascabile/ui/screens/`,
  il contenitore in `ui/app.lua` (navigazione, `App:refresh`), fogli in `ui/sheet.lua`, pezzi
  comuni in `ui/components.lua`, la scheda dentro LibriMela in `ui/librimela.lua` e
  `ui/librimela_library.lua`, azioni e menu in `main.lua`. Fuori da LibriMela si ha solo
  l'«Esplora ridotta».

Questi percorsi valgono per LibriMela 4.10.x e Tascabile 0.40.x: se non li trovi, cerca per nome
del widget o per testo mostrato (`_("…")`).
