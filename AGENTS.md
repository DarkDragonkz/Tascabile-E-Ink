# Tascabile E-Ink — istruzioni per gli assistenti AI

Il codice e lo stato Git sono la fonte di verità: se questo file diverge, mostrare l'evidenza e
correggerlo. Per modificare questo file o un documento per gli agenti usare la skill
`.claude/skills/writing-for-agents`.

| Cosa serve | Dove |
|---|---|
| Stato attuale, prove sul Kindle, decisioni di design | `docs/development/CHECKPOINT.md` |
| Lavori decisi e non ancora fatti | `docs/development/NEXT_TASKS.md` |
| Limiti aperti, cosa guardare sul Kindle | `docs/development/KNOWN_LIMITATIONS.md` |
| Moduli, livelli, ciclo di vita, ADR | `docs/ARCHITETTURA.md` |
| Stili, temi, bianco e nero, principi E-Ink | `docs/DESIGN.md` |
| Comandi dei test e tipi di prova | `docs/TEST.md` |
| Controlli, regole per test e screenshot, release | `CONTRIBUTING.md` |
| Network Gateway | `docs/GATEWAY.md` · sicurezza: `SECURITY.md` |
| Regole condivise con LibriMela: KOReader, UI E-Ink, LuaJIT, integrazione tra plugin, dati, emulatore, release | 7 skill in `.claude/skills/` (`koreader-development`, `eink-ui-engineering`, `luajit-performance`, `koreader-plugin-integration`, `koreader-data-integrity`, `koreader-emulator-testing`, `koreader-release-engineering`), uguali byte per byte a quelle di LibriMela |
| Storia | `CHANGELOG.md`; report e diari chiusi in `docs/archivio/` |

## 1. Identità

- Plugin KOReader (`tascabile.koplugin`) per cercare, organizzare, scaricare e leggere manga e
  comics. Interfaccia in italiano. Licenza AGPL-3.0-or-later. Proprietario: DarkDragonkz.
- **Dispositivi:** Kindle Colorsoft (colori, KOReader `kindlehf`) e **tutti i Kindle Paperwhite**
  (bianco e nero). Risoluzioni: matrice in `NEXT_TASKS.md` §1, da unificare.
- **KOReader:** le release stabili degli ultimi 12 mesi (decisione dell'08/12/2026).
- Progetto **separato** da [Tascabile per Paperback](https://github.com/DarkDragonkz/Tascabile)
  e da LibriMela: non modificare quei repository da qui.

## 2. Regole del proprietario (vincolanti)

**Repository e Git**
- Repository pubblico `DarkDragonkz/Tascabile-E-Ink` (autorizzato il 30/11/2026). Altri repository o
  cambi di visibilità richiedono una nuova autorizzazione.
- Solo `main`: commit piccoli e push senza chiedere; tag e release ordinarie in autonomia. Dopo
  ogni release, la prova E-3: nell'emulatore, su una copia del profilo del Kindle che resta sul
  PC, Tascabile si aggiorna dal menu Aggiornamenti alla nuova release; riavvio senza errori e dati
  uguali prima e dopo. Nel CHECKPOINT si registra come «emulatore con copia del Kindle»
  (procedura in `docs/TEST.md`). Niente force push. L'installazione sul Kindle la fa solo l'utente.

**Fonti e rete**
- Fonti approvate: **MangaWorld** (priorità: è la fonte italiana), **Atsumaru** (`atsu.moe`, dal
  12/12/2026, prima fonte inglese, al posto di MangaDot), **WeebCentral**, **Read Comics Online** e
  **BatCave** (queste due tramite il Network Gateway). comix.to scartato: token anti-bot sull'API.
  MangaDot tolta il 12/12/2026 (più lingue, id dei capitoli legati al gruppo di traduttori): le sue
  serie restano «non più disponibili» con tutti i dati (`Registry.gone`); lo spostamento automatico
  su Atsumaru è stato tolto nella 0.39.0. Una fonte tolta resta solo come nome da mostrare
  (`FORMER_NAMES` in `sources/registry.lua`), mai cancellata dai dati.
  Una fonte con più versioni dello stesso capitolo (gruppi) usa il **numero** come id del
  capitolo e sceglie la versione solo al download (vedi `sources/atsu.lua`). Nessuna nuova fonte senza
  autorizzazione. Estensioni delle fonti solo descrittive in JSON (indirizzi, selettori, filtri):
  mai codice Lua scaricato ed eseguito.
- Non aggirare DRM, paywall, CAPTCHA o verifiche. Unica eccezione approvata: il **Network Gateway
  self-hosted dell'utente** (con il suo FlareSolverr) per le fonti protette da Cloudflare;
  facoltativo, spento finché l'utente non inserisce indirizzo e token. Mai FlareSolverr
  direttamente, mai servizi pubblici o di terzi. Se il gateway non risponde: errore esplicito, nessun
  nuovo tentativo.
- Indirizzo e token del gateway solo nelle impostazioni del plugin: mai nel codice, negli esempi,
  nei test, nei log o nei messaggi d'errore.
- Certificati HTTPS sempre verificati (`verify = "peer"` in `network/transport_koreader.lua`); non
  indebolire i controlli su indirizzi, backup, CBZ e token.

**Aggiornamenti del plugin**
- Solo da GitHub Releases del progetto, solo dopo aver verificato lo `.sha256` della release; mai
  dall'ultimo commit di un ramo. Controllo automatico una volta al giorno con la rete già attiva
  (disattivabile); installazione **sempre con conferma**.

**Dispositivo e dipendenze**
- Nessuna dipendenza che KOReader non includa: niente Node, Python o binari sul dispositivo;
  Rust/C/WASM solo con necessità dimostrata.
- Ogni modifica dell'interfaccia va provata dentro LibriMela (e, per Esplora e Altro, senza),
  su Colorsoft e Paperwhite, a colori e in bianco e nero (`docs/DESIGN.md`).
- Tascabile si usa **dentro LibriMela 4** (UI API), con lo stile **Mela**: dalla 0.40.0
  (decisione dell'utente del 13/12/2026) niente Home, Libreria, Cronologia, stili o temi propri;
  non reintrodurli. L'accento arancio di Mela solo sugli schermi a colori.
- «Segna tutto come letto» è reversibile: **mai** con conferma.

**Prove e onestà**
- Non dichiarare funzionante ciò che non è verificato: distinguere test automatici, emulatore e
  Kindle (`docs/TEST.md`). Nessuna misura di prestazioni o autonomia senza il dispositivo.
- Le prove sul Kindle le fa l'utente e le comunica in chat: registrarle nella tabella «Prove sul
  Kindle» di `CHECKPOINT.md` (versione, data, esito).
- Download veri solo con il Network Gateway di prova (`FAKEGW=1` con `scripts/emu-iso.sh`): mai il
  gateway vero dell'utente né contenuti reali in test, fixture e screenshot.
- Niente segnaposto al posto delle implementazioni; milestone piccole e verificabili.

**Altri plugin**
- **LibriMela:** solo tramite `package.loaded`, nessuna dipendenza. Prima di usare una funzione
  dell'API controllare `API_VERSION` e che la funzione esista (`MINOR` non basta); se manca,
  ripiegare sui widget di Tascabile nello stile Mela. Senza LibriMela attivo Tascabile si apre su
  Esplora ridotta (Novità, ricerca, fonti) e Altro, con la riga «Per Libreria e Cronologia attiva
  LibriMela». Contratti nel repository LibriMela (`CONTENT_API.md`, `UI_API.md`).
- **SimpleUI:** dalla 0.37.0 Tascabile non si integra più con SimpleUI (decisione dell'utente del
  13/12/2026). Nessun controllo né ripiego per «SimpleUI installato o attivo»; non reintrodurli.
  Mai scrivere le impostazioni di SimpleUI. Storia in `docs/archivio/SIMPLEUI.md`.

## 3. Insidie note

- `package.path`: il PluginLoader (v2026.03, v2026.07.2) mette la cartella del plugin in testa
  durante il `dofile` di `main.lua` e poi la lascia in coda (`PluginLoader:loadPlugins`), quindi i
  moduli caricati dopo si trovano. Il controllo in testa a `main.lua` la aggiunge solo se manca e
  con queste versioni non scatta mai. Tutti i moduli si chiamano `tascabile/...`.
- Mai un metodo del widget principale con il nome di un campo che UIManager legge (`toast`,
  `modal`, `invisible`…): vedi `ui/app.lua`.
- Dentro LibriMela, `App:rebuild` riempie `self.root` e non sostituisce `self[1]`: LibriMela lo
  avvolge con le sue barre.
- «Continua» ha una regola sola, `Library:resume()` (testi in `ui/resume.lua`): mai indietro al
  capitolo 1, mai capitoli segnati come letti in automatico.
- Persistenza: per cambiare lo schema aumentare `schema` e aggiungere una migrazione; mai riscrivere
  i dati esistenti senza migrazione; preservare gli ID `fonte:id`.
- In WSL da Git Bash usare `MSYS_NO_PATHCONV=1`, altrimenti `/tmp/...` diventa un percorso Windows e
  i file finiscono in una cartella `C:` dentro il repository.
- L'emulatore disegna sempre a colori: il Paperwhite si simula con «Colori: bianco e nero». Uso e
  tocchi degli emulatori nell'intestazione di `scripts/emu-iso.sh` (isolato, profili
  `ko_home_iso_*`, `OFFLINE=1` senza Internet) e di `scripts/emulatore.sh`. Con `emu-iso.sh`
  cartelle e display sono sempre propri: `~/koreader-dev` è dell'utente e non si tocca, quindi si
  passano `KODEV`, `ISO`, `OUT` e `DISP` (Tascabile usa i display :77 e :93), per esempio
  `KODEV=~/tasc-dev ISO=~/tasc-dev/emu-iso/koreader OUT=~/tasc-dev/out DISP=:77 scripts/emu-iso.sh start colorsoft prova`.
  Gli emulatori della sessione di LibriMela (display :78, :79 e :81) non vanno toccati.
- `git` si lancia da Windows, mai dentro WSL su `/mnt/c` o `/mnt/d` (lento). Una versione di
  LibriMela per l'emulatore si estrae da Windows con `git -C <clone di LibriMela> archive REF` e
  `tar -x` in WSL, poi `emu-iso.sh librimela <cartella>`.
- Le sessioni non scrivono mai sul Kindle, né via MTP né in altro modo: l'installazione la fa
  l'utente. Le prove sui dati veri si fanno su una copia del profilo, sul PC.

## 4. Come lavorare

1. Leggere questo file, `docs/ARCHITETTURA.md` e i moduli coinvolti.
2. Per una fonte: catturare pagine reali in `fixtures/<fonte>/<nome>-AAAA-MM.html` (client HTTP
   semplice, mai bypass), scrivere o aggiornare il parser (funzione pura `Fonte.parse_*`) e i test.
3. Per la UI: rispettare `docs/DESIGN.md`; aggiungere il caso a `tests/test_ui_smoke.lua` e
   verificare che la schermata entri nell'altezza (`assert_fits`).
4. Verificare con i controlli di `CONTRIBUTING.md` (sintassi, luacheck a 0 avvisi, test), poi
   nell'emulatore.
5. Release: passi in `CONTRIBUTING.md`; il tag `vX.Y.Z` deve coincidere con `Context.VERSION`.
6. Consegna: file cambiati, test eseguiti, cosa resta da guardare sul Kindle.
