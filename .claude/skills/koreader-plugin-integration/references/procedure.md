# Procedure: contratti fra LibriMela e Tascabile

Le regole e il loro perché sono in `../SKILL.md`. File, simboli e righe in `riferimenti.md`.
I comandi dei test non sono ripetuti qui: LibriMela li ha in `CLAUDE.md`, sezione «Comandi»
(il file `test_standalone.lua` è il comando «4.x»); Tascabile in `docs/TEST.md`, che spiega anche
come lanciare un solo file. Per il resto vedi skill `koreader-emulator-testing`.

## A. Usare dall'ospite una funzione dell'API (lato Tascabile)

1. **Leggi il contratto.** Apri la sezione della funzione in `UI_API.md` o `CONTENT_API.md` di
   LibriMela e annota la MINOR che l'ha introdotta, gli argomenti obbligatori e il valore in caso
   di errore.
   *Controllo:* sai rispondere a «con quale MINOR minima posso chiamarla?».
2. **Confronta con il codice.** Cerca la funzione in `librimela/integration/ui.lua` o in
   `librimela/content/registry.lua` al commit di riferimento. Guarda se il suo corpo ha un
   `pcall` (`build_piece`, `show`) oppure no.
   *Controllo:* firma e valore d'errore coincidono con il documento. Se non coincidono, vale il
   codice: segnala la differenza all'utente, senza correggere LibriMela da Tascabile.
3. **Passa da un cancello.** In `tascabile/ui/librimela.lua` usa il cancello della MINOR giusta
   (`M.blocks`, `M.v13`, `M.v14`, `v17`), oppure aggiungine uno uguale: `M.api()` (barre) o
   `M.bricks_api()` (mattoni), poi
   `(tonumber(api.MINOR) or 0) >= N`, poi `type(api[name]) == "function"`, e restituisci
   `M.safe(api)`.
   *Controllo:* il cancello restituisce `nil` con MINOR più bassa, con funzione assente, con
   `API_VERSION ~= 1` e con `active()` falso.
4. **Scrivi il ripiego.** Nel punto di chiamata, `nil` (cancello chiuso o errore) porta al
   componente di Tascabile, con lo stesso comportamento per l'utente.
   *Controllo:* nei file toccati ogni chiamata `api.<funzione>(…)` sta dentro un `pcall` oppure
   passa da un cancello che restituisce `M.safe(api)`.
5. **Aggiungi i test.** In `tests/test_ui_smoke.lua` o `tests/test_librimela_library.lua`, con
   una finta API in `package.loaded["librimela/integration/ui"]`:
   - MINOR nuova: la funzione di LibriMela viene usata;
   - MINOR precedente: componente di Tascabile;
   - API assente: componente di Tascabile;
   - funzione che lancia un errore: componente di Tascabile, come nel test «LibriMela: un errore
     dentro l'UI API ripiega sui componenti di Tascabile».
   *Controllo:* tutti e quattro i casi sono presenti e passano.
6. **Resoconto.** Scrivi la versione minima di LibriMela (dalla tabella delle MINOR) e cosa vede
   l'utente con una LibriMela più vecchia.

## B. Aggiungere qualcosa a un contratto (lato LibriMela)

1. **Conferma che è un'aggiunta.** Le firme e il significato di ciò che esiste non cambiano; il
   campo nuovo è facoltativo e ignorabile. Se serve rompere qualcosa, fermati e chiedi
   all'utente (`API_VERSION = 2`).
   *Controllo:* un ospite o un fornitore della MINOR attuale continuerebbe a funzionare identico.
2. **Controlla se serve davvero.** Cerca se un campo o un'azione esistente copre già il caso
   (`changed`, `status`, `progress`, `storage`, azioni con id proprio `x_…`).
3. **Implementa protetto.** UI API: argomenti controllati, poi `build_piece` o `pcall`; con
   argomenti sbagliati o errore restituisci `nil`. Content API: le chiamate al fornitore passano
   da `pcall`, come le altre di `registry.lua`.
4. **Alza la MINOR.** `API.MINOR` in `integration/ui.lua` (aggiorna anche il commento che elenca
   le MINOR) oppure `R.MINOR` in `content/registry.lua`.
5. **Aggiorna il documento nello stesso commit.**
   - UI API: nuova sezione «Aggiunte della MINOR N (LibriMela x.y.z)», con la tabella e la
     condizione d'uso `(api.MINOR or 0) >= N`; la riga nella tabella «Funzioni».
   - Content API: il titolo «(versione 1, MINOR N)», la riga `MINOR` di «Funzioni nuove del
     registro», il campo nella tabella giusta con «(MINOR N, LibriMela x.y.z)», e il paragrafo
     «Compatibilità».
   *Controllo:* in `CONTENT_API.md` e `UI_API.md` nessuna riga presenta più il numero vecchio
   come MINOR attuale.
6. **Aggiorna i test di LibriMela.** In `tools/test_standalone.lua` alcuni controlli confrontano
   la MINOR con `==` (per esempio `R.MINOR == 2`, `API.MINOR == 7`): vanno portati al numero
   nuovo. Aggiungi un caso per la funzione o il campo nuovo, con argomenti sbagliati e con un
   fornitore che non lo dà.
   *Controllo:* il file passa per intero.
7. **Passa la mano a Tascabile.** Nel resoconto per l'utente scrivi: cosa è stato aggiunto, la
   MINOR, il cancello da usare, il ripiego e i quattro test della procedura A. Tascabile si
   adegua in una sessione sua.

## C. Diagnosi di un difetto al confine

Modello: la diagnosi di «Da leggere» dopo «Segna tutto come letto» (chiusa; oggi in Tascabile
c'è `M.untouched`).

1. **Nomina il campo.** Qual è il dato o il comportamento sbagliato, e quale lato lo produce?
   Usa la tabella «Chi decide ogni campo» di `riferimenti.md`.
2. **Annota i due commit.** Scrivi l'hash del commit corrente di tutti e due i repository: la
   diagnosi vale per quei commit. Un difetto già corretto sull'altro lato non va ridiagnosticato.
3. **Segui il dato da un capo all'altro.** Per un'azione: `run` del fornitore → risultato con
   `changed` → `R.changed` → cache svuotata → la schermata rilegge `items()` → il widget mostra il
   campo. Per la UI API: chiamata dell'ospite → cancello → funzione di LibriMela → widget.
   *Controllo:* per ogni passaggio hai file e simbolo.
4. **Prova il lato padrone di casa con un fornitore finto.** Un test in `test_standalone.lua`
   che percorre tutta la sequenza: se passa, LibriMela non è la causa.
5. **Riproduci il lato fornitore con il codice vero.** Su un clone in una cartella temporanea,
   aggiungi la lettura che manca a un test esistente (per esempio rileggere `p.items()` dopo
   l'azione) e guarda il valore.
   *Controllo:* il test nuovo fallisce prima della correzione. Annota a parte i test che falliscono
   già senza modifiche: non c'entrano.
6. **Concludi.** Lato colpevole, righe, se il contratto cambia (di solito no), la correzione
   proposta per l'altro repository e i test da aggiungere. Le parole mostrate all'utente le decide
   il plugin che le produce.

## D. Verificare i ripieghi

Per ogni punto in cui un plugin usa l'altro, controlla che esista un test per ciascun caso:

| Caso | Come si simula nei test di Tascabile | Atteso |
|---|---|---|
| LibriMela assente | `package.loaded["librimela/…"] = nil` | Tascabile da solo: Esplora ridotta e Altro |
| LibriMela spento, modo nativo, dentro un libro | `active = function() return false end` | Tascabile da solo; nel libro i fogli usano ancora i mattoni se `available()` (MINOR 6) |
| MINOR più vecchia | `MINOR` abbassata nella finta API | componente di Tascabile; sotto la 7 Correzione colori «Spenta» |
| Altra versione intera | `API_VERSION = 2` | nessuna registrazione, nessuna integrazione; Esplora e Altro chiedono di aggiornare LibriMela (`M.refused`) |
| Errore dentro l'API | funzione che chiama `error()` | `nil`, componente di Tascabile, riga nel registro |
| Tascabile senza LibriMela più recente | campi nuovi assenti nei `tokens()` | valori predefiniti di Tascabile (`M.palette`, `M.highlight`) |

Sul lato LibriMela: fornitore che lancia errori in `items`, `owns`, `describe`, `run` → la voce o
l'azione non compare, nessun crash (sezioni «Content Provider API» di `test_standalone.lua`).

*Controllo finale:* ogni riga della tabella ha un test che la copre, o compare nel resoconto
come «non coperto».
