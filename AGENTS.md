# Tascabile E-Ink — istruzioni per gli assistenti AI

> Leggere prima di modificare il progetto. Aggiornato all'**08/12/2026** (v0.28.0 su `main`,
> release «latest»; design «Mela»). Come contribuire e pubblicare: `CONTRIBUTING.md`;
> sicurezza: `SECURITY.md`.
> Il codice e lo stato Git restano la fonte di verità: se divergono da questo file,
> mostrare l'evidenza e correggere il file.

## 1. Identità

- **Cosa:** plugin KOReader (`tascabile.koplugin`) per cercare, organizzare, scaricare
  e leggere manga e comics. Interfaccia in italiano.
- **Dispositivo principale:** Kindle Colorsoft (2025) con jailbreak, KOReader
  `kindlehf` (riferimento v2026.07.1), schermo Kaleido 1264×1680.
- **Proprietario:** DarkDragonkz. Progetto **separato** da
  [Tascabile per Paperback](https://github.com/DarkDragonkz/Tascabile): non modificare
  quel repository da qui.
- **Licenza:** AGPL-3.0-or-later.

## 2. Regole del proprietario (vincolanti)

- Nessun repository remoto creato o pubblicato senza autorizzazione esplicita.
  **30/11/2026:** l'utente ha autorizzato il repository **pubblico**
  `DarkDragonkz/Tascabile-E-Ink` per gli aggiornamenti dal Kindle. Altri repository
  o cambi di visibilità richiedono una nuova autorizzazione.
- Nessuna nuova fonte senza autorizzazione. Fonti approvate: **MangaWorld**,
  **Read Comics Online**, **WeebCentral** (aggiunta su richiesta il 28/11/2026),
  **BatCave** (aggiunta su richiesta il 30/11/2026, solo tramite il Network Gateway).
- Non aggirare DRM, paywall, CAPTCHA, verifiche Cloudflare o altri controlli.
  Se una fonte non è accessibile dal Kindle, dirlo in modo esplicito (vedi RCO).
- Non dichiarare funzionante ciò che non è stato verificato; distinguere sempre test
  reali, simulati e su dispositivo (`docs/TEST.md`).
- Nessuna dipendenza non disponibile su KOReader/Kindle; niente Node, Python o binari
  sul dispositivo. Rust/C/WASM solo con necessità dimostrata.
- **Aggiornamenti del plugin (deciso il 29/11/2026):** ammessi anche dal dispositivo,
  ma **solo da GitHub Releases** del progetto e **solo dopo aver verificato l'hash
  `.sha256`** pubblicato con la release. Mai dall'ultimo commit di un ramo.
  **30/11/2026:** controllo automatico all'apertura (una volta al giorno, solo con la
  rete già attiva, disattivabile) e installazione **sempre con conferma**
  (`core/updater.lua`). Gli ZIP delle release sono "stored" (non compressi): il plugin
  li legge con `downloads/zip.lua`.
- **Estensioni delle fonti (deciso il 29/11/2026):** ammesse, ma **solo descrittive in
  JSON** (indirizzi, selettori, filtri): nessun codice Lua scaricato ed eseguito.
  Ogni nuova fonte resta soggetta all'autorizzazione dell'utente.
- **Server esterni / FlareSolverr (aggiornato il 30/11/2026):** l'utente ha
  FlareSolverr in funzione su un **suo server**, che considera sicuro, e ne approva
  l'uso per le fonti protette da Cloudflare (supera la regola iniziale "non aggirare
  verifiche Cloudflare" per questo caso). Vincoli: opzione **facoltativa** e spenta
  finché l'utente non inserisce l'indirizzo del suo server; nessun servizio pubblico o
  di terzi; nessuna credenziale nel codice o nei log; se il server non risponde, la
  fonte torna all'errore esplicito di oggi. Il progetto Tascabile per Paperback usa un
  "Network Gateway" self-hosted (Docker + Caddy + FlareSolverr) con API proprie.
  Priorità: dopo la fonte italiana.
- **Priorità (30/11/2026):** prima la fonte italiana (MangaWorld), poi le altre.
- **Dispositivi:** Kindle Colorsoft (colori) **e** Kindle Paperwhite (bianco e nero):
  provare ogni modifica dell'interfaccia su entrambi gli schermi.
- Nessuna misura di prestazioni o autonomia senza test sul dispositivo.
- Niente segnaposto al posto delle implementazioni; milestone piccole e verificabili.
- **Git (dal 07/12/2026, dopo la PR #3):** si lavora solo su `main`. Il ramo
  `feature/librimela-content` è stato unito e cancellato su richiesta dell'utente. Commit piccoli su
  `main` e push automatico, senza chiedere. Tag e Release ordinarie in autonomia (richiesta
  dell'utente del 07/12/2026), con i due ordini di aggiornamento provati. Installazione sul Kindle
  solo dall'utente.
- **Collaudi con download veri (dalla 0.22.0):** `FAKEGW=1 scripts/emu-iso.sh start …` avvia un
  Network Gateway di prova (`scripts/fake_gateway.py`, `gateway.prova.test:8443`, sei serie
  «… di prova» generate) e lo collega all'emulatore con `scripts/provagw.c`; nessuna fonte reale è
  raggiungibile (`FAKEGW_BLOCK`), `FAKEGW_SLOW=N` rallenta GitHub per vedere l'avanzamento dell'OTA.
  Per le prove si usa questo, mai il gateway vero dell'utente né contenuti reali. Risultati in
  `docs/development/TEST_RESULTS.md` (0.22.0).
- **Controlli obbligatori (dalla 0.23.0):** sintassi, **luacheck con 0 avvisi** (`.luacheckrc`) e
  test, come nella CI. Niente force push. Niente dati personali, token, indirizzi del gateway o
  contenuti reali in test, fixture e screenshot (`CONTRIBUTING.md`).
- **Sicurezza (0.24.0–0.25.0):** certificati HTTPS sempre verificati (`verify = "peer"` in
  `network/transport_koreader.lua`); non indebolire i controlli su indirizzi, backup, CBZ e
  token. Limiti noti e segnalazioni: `SECURITY.md`.

## 3. Stato all'08/12/2026 (v0.28.0)

- **v0.23.0–v0.28.0 (finalizzazione):** coda con attese per ambito
  (interruttori per rete, Network Gateway e fonte in `downloads/queue.lua`; tentativi contati per
  capitolo); luacheck in CI e `tests/bench.lua` (0.23.0); correzioni di sicurezza su indirizzi
  locali, backup, CBZ e token residuo (0.24.0); certificati HTTPS verificati, diagnostica della
  verifica del gateway, 8 funzioni mai chiamate tolte (0.25.0); correzioni della revisione indipendente (backup con
  percorsi relativi sul Kindle, errori `UPSTREAM_*` per fonte, errori TLS delle fonti, gateway
  cambiato) e report finali in `docs/development/` (0.26.0); HTTPS mai senza verifica, nomi
  verso la rete locale rifiutati, copertine limitate in pixel, resti di un aggiornamento tolti
  all'avvio, «capitolo N di M» nei Download (0.27.0); riconciliazione con LibriMela 4.10.10
  (T-01…T-06: titoli interi nei fogli, `describe` come `owns`, azioni «Segna tutto come letto» ed
  «Elimina capitoli scaricati» con conferma, `updated_time`, fonte «File locali», 0.28.0).
  **265 test automatici** (LuaJIT,
  CI), luacheck 0 avvisi. Storia delle release in `docs/development/RELEASE_STATUS.md`.
  Nessuna di queste versioni è stata provata sul Kindle.
- **v0.14.0–v0.22.1:** revisione definitiva e redesign dal mockup (`docs/development/COMPLETION_MATRIX.md`),
  integrazione con LibriMela 4.2–4.10.1, immagini dal gateway per ogni fonte che lo permette (0.21.0),
  collaudo nell'emulatore con il Network Gateway di prova (0.22.0).
- **v0.13.0:** fogli Mela (`ui/sheet.lua`: menu, conferme, avvisi, campi), trama e dettagli in
  pagina propria, ricerca per fonte, offline ed errori con titolo per tipo (`C.error_state`,
  `App:online(fn, on_offline)`), download e impostazioni rifatti. Dentro LibriMela niente schede:
  Esplora è la radice. Con la UI Integration API 1.3 di LibriMela (`LM.v13`, `C.lm13`) usa i suoi
  `switch`, `progressBar`, `emptyState`/`errorState`, `backButton`, `roundButton{count}`, `confirm`,
  `alert`, `toast`, `input`; altrimenti i componenti di Tascabile. Emulatore senza Internet:
  `OFFLINE=1 scripts/emu-iso.sh …` (`scripts/nonet.c`, LD_PRELOAD). 186 test automatici.
- **Design «Mela» (v0.12.0):** stile Libreria (A) e stile interno dentro LibriMela in
  stile LibriMela 4 / Apple Books; componenti in `ui/components.lua` (sezione «design
  system Mela»: `round_button`, `segmented`, `group`, `group_header`, `search_field`,
  `large_header`), tema `mela` predefinito con conversione una tantum
  (`Settings._mela_once`, chiave `mela_v012`). Documenti in `docs/development/`
  (inventario, test, revisione visiva, richieste a LibriMela, prossimi passi).
  Emulatore isolato: `scripts/emu-iso.sh` (display :87, profili `ko_home_iso_*`).
- 254 test automatici superati con LuaJIT nella CI (vedi `docs/TEST.md`; con lupa su
  Windows 6 test legati a percorsi e rinomine di Windows non passano), luacheck 0 avvisi in
  CI (`.luacheckrc`). Temi solo in grigi neutri: niente Sepia (v0.8.2).
- Stato delle funzioni per area (testato, simulato, da provare): `docs/STATO.md`.
- **SimpleUI (v0.9.0):** con SimpleUI attivo Tascabile si integra da solo tramite le sue
  API pubbliche (`ui/simpleui.lua`: BarInjection; `ui/simpleui_modules.lua`: moduli
  della Home). Stile interno `simpleui` (non sceglibile), sezioni Libreria · Novità ·
  Esplora · Altro, niente Home. Mai scrivere le impostazioni di SimpleUI né modificarne
  il codice. Senza SimpleUI tutto resta come prima. `App:rebuild` riempie `self.root`
  (non sostituisce `self[1]`, che SimpleUI avvolge con le sue barre) e, integrato, il
  ridisegno è a schermo intero.
- **v0.10.0:** «Continua» ha una regola sola, `Library:resume()` (testi in
  `ui/resume.lua`), usata da Home, scheda e moduli: mai indietro al capitolo 1, mai
  capitoli segnati come letti in automatico. Novità per capitolo (`known`/`new` nei file
  dei capitoli, schema 2 con migrazione). Le schermate registrano i listener in
  `on_enter` e li tolgono in `on_leave`; `App:_teardown()` chiude tutto una volta sola
  (anche da `onCloseWidget`). Liste paginate con `C.paged` (niente barra con una
  pagina). In WSL lanciare i test da Git Bash con `MSYS_NO_PATHCONV=1`, altrimenti
  `/tmp/...` diventa un percorso Windows e i file finiscono in una cartella `C:` dentro
  il repository.
- **Network Gateway** (client in `network/gateway.lua`, `docs/GATEWAY.md`): usare
  **solo** il Tascabile Network Gateway dell'utente, mai FlareSolverr direttamente (è
  privato su 127.0.0.1); nessuna eccezione per `http://` o la porta 8191. Indirizzo e
  token solo nelle impostazioni del plugin: mai nel codice, negli esempi versionati,
  nei test, nei log o nei messaggi d'errore. Su errore nessun nuovo tentativo.
  Le immagini di BatCave (pagine e copertine) passano dalla rotta
  `POST /v1/sources/batcave/image` (flag `gateway_images` della fonte), aggiunta al
  progetto Tascabile nel branch `feat/gateway-images` (pubblicato il 30/11/2026) e
  provata nell'emulatore con il server reale aggiornato (copertine e un capitolo).
- **Emulatore KOReader (WSL):** percorso MangaWorld completo provato su Colorsoft e
  Paperwhite (ricerca, catalogo, scheda, vai al capitolo, download, doppie pagine,
  lettore, fine capitolo, ritorno). Dettagli in `docs/TEST.md`.
- **Kindle reale:** solo la v0.1.0 è stata provata (un capitolo MangaWorld scaricato e
  aperto nel lettore); la v0.2.0 si apriva ma non permetteva di uscire (corretto nella v0.2.1). Le altre novità della v0.2.x non sono ancora state provate.
  Installate in seguito: v0.11.1 il 05/12 (con SimpleUI patchata; le correzioni di testo
  della v0.11.1 vengono da un controllo dei menu sul Kindle, non da una prova completa) e
  0.12.0-alpha.3 con LibriMela 4.0.0-alpha.11 il 06/12 (file verificati, **non provata in
  uso**). La alpha.4 non è sul Kindle. SimpleUI non è più installato sul Kindle.
  Dalla 0.12.0 alla 0.28.0 nessuna versione è stata provata sul Kindle: le prove sono test
  automatici ed emulatore. Da fare sul dispositivo: `docs/development/NEXT_TASKS.md`.
- MangaWorld: dominio `www.mangaworld.me`; HTML server-side (il JSON `$MC` di Paperback
  non esiste più). WeebCentral: raggiungibile, ID ULID. Read Comics Online:
  `403 cf-mitigated: challenge` su ogni pagina HTML per client non browser.
- Repository pubblico `DarkDragonkz/Tascabile-E-Ink`; la CI pubblica le release dai tag `vX.Y.Z`.
- **v0.12.0 (07/12/2026, release normale e «latest», autorizzata nella richiesta del
  redesign):** design «Mela». Tag sul ramo `feature/librimela-content` (commit 17bd732),
  unito poi a `main` con la PR #2. Aggiornamento dalla v0.11.1 provato nell'emulatore:
  `docs/development/RELEASE_STATUS.md`.
- **v0.12.0-alpha.4 (06/12/2026, prerelease coordinata con LibriMela 4.0.0-alpha.12,
  richiesta esplicita):** il fornitore di LibriMela passa `source` (nome della fonte) e
  `new_count` (capitoli nuovi) nelle voci; campi facoltativi, ignorati da SimpleUI.
  Poi resa **release normale e «latest»** su richiesta esplicita dell'utente: la 0.11.1
  non la propone (il suo updater accetta solo `vX.Y.Z`), le 0.12 alpha sì.
- **07/12/2026, merge su richiesta esplicita («Sì, fai il merge»):** la PR #1 ha unito
  `feature/librimela-content` (alpha.1–4) a `main` (merge commit `209e464`). Poi la PR #2
  (0.12.0–0.13.0) e la PR #3 (0.14.0–0.19.0); dopo la PR #3 il ramo è stato cancellato e si
  lavora solo su `main`.
- **v0.12.0-alpha.3 (06/12/2026, prerelease pubblicata su richiesta esplicita):** per
  LibriMela 4.0.0-alpha.11: aspetto di LibriMela
  dentro LibriMela 4 tramite la sua **UI Integration API 1** (`ui/librimela.lua`; contratto
  `docs/development/UI_API.md` del repository LibriMela): barre di LibriMela, stile e tema
  interni `librimela`, menu come fogli d'azioni, `host_origin` dal fornitore. Stessa regola
  di SimpleUI: solo `package.loaded`, nessuna dipendenza; senza LibriMela nulla cambia.
- **v0.12.0-alpha.2 (06/12/2026, prerelease pubblicata su richiesta esplicita):** per
  LibriMela 4.0.0-alpha.10: `describe(path)` del fornitore (serie, capitolo, fonte,
  copertina) per la tendina del lettore; `Bridge.state.reading` annota il capitolo aperto.
- **v0.12.0-alpha.1 (06/12/2026, prerelease pubblicata su richiesta esplicita):** ramo
  `feature/librimela-content`: fornitore anche per LibriMela 4 (registro
  `librimela/content/registry`), `owns` della cache online, updater con versioni di
  prova (la finale viene dopo l'alpha). Tag con «-» → prerelease GitHub, mai «latest».
- **v0.11.1 (05/12/2026):** solo correzioni di testo (percorsi di menu sbagliati nei
  messaggi e in `docs/GATEWAY.md`), trovate controllando il Kindle.
- **v0.11.0 (05/12/2026, pubblicata su richiesta esplicita):** Home e Library di
  SimpleUI unificate. L'utente ha **autorizzato modifiche a SimpleUI solo in un ramo o
  checkout separato**, consegnate come patch (ramo `feat/external-content` su `f237b22`,
  SimpleUI 3.1.1, in `~/sui-dev/simpleui.koplugin` in WSL): mai sulla copia installata,
  mai sul repository originale, niente codice di Tascabile o di una fonte in SimpleUI.
  L'estensione è generica: `features/library/sui_external_content.lua` (registro di
  fornitori, `API_VERSION = 1`, `keepLibrary`). Lato Tascabile: `ui/simpleui_library.lua`
  (fornitore, si registra solo se l'API c'è) e `ui/simpleui_continue.lua` (modulo Home).
  Identità: chiave `fonte:id`; un CBZ è di Tascabile solo se il percorso è in
  `library.paths` e la serie è in libreria. Provenienza: `opts.origin` in
  `Tascabile:open`, `Bridge.state.origin` attraverso il lettore, `App.entry` per
  «indietro». La patch di SimpleUI **non** è pubblicata (resta nel ramo locale e in
  `dist/simpleui-patch/`); non installare sul dispositivo senza richiesta.
  Prove: `docs/TEST.md`; emulatore con `SUI_DIR=… scripts/emulatore.sh start colorsoft`.

## 4. Architettura (dettagli in `docs/ARCHITETTURA.md`)

- `main.lua` aggiunge la cartella del plugin a `package.path` **in modo permanente**
  (il PluginLoader la toglie dopo il caricamento). Tutti i moduli: `tascabile/...`.
- Rete solo in sottoprocessi (`tascabile/network/async`); **solo il processo principale
  modifica libreria e UI**.
- Tutte le richieste passano da `tascabile/network/http` (https, host consentiti,
  limiti, Cloudflare, retry). Mai `verify = "none"`: dalla 0.25.0
  `network/transport_koreader` chiede sempre `verify = "peer"` con il bundle di KOReader o
  quello di sistema; senza bundle nessuna richiesta HTTPS parte (0.27.0). `Http:_check_dns`
  rifiuta i nomi di fonti e immagini che risolvono verso la rete locale (gateway escluso).
- La coda (`downloads/queue.lua`) aspetta per ambito: interruttori per rete, Network Gateway e
  fonte (non salvati), tentativi contati per capitolo (dalla 0.23.0).
- Lettura sempre con il lettore nativo (CBZ), via `tascabile/reader/bridge`.
- Persistenza con `tascabile/storage/store` (atomica, backup, migrazioni). Per cambiare
  lo schema: aumentare `schema` e aggiungere una migrazione, mai riscrivere i dati
  esistenti senza migrazione. Preservare gli ID (`fonte:id`).
- Parser = funzioni pure `Fonte.parse_*` testate su fixture reali.

## 5. Come lavorare

1. Leggere questo file, `README.md`, `docs/ARCHITETTURA.md` e i moduli coinvolti.
2. Per una fonte: catturare pagine reali in `fixtures/<fonte>/<nome>-AAAA-MM.html`
   (client HTTP semplice, mai bypass), scrivere/aggiornare il parser e i test.
3. Per la UI: rispettare `docs/DESIGN.md` (paginazione, niente animazioni, testo in
   grigi, aree di tocco ampie); aggiungere il caso a `tests/test_ui_smoke.lua` e
   verificare che la schermata entri nell'altezza (`assert_fits`). Dalla v0.8.0 ci
   sono **tre stili** (`ui/style.lua`, scelti dall'utente) e la modalità **bianco e
   nero**: ogni modifica va provata in tutti e tre gli stili, su Colorsoft e
   Paperwhite (il test "tre stili ×" lo fa per le misure).
4. Verificare: `luajit scripts/check_syntax.lua .`,
   `luacheck --no-color tascabile.koplugin tests scripts` (0 avvisi) e `luajit tests/run.lua`;
   poi nell'emulatore KOReader in WSL con `scripts/emulatore.sh start colorsoft` e
   `start paperwhite` (tocchi e screenshot: vedi l'intestazione dello script).
   Attenzione: mai chiamare un metodo del widget principale come un campo letto da
   UIManager (`toast`, `modal`, `invisible`…): vedi `ui/app.lua`.
   (su Windows `python scripts/lua.py …`, con `pip install lupa`).
5. Pacchetto: `python scripts/package.py`. Versione in
   `tascabile/core/context.lua` (`Context.VERSION`) + `CHANGELOG.md`; il tag `vX.Y.Z`
   deve coincidere (la CI lo controlla). Passi della release in `CONTRIBUTING.md`; esito in
   `docs/development/RELEASE_STATUS.md`.
6. Consegna: file cambiati, test eseguiti, cosa resta da provare sul Kindle.

## 6. Prossimi passi suggeriti (non approvati)

Elenco aggiornato alla 0.28.0: `docs/development/NEXT_TASKS.md` (prima di tutto la prova sul
Kindle). Qui sotto la lista storica.

0. **29/11/2026, prima prova sul Kindle:** capitolo MangaWorld scaricato, CBZ aperto
   nel lettore nativo (foto dell'utente). Idee per la v0.2 e convivenza con il plugin
   *Apple Books Experience* dell'utente: `docs/PROGETTI-SIMILI.md`.
1. **Fase 8 — prova sul Kindle Colorsoft** con screenshot e `crash.log`; correggere
   layout, font, refresh e tempi.
2. ~~Mockup visivi delle schermate per validare il design prima delle rifiniture.~~ Fatto:
   mockup approvato, redesign nelle 0.17.0–0.19.0.
3. Rifinitura della resa a colori sul Kaleido (palette, saturazione dell'accento).
4. Integrazioni AniList/MyAnimeList (fase successiva, non bloccante).
