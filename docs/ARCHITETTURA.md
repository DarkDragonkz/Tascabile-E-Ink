# Architettura

## Struttura

```text
Tascabile-E-Ink/
├── tascabile.koplugin/            ← la cartella da copiare in koreader/plugins/
│   ├── _meta.lua                  nome e descrizione nel menu Plugin di KOReader
│   ├── main.lua                   ingresso: menu, azioni Dispatcher, eventi del lettore
│   ├── icons/                     icone SVG (tratto; in modalità notte le inverte lo schermo)
│   └── tascabile/                 tutti i moduli, con prefisso unico
│       ├── core/        context (servizi condivisi), model (ID e capitoli), updater (GitHub Releases)
│       ├── sources/     base (contratto), registry, mangaworld, weebcentral, readcomicsonline, batcave
│       ├── network/     http (sicurezza, retry, limiti), transport_koreader (HTTPS verificato),
│       │                async (sottoprocessi), covers, gateway (Network Gateway), status (offline)
│       ├── storage/     store (file atomici), library, settings, importer, backup
│       ├── downloads/   worker (capitolo → CBZ), queue (coda persistente, attese per ambito),
│       │                early (anteprima: leggere mentre scarica), zip (scrittura/verifica), spread e image_koreader (doppie pagine)
│       ├── reader/      bridge (apertura nel lettore nativo, direzione, ripresa)
│       ├── ui/          app (finestra e navigazione), components, grid, theme, style, sheet,
│       │                integrazione con LibriMela (librimela, librimela_library), screens/*
│       └── util/        html, url, text, hash, sha256, fs, serialize, json, imagesize
├── tests/               test offline (fixture reali) e simulati (stub KOReader); bench.lua (misure)
├── fixtures/            pagine HTML reali delle fonti
├── scripts/             lua.py (LuaJIT su Windows), check_syntax.lua, package.py; emulatore
│                        (emulatore.sh, emu-iso.sh, nonet.c, kindlefs.c) e gateway di prova (fake_gateway.py, provagw.c)
├── .luacheckrc          regole di luacheck (CI)
└── docs/                architettura, design, test, gateway; development/ (stato e
                         prossimi passi); archivio/ (report e diari chiusi)
```

Dipendenze a runtime: solo ciò che KOReader include (LuaJIT, FFI, LuaSocket,
LuaSec, LuaFileSystem, widget). Nessun binario compilato, nessun Node.js o Python
sul dispositivo. Python serve solo sul PC per i test su Windows e per creare lo ZIP.

### Livelli

| Livello | Cartella | Dipende da | Non dipende da |
|---|---|---|---|
| Utilità | `util/` | Lua e, dove serve, `ffi` | Tutto il resto |
| Rete | `network/` | `util/` | `ui/`, `storage/` (tranne `covers` per la cache) |
| Fonti | `sources/` | `network/`, `util/` | `ui/`, `storage/` |
| Dati | `storage/` | `util/` | `network/`, `ui/` |
| Download | `downloads/` | `storage/`, `sources/`, `network/` | `ui/` |
| Nucleo | `core/` | tutti i livelli sotto | `ui/` (l'updater chiede conferme tramite l'`app` che riceve) |
| Interfaccia | `ui/` | `core/` e i livelli sotto | — |
| Lettore | `reader/bridge.lua` | `core/`, KOReader | — |

Nessun modulo di `storage/`, `network/`, `sources/` o `downloads/` richiede `tascabile/ui/`
(controllo: grep). Eccezioni ammesse: `require("ui/uimanager")` di KOReader in `queue.lua`, per
pianificare il tentativo successivo (nei test lo sostituisce `queue.schedule`), e `logger`.

## Flusso dei dati

```text
UI (schermate) ──task──► network/async ──fork──► sources/<fonte> ──► network/http ──► transport_koreader
     ▲                         │                      (parser puri)        (https, host, limiti)
     │◄──── risultato serializzato (pipe) ───┘
     │
     ├──► storage/library  (solo nel processo principale)
     └──► downloads/queue ──fork──► downloads/worker ──► CBZ verificato ──► reader/bridge ──► ReaderUI
```

Regola: i sottoprocessi fanno solo rete e filesystem; **solo il processo principale
modifica libreria e UI** (un sottoprocesso ha una copia della memoria e le sue
modifiche andrebbero perse).

## Ciclo di vita

- **Context**: un solo oggetto per sessione di KOReader (impostazioni, libreria, coda, client di
  rete). `reload_gateway()` sostituisce il client del gateway quando cambiano indirizzo o token; le
  fonti seguono il cambio perché leggono `ctx.gateway`.
- **Risultati asincroni legati alla configurazione**: un risultato arrivato da un sottoprocesso si
  applica solo se l'oggetto gateway è ancora quello di partenza (download con `gateway_at_start`,
  «Verifica il Network Gateway», «Verifica connessione», `remember_gateway_status(..., from)`).
- **Coda**: un solo timer (`wake_token`) per l'attesa più breve; un timer vecchio non fa nulla se
  il token è cambiato. Pausa, ripresa e «Riprova» azzerano le attese dei capitoli; `network_back()`
  (risveglio, Wi-Fi) riprova subito ogni ambito fermo.
- **Schermate**: `App:task(owner, …)` lega i sottoprocessi alla schermata che li ha chiesti e
  `cancel_tasks` li annulla alla chiusura; gli eventi della coda si ascoltano solo tra `on_enter` e
  `on_leave`.

## Scelte lasciate di proposito

- **`ui/present.lua`** apre i dialoghi al giro successivo di UIManager: difesa contro un vecchio
  difetto di `toast`, innocua, tenuta contro regressioni dello stesso tipo.
- **Chiave delle serie locali legata al percorso**: cambiarla richiederebbe una migrazione dei dati
  dell'utente; «Ricontrolla» recupera una cartella spostata.
- **Moduli grandi** (`ui/screens/series.lua`, `ui/components.lua`): da dividere solo insieme a prove
  sul dispositivo (vedi `docs/development/NEXT_TASKS.md`).

## Decisioni architetturali (ADR)

### ADR-001 — Plugin autonomo con finestra propria, non sostituzione del FileManager
*Contesto:* Project: Title e bookshelf sostituiscono o affiancano il FileManager.
*Decisione:* Tascabile è una finestra a schermo intero aperta dal menu (☰ →
Tascabile), con quattro sezioni e pile di navigazione indipendenti. Il FileManager
resta intatto e i CBZ sono normali file apribili anche da lì.
*Conseguenze:* nessun conflitto con altri plugin; disinstallazione reversibile.

### ADR-002 — Persistenza: file Lua di dati, non SQLite
*Opzioni:* SQLite (lua-ljsqlite3 è in KOReader) oppure file serializzati.
*Decisione:* `storage/store.lua` scrive tabelle di soli dati con scrittura atomica
(`.tmp` → `rename`), un backup `.bak` al giorno, ripristino automatico in caso di
file corrotto (il file danneggiato resta come `.corrupt`), versione dello schema e
migrazioni ordinate, blocco dei downgrade. La libreria è divisa in un indice piccolo
(`library.lua`) e un file per serie (`chapters/<hash>.lua`) caricato solo quando serve.
*Perché:* i volumi sono piccoli (centinaia di serie), i test girano ovunque senza
librerie native, i file sono leggibili e ripristinabili a mano. Le scritture avvengono
solo su eventi (azioni dell'utente, chiusura del capitolo), mai a ogni pagina.
*Rivalutare se:* la libreria supera qualche migliaio di serie.

### ADR-003 — Lettore: motore nativo di KOReader su CBZ
*Opzioni:* (a) lettore minimale proprio con lettura progressiva; (b) motore nativo
su CBZ scaricato.
*Decisione:* (b). Ogni capitolo diventa un CBZ (in cache per la lettura "online", in
`Tascabile/` per i download) e si apre con `ReaderUI:showReader`.
*Vantaggi:* zoom, ritaglio bordi, adatta a larghezza/pagina, doppia pagina in
orizzontale, rotazione, contrasto, colore/grigi, refresh, luce e temperatura sono
quelli maturi di KOReader; progressi affidabili; file apribili anche dal FileManager.
*Svantaggi:* KOReader apre documenti completi (vedi sotto «Leggere mentre scarica»); nessuna
navigazione sequenziale per vignette (KOReader offre solo lo zoom su una vignetta con
pressione lunga). La lettura webtoon verticale usa la modalità a scorrimento
continuo di KOReader (*Menu → Pagina → Scorrimento continuo*).
*Dettagli:* prima dell'apertura si imposta `inverse_reading_order` (manga RTL) e
`last_page`, **solo se** il file non ha già preferenze. I progressi tornano in
Tascabile da `onPageUpdate`/`onCloseDocument`.

*Leggere mentre scarica (0.49.0, T-7).* Il motore resta quello di KOReader: `downloads/early`
scrive un'**anteprima**, un CBZ con le pagine arrivate e un segnaposto per ognuna delle altre, al
percorso del CBZ definitivo.
- La scrive solo il processo principale, dai file della cartella di lavoro. Il worker divide le
  doppie pagine appena arrivano: le pagine sono in ordine, quindi quelle pronte hanno già il numero
  definitivo e cambiano solo i segnaposto (`Early:page_of`).
- L'archivio cresce solo in coda (`zip.grow`): chi l'ha già aperto legge ancora gli stessi dati.
  Alla fine il CBZ verificato del worker prende il suo posto con `rename`; la marca `anteprima` nella
  cartella di lavoro dice al worker che quel file si può sostituire.
- Il documento si ricarica (`ReaderUI:reloadDocument`) **solo quando si arriva a un segnaposto**: un
  refresh dove serve, non uno per pagina. Nello scorrimento continuo già sull'ultima pagina pronta,
  perché la successiva è in vista.
- L'anteprima non entra mai in `library.paths`. I progressi si fermano all'ultima pagina arrivata e
  mai all'ultima del capitolo, quindi non segnano «letto» né scrivono ad AniList; `onEndOfBook` su
  un'anteprima aspetta la pagina.
- Serve spazio per pagine, anteprima e CBZ insieme: se manca si aspetta il capitolo intero. Alla
  partenza `Queue.new` toglie le anteprime rimaste; se KOReader ne sta riaprendo una
  (`left_early`), il capitolo si richiede.
- (0.49.2) Il capitolo che l'utente aspetta passa davanti a uno aperto in anticipo e lasciato a metà
  (`Queue:_give_way`): le pagine restano e quello riprende dopo.
- (0.49.2) KOReader ricorda le pagine disegnate per file, data e numero: ogni versione dell'anteprima
  ha una data sua, a passi di due secondi (vfat) e nel passato, così non coincide con il CBZ finito.
- (0.49.2) L'anteprima non prende il suo posto se le pagine sono già tutte arrivate, e alla
  registrazione un file di dimensione diversa da quella del worker non è un capitolo scaricato.

*Capitolo successivo da solo (0.49.0, T-8).* `Queue:prefetch` mette in coda un lavoro `prefetch`,
temporaneo e invisibile (`Queue:jobs`, `state`, `pending_count`): parte solo se non c'è altro in coda,
lascia il posto a qualunque richiesta (le pagine restano) e se fallisce sparisce senza avvisi, senza
pausa e senza attese. Toccato dall'utente diventa una lettura normale («Annulla» lo toglie). Rete e
interruttore si ricontrollano quando arriva il suo turno; spegnere l'interruttore lo ferma subito.

### ADR-004 — Rete in sottoprocessi annullabili
LuaSocket è bloccante. Ogni richiesta (ricerca, scheda, copertina, capitolo) gira in
un sottoprocesso (`ffi/util.runInSubProcess`); il processo principale controlla con
`UIManager:scheduleIn` e riceve il risultato serializzato. Uscire da una schermata
annulla i suoi lavori (SIGKILL). Le copertine si scaricano una alla volta e i
ridisegni vengono raggruppati (un refresh parziale ogni 0,8 s al massimo).

### ADR-005 — Parser HTML a segmenti
Le pagine sono grandi (400–750 KB). Invece di un DOM completo, `util/html.lua`
individua il blocco interessato (classe/id) e ne estrae attributi e testo con il
conteggio dell'annidamento. I parser sono funzioni pure testate sulle fixture reali.
Nessun JavaScript dei siti viene eseguito.

### ADR-006 — Cortesia verso le fonti
Intervallo minimo per gli host configurati (MangaWorld 1 s, WeebCentral 2 s,
RCO 1 s), condiviso dai sottoprocessi tramite un file di stato con lock.
La coda scarica un capitolo alla volta e attende 2 s prima del successivo.
I retry del client diretto usano un'attesa crescente. Il Network Gateway mantiene
un solo tentativo per richiesta.

### ADR-007 — Sicurezza
- Solo `https://`; host consentiti per ogni fonte (redirect compresi); vietati IP
  privati, porte non standard, credenziali nell'URL. Dalla 0.24.0 sono rifiutate anche le
  forme numeriche insolite (`127.1`, intere, esadecimali, ottali) e il multicast; dalla
  0.26.0 anche gli host con il punto finale (`localhost.`). La rete CGNAT `100.64.0.0/10`
  resta consentita: è quella di Tailscale, usata per raggiungere il Network Gateway
  (`util/url.lua`).
- Connessioni tenute aperte: `network/keepalive.lua`, solo HTTPS, solo GET e solo dentro
  `Worker.download` (le pagine di un capitolo). Una connessione si riusa dopo una risposta letta
  tutta e di lunghezza nota; a ogni dubbio si chiude. Il Network Gateway (`Http:raw`) resta a una
  connessione per richiesta. Certificato e nome host si controllano all'apertura, come sempre.
- TLS (dalla 0.25.0): `network/transport_koreader.lua` chiede sempre `verify = "peer"` con
  `data/ca-bundle.crt` di KOReader o i certificati di sistema; mai `verify = "none"`. Senza
  nessun bundle nessuna richiesta HTTPS parte (dalla 0.27.0 anche verso le fonti). Il
  controllo del nome host è quello del LuaSec della build di KOReader.
- DNS (dalla 0.27.0): `Http:_check_dns` risolve il nome prima delle richieste alle fonti, alle
  loro immagini e a GitHub e rifiuta gli indirizzi della rete locale; il Network Gateway (che
  passa da `Http:raw`) è escluso. Copertine: al massimo 10000 pixel per lato e 16 milioni di
  pixel, letti con `util/imagesize` prima della decodifica.
- Limiti: 6 MB per pagina HTML, 30 MB per immagine, 250 MB per capitolo, 2 MB per
  copertina, 20 MB per il pacchetto di aggiornamento, 8 MB per la directory centrale di un
  ZIP (0.24.0); spazio libero minimo configurabile prima di ogni download.
- Ogni immagine è controllata (firma JPEG/PNG/WebP/GIF) prima di finire nel CBZ.
- Nomi di file ripuliti (niente `..`, separatori, caratteri non validi su FAT);
  ogni percorso è verificato dentro la cartella di Tascabile prima di scrivere o
  cancellare (`text.is_inside`, controllo testuale); lo ZIP rifiuta voci con percorsi
  pericolosi.
- Un parser legge la sintassi dei file di dati prodotti dal plugin senza eseguirla.
  Il ripristino di un backup controlla anche lo schema, i riferimenti tra file e, dalla
  0.24.0, che i percorsi dei download non passino da `..` (dalla 0.26.0 sono ammessi
  anche i percorsi relativi: sul Kindle la cartella dati di KOReader è «.»).
- Nessuna telemetria; nessun dato personale raccolto. Limiti noti: `SECURITY.md`.

### ADR-008 — ID stabili
Serie `fonte:id` con l'id più stabile dell'URL (MangaWorld `linkId/slug` come in
Tascabile; WeebCentral ULID senza slug; RCO slug). Capitoli con l'id della fonte. Un
cambio di titolo non duplica la serie e non perde i progressi.

### ADR-009 — Doppie pagine divise nel CBZ (v0.2.0)
*Contesto:* prima prova sul Kindle, MangaWorld serve alcuni capitoli come scansioni
con due tavole affiancate; in verticale risultano piccole.
*Decisione:* durante il download (nel sottoprocesso) le dimensioni si leggono
dall'intestazione (`util/imagesize`, senza decodificare); un'immagine con
larghezza > 1,1 × altezza viene decodificata con `ui/renderimage`, ritagliata con
`Blitbuffer:viewport` e salvata in due JPEG (qualità 90) in ordine di lettura (manga:
destra poi sinistra). L'originale non entra nel CBZ, ma se qualcosa non riesce si usa
l'immagine intera. Limite 40 Mpx per la memoria.
*Alternative scartate:* ruotare la pagina (KOReader lo fa già con la rotazione dello
schermo); dividere al momento della lettura (il lettore nativo apre documenti fissi).

### ADR-010 — Fine del capitolo gestita da Tascabile (v0.2.0)
*Contesto:* l'azione di fine documento di KOReader è globale e può essere cambiata
da altri plugin (es. *Apple Books Experience* imposta la scheda di stato).
*Decisione:* per i soli documenti della libreria si avvolge `onEndOfBook` dell'istanza
`ui.status` del lettore aperto (idea di suwayomi.koplugin): Tascabile segna il
capitolo come letto e propone *Capitolo successivo / Torna a Tascabile / Resta qui*.
Con l'impostazione "Come KOReader" il gestore nativo resta l'unico. Il capitolo
successivo si apre con `ReaderUI:switchDocument` nello stesso lettore.

### ADR-011 — Attese della coda per ambito (v0.22.0–v0.23.0)
*Contesto:* senza rete, con il Network Gateway fermo o con una fonte giù, i capitoli in coda
diventavano «non riusciti», e un solo contatore di attese era condiviso da tutta la coda.
*Decisione:* `downloads/queue.lua` tiene un interruttore per ambito (`network`, `gateway`,
`source:<id>`), solo in memoria. Un errore apre l'interruttore del suo ambito: senza rete si
ferma tutto, un gateway fermo ferma solo le fonti che lo usano, una fonte giù solo i suoi
capitoli. Nuovi tentativi dopo 1, 2, 5, 10 minuti e poi uno ogni 30; una risposta della fonte
chiude gli interruttori del capitolo. Le attese si contano per capitolo: con il dispositivo in
rete, dopo 4 attese il capitolo non riesce e la coda prosegue (0.22.1).

## Contratto delle fonti

Vedi l'intestazione di `tascabile/sources/base.lua`. Per aggiungere una fonte:
1. creare `tascabile/sources/<id>.lua` con `Base.extend{…}` e i metodi del contratto;
2. scrivere i parser come funzioni pure `Fonte.parse_*`;
3. catturare le pagine reali in `fixtures/<id>/` e scrivere i test;
4. registrare il modulo in `sources/registry.lua`.

## Cartelle sul dispositivo

| Cosa | Dove |
| --- | --- |
| Plugin | `/mnt/us/koreader/plugins/tascabile.koplugin/` |
| Dati (libreria, impostazioni, coda, copertine, cache) | `/mnt/us/koreader/settings/tascabile/` |
| Download | `/mnt/us/Tascabile/Manga/` o `…/Comics/` (configurabile). I nuovi percorsi includono suffissi derivati dagli ID della serie e del capitolo. I percorsi registrati in precedenza restano validi. |
| Capitoli letti online | `…/settings/tascabile/cache/online/` (limite predefinito 300 MB, superabile mentre un capitolo è in apertura o in lettura) |
| Mappa dei file della cache online | `…/settings/tascabile/online_names.lua` (`storage/online_names.lua`): per ogni file a hash, serie, capitolo, data del download e nome del capitolo; al massimo 500 voci, tolte le più vecchie per data di download; scrittura atomica senza fsync. Resta quando la cache si svuota; si cancella con la cartella `settings/tascabile/`. |

Su dispositivi diversi dal Kindle la cartella predefinita dei download è
`<cartella home di KOReader>/Tascabile`.
