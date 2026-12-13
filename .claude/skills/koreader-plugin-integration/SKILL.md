---
name: koreader-plugin-integration
description: Contratti fra LibriMela e Tascabile E-Ink, i due plugin KOReader che si parlano senza dipendere l'uno dall'altro - Content Provider API (le serie di Tascabile nelle liste di LibriMela), UI Integration API (la finestra di Tascabile dentro LibriMela, Correzione colori compresa) e agganci sull'istanza. Usala quando un plugin chiama l'altro o deve funzionare senza; quando aggiungi o cambi un campo, un'azione o una funzione di un'API (MINOR); quando una voce di Tascabile dentro LibriMela mostra un dato sbagliato (didascalia, stato, avanzamento, menu, scheda accesa) e non sai da quale parte sta il difetto.
---

# Contratti fra LibriMela e Tascabile

LibriMela e Tascabile sono repository indipendenti. Si parlano solo attraverso tre canali,
tutti descritti nel repository di LibriMela (`docs/development/`):

| Canale | Chi offre | Chi usa | Contratto |
|---|---|---|---|
| Content Provider API | LibriMela (`librimela/content/registry.lua`) | Tascabile, come **fornitore** (`tascabile/ui/librimela_library.lua`) | `CONTENT_API.md` |
| UI Integration API | LibriMela (`librimela/integration/ui.lua`) | Tascabile, come **ospite** (`tascabile/ui/librimela.lua`) | `UI_API.md` |
| Agganci sull'istanza | Tascabile (metodi su `self` in `main.lua`, eventi del Dispatcher) | LibriMela | `UI_API.md`, «Agganci sull'istanza di Tascabile» |

LibriMela è il **padrone di casa**: tiene il registro, le barre, il foglio d'azioni. Tascabile
porta i dati e la sua finestra. Il resto della skill usa questi tre nomi.

Tascabile si usa dentro LibriMela 4 (UI API 1), con il solo stile Mela: dalla 0.40.0 non ha
Home, Libreria, Cronologia, stili o temi propri. Senza LibriMela attivo si apre su Esplora
ridotta (Novità, ricerca, fonti) e Altro. L'integrazione con SimpleUI è stata tolta dai due
plugin (Tascabile 0.37.0, LibriMela 4.10.23-4.10.28): nessun controllo né ripiego per SimpleUI.

## Principi

### 1. Scoperta senza dipendenza

L'altro plugin si cerca solo in `package.loaded`, mai con `require`. LibriMela carica i due
moduli dell'API in testa a `main.lua`, così sono già lì quando parte l'`init` di Tascabile:
KOReader esegue i `main.lua` di tutti i plugin prima di crearne le istanze
(`frontend/pluginloader.lua`, `PluginLoader:loadPlugins`).

Perché: Tascabile deve funzionare anche senza LibriMela (`AGENTS.md`, «Altri plugin»), e un
modulo assente da `package.loaded` è proprio il segnale «LibriMela non c'è o è spento».

### 2. Riconoscimento: versione intera, MINOR e funzione presente

Una funzione si usa solo se valgono tutte e tre le condizioni:

1. `API_VERSION == 1`: uguaglianza, non `>=`. Un numero diverso vuol dire «contratto rotto»,
   e l'ospite resta com'è.
2. `(api.MINOR or 0) >= N`, dove N è la MINOR che ha introdotto la funzione.
3. `type(api.<funzione>) == "function"`.

Per la UI API conta anche `api.active()` («Come trovarla» di `UI_API.md`): vale `false` in modo
nativo, con LibriMela spento e, dalla 4.10.14, **dentro un libro** (FileManager chiuso). Serve
per `attach` e per le barre. Per i soli mattoni (fogli, token, icone, Correzione colori) dalla
MINOR 6 basta `api.available()`, che resta `true` anche nel lettore. In Tascabile
(`ui/librimela.lua`) `M.api` controlla `active()` ed è il cancello di `attach`, barre e cassetto;
`M.bricks_api` usa `available()` con MINOR ≥ 6 (prima `active()`) ed è il cancello dei mattoni.
`M.refused` riconosce un LibriMela acceso con un'API che Tascabile non sa usare: Esplora e Altro
chiedono di aggiornarlo. Il controllo della funzione oltre alla MINOR il documento lo chiede
esplicitamente dalla MINOR 3; Tascabile lo fa in `M.blocks`, `M.v13`, `M.v14` e `v17` (MINOR 7);
`M.v15` guarda solo la MINOR.

### 3. Protezione dai due lati

Il padrone di casa protegge le chiamate al fornitore: in `registry.lua` ogni `items`, `open`,
`owns`, `run` gira in `pcall`. Anche l'ospite protegge **ogni** chiamata verso LibriMela, perché
non tutte le funzioni dell'API hanno un `pcall` interno (per esempio `tokens()` e `area()`).

In Tascabile i modi sono due: non tutto passa da `M.safe`.

| Modo | Dove |
|---|---|
| Involucro `M.safe` (ogni funzione in `pcall`, errore → `nil`) | i cancelli `M.blocks`, `M.v13`, `M.v14` di `ui/librimela.lua` |
| `pcall` diretto sulla tabella dell'API | in `ui/librimela.lua`: `M.api`, `M.refused` e `M.bricks_api` (`active`/`available`), `M.icon_file` (`iconFile`), `M.color_level`, `M.saturate`, `M.refresh_mode` (MINOR 7); `App:_attach_librimela` (`attach`, `setTab`), `App:_load_theme` (`tokens`) e `App:rebuild` (`update`) in `ui/app.lua`; `Sheet.menu` (`menu`) in `ui/sheet.lua` |

Elenco con le righe in `references/riferimenti.md`. Per codice nuovo: passa da un cancello che
restituisce `M.safe(api)`, oppure usa `pcall` e tratta il fallimento come `nil`.

Al contrario, LibriMela protegge le callback di navigazione dell'ospite (`on_tab`, `close`,
`on_reselect`, `on_refresh`). Le callback passate ai mattoni (`on_tap`, `callback`,
`on_change`…) finiscono nei widget senza `pcall`: un errore lì resta dell'ospite.

### 4. Ripiego sempre pronto

Ogni chiamata ha un'alternativa: `nil` da LibriMela vuol dire «usa il componente di Tascabile»
(nello stile Mela). I casi da coprire sono sei: LibriMela assente, spento, in modo nativo o
dentro un libro (`active() == false`), MINOR più vecchia, `API_VERSION` diversa, errore dentro
la funzione. Senza LibriMela attivo resta Esplora ridotta con Altro. Senza la MINOR 7 la
Correzione colori vale «Spenta» (`M.color_level` → `"off"`). Dal lato di LibriMela, dalla
4.10.25 non c'è più ripiego senza fornitore (D14 tolto, D89): se Tascabile non si registra, i
suoi file compaiono come file normali (`CONTENT_API.md`, «Senza fornitore»).

### 5. Chi decide il dato

Il fornitore decide didascalia, stato, avanzamento, provenienza e azioni. LibriMela le mostra e
**non calcola mai una percentuale per una voce** (`CONTENT_API.md`). Davanti a un dato sbagliato
in LibriMela, guarda prima la funzione del fornitore che produce quel campo.

Esempio, chiuso: «Da leggere» restava dopo «Segna tutto come letto». LibriMela svuotava la cache
e rileggeva le voci correttamente; la causa era la regola di `M.caption` e di `unread` in
Tascabile. Oggi entrambe usano `M.untouched` di `librimela_library.lua`. Il contratto non è
cambiato: `changed = true` bastava già.

### 6. Cache e `changed`

`items()` risponde solo da memoria o da file locali, mai dalla rete. LibriMela tiene le voci in
cache finché il fornitore chiama `changed(id)`, o finché un'azione restituisce
`changed = true`. Ogni azione del fornitore che modifica i dati deve segnalarlo, altrimenti
LibriMela mostra le voci di prima.

### 7. Cambiare un contratto: solo aggiunte, MINOR più uno

Dentro `API_VERSION = 1` si aggiungono solo campi facoltativi e funzioni nuove. La MINOR sale di
uno per una funzione nuova del registro o dell'API, e per un campo delle voci che l'altra parte deve
poter riconoscere. Non sale per un campo facoltativo che il fornitore dichiara e che serve solo ai
controlli di LibriMela, come `cover_dir`: una LibriMela più vecchia lo ignora e il fornitore non
fa niente di diverso. La regola completa è in `CONTENT_API.md`. Un cambiamento che rompe gli ospiti farebbe salire `API_VERSION`, e i Tascabile già
installati smetterebbero di usare l'API: prima di arrivarci, chiedi all'utente.

- Il documento del contratto cambia nello **stesso commit** del codice.
- Un campo nuovo deve poter essere ignorato dalle LibriMela più vecchie, e un Tascabile più
  vecchio deve funzionare senza darlo.
- Prima di aggiungere, controlla se i campi esistenti bastano. Nel caso «Da leggere» bastavano.
- Le richieste di Tascabile a LibriMela passavano da `LIBRIMELA_API_REQUESTS.md`, oggi in
  `docs/archivio/` di Tascabile. Il `NEXT_TASKS.md` di Tascabile dice se ce n'è una aperta.

### 8. Un repository per sessione

Da LibriMela, Tascabile si legge soltanto, e viceversa (`CLAUDE.md`, `AGENTS.md`). Per far girare
il codice dell'altro lato usa un clone in una cartella temporanea. Alla fine scrivi all'utente
cosa deve cambiare l'altro repository, con il test da aggiungere: lo adegua una sessione sua.

### 9. Test di contratto sui due lati

| | LibriMela | Tascabile |
|---|---|---|
| Cosa è vero | registro e API reali | fornitore e adattatore reali |
| Cosa è finto | un fornitore o un ospite di prova | `package.loaded["librimela/…"]` con `API_VERSION`, `MINOR` e funzioni scelte dal test |
| Dove | `tools/test_standalone.lua`, sezioni «Content Provider API…» e «…UI Integration API…» | `tests/test_librimela_library.lua`, `tests/test_ui_smoke.lua` (test «LibriMela…»), `tests/test_update.lua` |
| Casi minimi | MINOR attesa, funzione presente, argomenti sbagliati → `nil` | MINOR nuova, MINOR vecchia, API assente o `API_VERSION = 2`, errore dentro l'API → ripiego |

Ogni modifica a un contratto aggiunge un caso su **tutti e due** i lati. Il lato che non puoi
modificare in questa sessione va nella proposta per l'utente.

## Fuori da questa skill

- Hook su classi di KOReader, struttura di un plugin, ricerca di un'API nel sorgente: skill
  `koreader-development`.
- Comandi dei test, emulatori, prove sul Kindle: skill `koreader-emulator-testing`.
- Release e aggiornamento provato nei due ordini: skill `koreader-release-engineering`.
- Colori, caratteri e stili che passano nei `tokens()`: skill `eink-ui-engineering`.
- Persistenza, backup e azioni che cancellano: skill `koreader-data-integrity`.

## Dove leggere il resto

- `references/procedure.md`: le procedure passo per passo. (A) Usare dall'ospite una funzione
  dell'API; (B) aggiungere qualcosa a un contratto; (C) diagnosi di un difetto al confine;
  (D) verificare i ripieghi.
- `references/riferimenti.md`: file e simboli con le righe, storia delle MINOR, chi protegge
  cosa, chi decide ogni campo, test esistenti, punti in cui i documenti non coincidono con il
  codice.
