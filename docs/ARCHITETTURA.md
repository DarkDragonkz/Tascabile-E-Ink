# Architettura

## Struttura

```text
Tascabile-E-Ink/
├── tascabile.koplugin/            ← la cartella da copiare in koreader/plugins/
│   ├── _meta.lua                  nome e descrizione nel menu Plugin di KOReader
│   ├── main.lua                   ingresso: menu, azioni Dispatcher, eventi del lettore
│   ├── icons/                     icone SVG (tratto, invertite nel tema scuro)
│   └── tascabile/                 tutti i moduli, con prefisso unico
│       ├── core/        context (servizi condivisi), model (ID e capitoli)
│       ├── sources/     base (contratto), registry, mangaworld, weebcentral, readcomicsonline
│       ├── network/     http (sicurezza, retry, limiti), transport_koreader, async (sottoprocessi), covers
│       ├── storage/     store (file atomici), library, settings, importer
│       ├── downloads/   worker (capitolo → CBZ), queue (coda persistente), zip (scrittura/verifica)
│       ├── reader/      bridge (apertura nel lettore nativo, direzione, ripresa)
│       ├── ui/          app (finestra e navigazione), components, grid, theme, screens/*
│       └── util/        html, url, text, hash, fs, serialize, json
├── tests/               test offline (fixture reali) e simulati (stub KOReader)
├── fixtures/            pagine HTML reali delle fonti
├── scripts/             lua.py (LuaJIT su Windows), check_syntax.lua, package.py
└── docs/                ricerca, architettura, design, test, stato
```

Dipendenze a runtime: solo ciò che KOReader include (LuaJIT, FFI, LuaSocket,
LuaSec, LuaFileSystem, widget). Nessun binario compilato, nessun Node.js o Python
sul dispositivo. Python serve solo sul PC per i test su Windows e per creare lo ZIP.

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
*Svantaggi:* si attende il download del capitolo prima della prima pagina; nessuna
navigazione sequenziale per vignette (KOReader offre solo lo zoom su una vignetta con
pressione lunga). La lettura webtoon verticale usa la modalità a scorrimento
continuo di KOReader (*Menu → Pagina → Scorrimento continuo*).
*Dettagli:* prima dell'apertura si imposta `inverse_reading_order` (manga RTL) e
`last_page`, **solo se** il file non ha già preferenze. I progressi tornano in
Tascabile da `onPageUpdate`/`onCloseDocument`.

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
  privati, porte non standard, credenziali nell'URL.
- TLS: certificato e hostname verificati da LuaSec di KOReader (mai `verify=none`).
- Limiti: 6 MB per pagina HTML, 30 MB per immagine, 250 MB per capitolo, 2 MB per
  copertina; spazio libero minimo configurabile prima di ogni download.
- Ogni immagine è controllata (firma JPEG/PNG/WebP/GIF) prima di finire nel CBZ.
- Nomi di file ripuliti (niente `..`, separatori, caratteri non validi su FAT);
  ogni percorso è verificato dentro la cartella di Tascabile prima di scrivere o
  cancellare; lo ZIP rifiuta voci con percorsi pericolosi.
- Un parser legge la sintassi dei file di dati prodotti dal plugin senza eseguirla.
  Il ripristino di un backup controlla anche lo schema e i riferimenti tra file.
- Nessuna telemetria; nessun dato personale raccolto.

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

Su dispositivi diversi dal Kindle la cartella predefinita dei download è
`<cartella home di KOReader>/Tascabile`.
