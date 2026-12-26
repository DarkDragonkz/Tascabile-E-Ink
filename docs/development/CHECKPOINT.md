# Checkpoint

Dove siamo. La versione pubblicata è in `tascabile.koplugin/tascabile/core/context.lua`
(`Context.VERSION`) e nelle Release di GitHub; la storia nel `CHANGELOG.md`; i passi chiusi della
finalizzazione (0.12.0–0.28.0) in `docs/archivio/CHECKPOINT-finalizzazione.md`.

- **Sviluppo:** finalizzazione chiusa con la 0.28.0 (riconciliazione con LibriMela 4.10.10); la
  0.28.1 (08/12/2026) porta le correzioni di stabilità decise dopo. I lavori ancora aperti sono in
  [NEXT_TASKS.md](NEXT_TASKS.md).
- **0.29.0 (08/12/2026):** AniList e serie con più fonti (NEXT_TASKS §7), provate nell'emulatore
  (anche con l'AniList vero dell'utente, ripristinato). Da provare sul Kindle (K14).
- **0.29.1 (08/12/2026):** copertine in Gestisci fonti; `anilist.txt` letto anche a Tascabile
  già aperto e con il nome `anilist.txt.txt`.
- **0.29.2 (08/12/2026):** lista «Non aggiunti da AniList» dal riepilogo in Libreria, provata
  nell'emulatore (Colorsoft).
- **0.30.0 (08/12/2026):** fonte MangaDot (inglese, prima di WeebCentral), provata nell'emulatore:
  Ultimi aggiornamenti, ricerca, scheda di One Piece (1243 capitoli) e un capitolo nel lettore
  (Colorsoft); ricerca globale a cinque fonti in forma compatta (Paperwhite). Aggiornamento dalla
  release provato nell'emulatore nei due ordini con LibriMela (0.29.2 → 0.30.0, 4.10.12 → 4.10.13):
  libreria e capitoli letti identici, MangaDot attiva tra le fonti, nessuna `tascabile.koplugin.old`
  (LibriMela tiene di proposito la sua `.old`). Da provare sul Kindle (K15).
- **0.31.0 (12/12/2026):** fonte Atsumaru (`atsu.moe`) al posto di
  MangaDot, con l'id del capitolo uguale al numero (T-01 non si ripete); serie MangaDot «non più
  disponibili» con tutti i dati; spostamento su Atsumaru offerto una volta all'apertura (letture,
  capitolo in corso, Libreria; CBZ lasciati sotto la vecchia chiave). 319 test in CI (con §1.2: Esplora a pagine dentro la Home di LibriMela, margine dal suo token). Provato
  nell'emulatore (Colorsoft) con un server Atsumaru finto e dati sintetici, prima (0.30.0) e
  dopo: domanda, riepilogo, letture e capitolo in corso spostati, scheda «non più disponibile»,
  Gestisci fonti, Aggiornamenti. Prova dal vivo su atsu.moe (emulatore, rete vera): due serie
  MangaDot con id AniList veri (One Piece, Berserk) spostate entrambe, letti 1-2 e capitolo 3 a
  pagina 4 sulle chiavi nuove, MangaDot scollegata con i suoi dati; un capitolo di One Piece
  scaricato dal CDN (22 pagine WebP, CRC integri) e aperto nel lettore. Da provare sul Kindle
  (K15). Dopo la revisione (correzioni/revisione-atsu.md): stato «fatto» solo a spostamento
  finito, versione di Atsumaru salvata con il capitolo, capitoli bloccati scartati, niente
  «Scarica…» senza fonte, nome di MangaDot in LibriMela; schermate su Paperwhite in bianco e nero
  e in orizzontale. Release: ZIP verificato (`sha256sum -c` OK, versione interna 0.31.0, stesso
  contenuto del repository più LICENSE e THIRD_PARTY_NOTICES). Aggiornamento dall'app provato
  nell'emulatore (Colorsoft) nei due ordini con LibriMela (0.30.0 → 0.31.0, 4.10.13 → 4.10.14),
  partendo dallo ZIP della release 0.30.0 con dati inventati e un CBZ MangaDot: libreria, capitoli,
  letture e CBZ identici (in `settings.lua` cambiano solo l'ora del controllo aggiornamenti e il
  giorno del backup); nessuna `tascabile.koplugin.old` né `.update` (LibriMela tiene di proposito
  la sua `.old`); dopo l'aggiornamento la domanda di spostamento compare e sposta la serie con id
  AniList, e il CBZ MangaDot si apre nel lettore da Download.
- **0.32.0 (12/12/2026), gruppo 2 del controllo di qualità:** T-10, T-16, T-02, T-03,
  TS-UI-05, cache delle copertine (60 MB, Libreria tenuta), UI API MINOR 6 di LibriMela, più
  «Contenuti per adulti» per fonte con hentai e smut nascosti su Atsumaru (richiesta
  dell'utente). Ogni difetto con il test prima della correzione; 333 test. Schermate prima e dopo
  nell'emulatore (Colorsoft, LibriMela 4.10.15): interruttori per fonte e «Capitolo finito» nello
  stile di LibriMela; «Gestione delle fonti» di nuovo a 3 pagine (Colorsoft e Paperwhite). ZIP
  della release controllato (SHA-256, versione, contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). Aggiornamento dall'app provato nell'emulatore nei due ordini con LibriMela
  (0.31.0 → 0.32.0, 4.10.14 → 4.10.15), partendo dallo ZIP della 0.31.0 con dati inventati e un CBZ
  MangaDot: capitoli, letture e CBZ identici (in `library.lua` cambia solo la risposta «Annulla»
  alla domanda di spostamento); nessuna `tascabile.koplugin.old` né `.update`; il CBZ si apre da
  Download.
- **0.33.0 (12/12/2026), gruppo 4 del controllo di qualità e ritocchi del gruppo 2:** conferme
  solo per cancellare file, pressione lunga in Libreria (TS-UI-06, TS-UI-09), menu «…» senza voci
  nascoste in orizzontale, Home orizzontale con le fonti, un nome per i capitoli, «Primo non
  letto», «In Libreria» in ricerca, accento notturno (TS-UI-04), Scaffale e cambio di stile. Ogni
  difetto con il test prima della correzione; 345 test. Schermate prima (0.32.0) e dopo
  nell'emulatore, Colorsoft e Paperwhite, in verticale e in orizzontale, solo con il gateway di
  prova (correzioni/screenshot/tascabile-g4). ZIP della release controllato (SHA-256, versione,
  contenuto del tag più LICENSE e THIRD_PARTY_NOTICES). Aggiornamento dall'app provato
  nell'emulatore nei due ordini con LibriMela (0.32.0 → 0.33.0, 4.10.16 → 4.10.17), partendo dallo
  ZIP della 0.32.0 con dati inventati e un CBZ MangaDot: capitolo in corso, capitoli letti,
  cronologia e CBZ identici (in `library.lua` cambiano solo l'indice del CBZ fatto al primo avvio,
  il giorno del backup e la risposta «Annulla» alla domanda di spostamento); nessuna
  `tascabile.koplugin.old` né `.update`.
- **0.34.0 (12/12/2026), gruppo 5 blocco A (file, salvataggi, errori):** T-05 (`fsync`), T-06,
  T-08 (giornale del ripristino), T-09, T-12, T-13, T-14, T-18, T-22, più i ritocchi della
  revisione della 0.33.0 (LibriMela senza conferma per «Togli dalla Libreria», catalogo Atsumaru
  filtrato, «Altre azioni» solo nei menu di azioni, avviso dei Preferiti, test del menu dentro
  LibriMela). Ogni difetto con il test prima della correzione; 363 test. Nell'emulatore:
  `ffi/util` di KOReader con `fsyncOpenedFile` e `fsyncDirectory` che rispondono, salvataggio
  della Libreria senza errori né `.tmp` rimasti. Lo spegnimento brusco va provato sul Kindle.
  ZIP della release controllato (SHA-256, versione, contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). Aggiornamento dall'app provato nell'emulatore nei due ordini con LibriMela
  (0.33.0 → 0.34.0, 4.10.20 → 4.10.21), partendo dallo ZIP della 0.33.0 con dati inventati e un CBZ
  MangaDot: letture, capitoli e CBZ identici (in `library.lua` cambiano solo la risposta «Annulla»
  allo spostamento e il giorno del backup); nessuna `tascabile.koplugin.old` né `.update`. La
  finestra dell'aggiornamento mostra come novità la sezione «Da provare sul Kindle»: da correggere.
- **0.35.0 (13/12/2026), gruppo 5 blocco B (AniList e rete):** T-04 (lista letta prima di un
  invio), T-15, T-17, T-19 (capitoli letti senza tenerli in memoria, `peek_chapter_data`), T-20,
  T-21, T-07, T-11 (pid del download in `cache/download-worker.lua`, verificato in `/proc`),
  TS-UI-03, 07, 08, più le novità dell'aggiornamento senza «Da provare». Ogni difetto con il test
  prima della correzione; 376 test. Arresto del gruppo di processi e lettura di `/proc` provati in
  WSL su un processo vero. Memoria e riavvio durante un download vanno provati sul Kindle.
  ZIP della release controllato (SHA-256, versione, contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). Aggiornamento dall'app provato nell'emulatore nei due ordini con LibriMela
  (0.34.0 → 0.35.0, 4.10.21 → 4.10.22), partendo dallo ZIP della 0.34.0 con dati inventati e un CBZ
  MangaDot: letture, capitoli e CBZ identici (in `library.lua` cambiano solo la risposta «Annulla»
  allo spostamento e il giorno del backup); nessuna `tascabile.koplugin.old` né `.update`; Libreria
  e schermata AniList si aprono senza errori. La finestra dell'aggiornamento la disegna la versione
  installata: le novità senza «Da provare» si vedranno dall'aggiornamento 0.35.0 → 0.36.0.
- **0.35.1 (13/12/2026), ritocchi della revisione della 0.34.0:** T-08 (un annullamento del
  ripristino si tenta una volta sola; il giornale va in `restore-journal.lua.failed-<data>`),
  T-05 (Library:save: serie senza novità non riscritte, `fsync` delle cartelle una volta alla
  fine, `.bak` senza `fsync`; su PC da 204 `fsync` a 2 senza novità, a 53 con tutte nuove),
  T-06 (file ripreso dal `.bak` riscritto; file dei capitoli guasti e progressi non salvati
  detti all'utente), T-14 (margine prima di ogni pagina), T-12 (pausa all'ultimo istante: il CBZ
  finito si registra). Ogni difetto con il test prima della correzione; 386 test. Il costo di
  un `fsync` sul Kindle va misurato.
  ZIP della release controllato (SHA-256, versione, contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). Aggiornamento dall'app provato nell'emulatore nei due ordini con LibriMela
  (0.35.0 → 0.35.1, 4.10.21 → 4.10.22), partendo dallo ZIP della 0.35.0 con dati inventati e un CBZ
  MangaDot: letture, capitoli e CBZ identici (in `library.lua` cambiano solo la registrazione del
  CBZ al primo avvio, la risposta «Annulla» allo spostamento e il giorno del backup); nessuna
  `tascabile.koplugin.old` né `.update`; Libreria e schermata AniList si aprono senza errori. La
  finestra dell'aggiornamento non mostra più «Da provare sul Kindle» (correzione della 0.35.0).
- **0.36.0 (13/12/2026), revisione della 0.35.0 e blocco C:** T-17 (errori `api`/`invalid` di
  AniList in coda con attesa 1-5-15-60 minuti; si toglie solo `not_found`, detto all'utente; al
  pull lo stato non arrivato torna in coda), TS-UI-03/07/08 (offline e Wi-Fi rifiutato; lavori
  rimessi «in corso» solo quando partono; listener dopo la lettura), T-11 dopo un riavvio
  (`boot_id`, mai il pid o il gruppo di KOReader). Le 8 mutazioni della revisione e 4 sulle
  correzioni nuove fanno fallire un test (una copia per mutazione, suite intera). Blocco C:
  TS-UI-01 (albero liberato a ogni ridisegno), TS-UI-10 (copertine scalate una volta, cache della
  finestra, grigio dopo lo scaling), TS-UI-02 (`dithered` con copertine o colori), TS-UI-11,
  TS-UI-12, T-23 (`getTopmostVisibleWidget`: l'InfoMessage è modale), T-24. 398 test. Copertine
  provate nell'emulatore (Colorsoft a colori e in «bianco e nero»: Home, Libreria, pagina della
  serie, cambi di scheda, chiusura e riapertura) senza errori. Picco di memoria e dithering vanno
  visti sul Kindle.
  ZIP della release controllato (SHA-256, versione, contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). Aggiornamento dall'app provato nell'emulatore nei due ordini con LibriMela
  (0.35.1 → 0.36.0, 4.10.21 → 4.10.22), dallo ZIP della 0.35.1 con dati inventati e un CBZ
  MangaDot: CBZ identico; in `library.lua` cambiano solo la registrazione del CBZ al primo avvio,
  la risposta «Annulla» allo spostamento e il giorno del backup; nessuna `tascabile.koplugin.old`
  né `.update` (resta `librimela.koplugin.old`, che LibriMela tiene apposta fino al prossimo
  aggiornamento); Libreria e AniList si aprono senza errori.
- **0.36.1 (13/12/2026), revisione della 0.36.0:** T-17, regressione della 0.36.0 (al pull lo
  stato della Libreria torna in coda solo se è davvero diverso da quello di AniList: «In
  rilettura», «In pausa» e «Abbandonato» scelti sul sito restano); TS-UI-07 (il gettone vale
  anche per la risposta: una ricerca vecchia non sostituisce la nuova); T-11 (senza `boot_id` una
  riga nel registro). Test per le 10 mutazioni della revisione (tra cui le copertine in cache
  liberate dal widget: gli stub liberano come KOReader) e 4 sulle correzioni nuove: tutte e 14
  fanno fallire la suite. 403 test.
  ZIP della release controllato (SHA-256, versione, contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). Aggiornamento dall'app provato nell'emulatore nei due ordini con LibriMela
  (0.36.0 → 0.36.1, 4.10.21 → 4.10.22), dallo ZIP della 0.36.0 con dati inventati e un CBZ:
  CBZ identico; in `library.lua` cambiano solo la registrazione del CBZ al primo avvio, la
  risposta «Annulla» allo spostamento e il giorno del backup; nessuna `tascabile.koplugin.old`
  né `.update` (resta `librimela.koplugin.old`, voluta); la finestra dell'aggiornamento non mostra
  «Da provare sul Kindle»; Libreria e AniList si aprono senza errori.
- **0.36.2 (13/12/2026), contenuti per adulti tolti (decisione dell'utente):** i titoli che le
  fonti segnano 18+ non si mostrano (Atsumaru: il «Safe» del sito alla lettera; gli «Ultimi» di
  MangaWorld e WeebCentral sono filtrati dalla 0.36.3), niente interruttori né conferma in
  «Gestione delle fonti»; le chiavi
  `show_adult` e `adult_sources` si tolgono all'apertura delle impostazioni. Atsumaru come «Safe»
  del sito alla lettera (elenchi senza `adult`, ricerca con `isAdult:=false`, tolto il filtro su
  Hentai e Smut); MangaWorld e WeebCentral sempre filtrati. Corretti gli id Atsumaru con `-` e `_`.
  Indagine sul sito in `correzioni/atsu-18-indagine.md` delle note condivise. 9 mutazioni sulle
  modifiche fanno fallire la suite. 407 test.
  ZIP della release controllato (SHA-256, versione, contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). Aggiornamento dall'app provato nell'emulatore nei due ordini con LibriMela
  (0.36.1 → 0.36.2, 4.10.21 → 4.10.22), dallo ZIP della 0.36.1 con l'interruttore 18+ acceso
  (globale e per Atsumaru, MangaWorld, WeebCentral, scritto dalla 0.36.1 stessa) e un CBZ: dopo
  l'aggiornamento `settings.lua` non ha più chiavi per adulti e le altre impostazioni restano;
  «Gestione delle fonti» senza interruttori 18+; in `library.lua` cambiano solo la registrazione
  del CBZ, la risposta «Annulla» allo spostamento e il giorno del backup; nessuna
  `tascabile.koplugin.old` né `.update`; Libreria e AniList si aprono senza errori.
- **0.36.3 (13/12/2026), revisione della 0.36.2 e copertine di Atsumaru:** negli elenchi e nella
  ricerca Atsumaru dà una miniatura quadrata (180×180, ritaglio centrale del sito), che nel
  riquadro verticale sembrava schiacciata: ora la copertina verticale (`mediumImage` /
  `posterMedium`, 360×540). Tascabile e LibriMela non stirano: ogni ridimensionamento tiene le
  proporzioni. WeebCentral «Ultimi aggiornamenti» dalla ricerca con `adult=False` (la pagina
  `latest-updates` non segna il 18+; dal vivo aveva una serie adulta nelle prime due pagine).
  MangaWorld «Ultimi capitoli» senza i titoli dei generi adulti, letti dall'archivio filtrato su
  quei generi (145 titoli; dal vivo erano 8 pagine, e la memoria «6 ore» non funzionava perché
  veniva scritta nel sottoprocesso: ogni apertura rifaceva tutte le richieste. Filtro tolto nella
  0.37.1). Documenti
  onesti sul «Safe» di Atsumaru. Uccise le due mutazioni sopravvissute della revisione (M8, M9) e
  altre 9 sulle correzioni nuove. Schermate prima e dopo con immagini sintetiche in
  `correzioni/screenshot/atsu-copertine-*.png` delle note condivise. 412 test.
  ZIP della release controllato. Aggiornamento dall'app provato nell'emulatore nei due ordini con
  LibriMela (0.36.2 → 0.36.3; LibriMela da 4.10.21 alla più recente del momento, 4.10.24 e
  4.10.25), dallo ZIP della 0.36.2 con dati inventati e un CBZ: CBZ integro; in `library.lua`
  cambiano solo la registrazione del CBZ, la risposta «Annulla» allo spostamento e il giorno del
  backup; nessuna `tascabile.koplugin.old` né `.update`; Libreria e AniList senza errori.
  Prova E-3 nell'emulatore con copia del Kindle (13/12/2026), cioè una copia del profilo vero
  dell'utente: Tascabile 0.36.2 e LibriMela 4.10.22 installati, gateway, AniList in sola lettura
  con una patch che rifiuta le `mutation`, sincronizzazioni spente. Prima dell'aggiornamento, in
  Atsumaru «Più letti» le copertine erano quadrate nel riquadro verticale (difetto riprodotto).
  Aggiornata dal menu Aggiornamenti alla 0.36.3 (SHA-256 verificato, riavvio senza errori): le
  copertine sono verticali e intere. Senza errori: Libreria, Esplora, MangaWorld «Ultimi
  capitoli», scheda di una serie, ripresa di un capitolo online dalla posizione salvata, 5
  capitoli in coda (la coda era in pausa sul Kindle e resta in pausa finché si riprende), CBZ
  integri, apertura di un capitolo scaricato, «Sincronizza ora» di AniList (solo letture, nessuna
  `mutation`). In `library.lua` cambia solo `tracking.checked_at` delle serie collegate; in
  `settings.lua` solo lo stato del controllo aggiornamenti. Le serie Atsumaru già in Libreria
  avevano già la copertina grande verticale: il difetto era solo negli elenchi e nella ricerca.
- **0.37.0 (13/12/2026), pulizia gruppo 1: via SimpleUI.** Decisione dell'utente: Tascabile si usa
  dentro LibriMela, SimpleUI non più. Tolti `ui/simpleui.lua`, `ui/simpleui_modules.lua`,
  `ui/simpleui_continue.lua`, l'icona per la barra di SimpleUI, stile e tema «SimpleUI», le barre
  a schede (`C.tab_bar`), l'ombra delle copertine, l'intestazione della scheda per SimpleUI, il
  ripristino della Library di SimpleUI (`library_state`) e `keep_library` (chiamava
  `keepLibrary` solo sull'estensione di SimpleUI, mai su `R.keepLibrary` di LibriMela, che quindi
  LibriMela può togliere quando vuole). Nessun controllo di «SimpleUI installato o attivo».
  `ui/simpleui_library.lua` è diventato `ui/librimela_library.lua` (solo LibriMela); i valori di
  stile `badge`/`pager` = "sui" si chiamano "round"/"full". Plugin: −967 righe, +91. Test: i
  controlli del fornitore passano dal registro finto di LibriMela 1.0; due test nuovi verificano
  che una SimpleUI presente venga ignorata (falliti prima del codice). 405 test, luacheck 0.
  Funzioni della Content API di LibriMela che Tascabile usa ancora: `API_VERSION`, `MINOR`,
  `register`, `changed` (più i campi del fornitore). La vecchia guida è in
  `docs/archivio/SIMPLEUI.md`.
  Prova di aggiornamento nell'emulatore, nei due ordini, da 0.36.3 + LibriMela 4.10.21 alla
  0.37.0 + 4.10.27: SHA-256 verificati, nessun errore Lua, CBZ integro, in `library.lua` solo le
  modifiche attese (`source_moves`, `_backup_day`, percorso del CBZ, conteggi), Libreria e Fonti
  a posto. Fra i plugin restava una cartella `.old`: con ogni probabilità `librimela.koplugin.old`,
  che l'updater di LibriMela tiene (c'è anche sul Kindle). Tascabile cancella i suoi avanzi
  all'avvio. ZIP della release uguale al repository (tranne LICENSE e THIRD_PARTY_NOTICES).
  **Emulatore con copia del Kindle** (0.36.2 + LibriMela 4.10.22, copia nuova): aggiornata dal
  menu alla 0.37.0, riavvio senza errori. Controllati: Libreria di LibriMela (serie di
  Tascabile con copertina e «Cap. N · %»), Libreria di Tascabile, scheda della serie, ripresa
  online (Cap. 181 dalla cache), 5 capitoli in coda (la coda era già in pausa nei dati veri) e
  scaricati (CBZ integri), un capitolo scaricato aperto, ritorno dal lettore alla scheda della
  serie, AniList «Sincronizza ora» (95 serie collegate controllate, nessuna `mutation`). Nei dati
  cambiano solo le cose fatte nella prova (cronologia, download, posizione) e lo stato del
  controllo aggiornamenti. Difetto trovato: la finestra dell'aggiornamento mostra i punti senza il
  titolo «Tolto», quindi il primo punto sembrava una novità. Corretto nel CHANGELOG (la release
  pubblicata resta com'è); d'ora in poi ogni punto si legge da solo.
- **0.37.1 (13/12/2026), MangaWorld come il sito principale, revisione della 0.36.3.**
  Decisione dell'utente: niente filtro 18+ su MangaWorld. Il genere «Adulti» del sito principale
  sono manga maturi (Gantz, Elfen Lied, Battle Royale…), l'hentai vero è sul sito a parte di
  MangaWorld, che Tascabile non usa. Tolti `ADULT_GENRES`, `exclude` nelle richieste, lo scarto
  locale delle schede, l'elenco 18+ scaricato dall'archivio con la sua cache, «Riprova» e il
  messaggio. Così spariscono anche il difetto alto (cache persa nel sottoprocesso, 9 richieste a
  ogni apertura) e quello medio (elenco incompleto preso per completo) della revisione. I Generi
  dei filtri ora sono i 36 del modulo del sito. «Ultimi» ha `site_count`. Atsumaru: copertina
  media (360×540) anche nella scheda, quindi in Libreria e in «Continua» (la grande pesava ~700
  KB); un campo copertina `null` o vuoto passa al successivo. Tolto `WeebCentral.parse_latest`,
  codice morto. Test scritti prima del codice (7 rossi per il motivo giusto), 405 test, luacheck 0.
  ZIP della release uguale al repository (tranne LICENSE e THIRD_PARTY_NOTICES). **Emulatore con
  copia del Kindle** (0.36.2 + LibriMela 4.10.22, copia nuova): aggiornata dal menu alla 0.37.1,
  riavvio senza errori. MangaWorld «Ultimi capitoli» pieno in meno di 2 s la prima volta e in
  meno di 1 s la seconda, senza richieste all'archivio 18+. Ok anche Libreria di LibriMela e di
  Tascabile, scheda della serie, ripresa online, 5 capitoli in coda poi scaricati (CBZ integri),
  capitolo scaricato aperto, AniList «Sincronizza ora» senza `mutation`. Nei dati cambiano solo le
  cose fatte nella prova e lo stato del controllo aggiornamenti.
- **0.37.2 (13/12/2026), nome dei capitoli letti online in LibriMela.** La Cronologia di
  LibriMela mostrava «22a498a6e414f874» e le Statistiche «Senza titolo»: LibriMela chiede
  `describe(path)` a ogni ridisegno, e per un file della cache online già tolto il percorso non
  era più registrato. Ora `describe` ricava serie e capitolo dal nome del file
  (hash(serie, capitolo), con o senza « (N)») confrontandolo con la cronologia di lettura di
  Tascabile (200 voci), con una mappa rifatta solo quando la cronologia cambia. Sui dati della
  copia del Kindle 10 dei 13 nomi a hash si ritrovano, compreso quello segnalato; i 3 restanti non
  sono nella cronologia di Tascabile. Test prima del codice (rosso per il motivo giusto), 406 test.
  Coordinato con LibriMela, che salva l'alias e così il nome resta anche nelle Statistiche.
  ZIP della release uguale al repository. **Emulatore con copia del Kindle** (0.36.2 + LibriMela
  4.10.22, copia nuova): prima dell'aggiornamento la Cronologia di LibriMela mostrava
  «22a498a6e414f874»; aggiornata dal menu alla 0.37.2 e riavviata, la stessa riga dice «One
  Piece · Capitolo 181», e in Statistiche › Più letti (7 giorni) non c'è nessun «Senza titolo».
  La miniatura di quella riga resta la prima pagina del capitolo, non la copertina della serie
  (scelta di LibriMela, segnalata). Ok anche Libreria, scheda, ripresa online, 5 capitoli in coda
  e scaricati (CBZ integri), capitolo scaricato aperto, AniList «Sincronizza ora» senza
  `mutation`; nei dati solo le cose fatte nella prova e lo stato del controllo aggiornamenti.
- **0.37.3 (13/12/2026), mappa della cache online e revisione della 0.37.0.** Una mappa
  persistente «file della cache online → serie e capitolo» (`storage/online_names.lua`, file
  `online_names.lua` fuori da `cache/`): la coda la aggiorna nel processo principale quando un
  capitolo letto online è registrato; al massimo 500 voci (si tolgono le più vecchie); scrittura
  atomica senza fsync, perché il dato si può perdere; un file illeggibile fa ripartire la mappa
  vuota. `describe` la legge dopo i percorsi registrati e il capitolo aperto; per le letture di
  prima resta la cronologia di lettura (0.37.2). Le righe «Senza titolo» già nelle statistiche di
  KOReader non vengono toccate (LibriMela usa i suoi alias). Dalla revisione della 0.37.0: test con
  SimpleUI e LibriMela caricati insieme (un controllo su SimpleUI in `main.lua` lo fa fallire),
  documenti senza SimpleUI, modelli delle segnalazioni, README, tolta `icons/tascabile.svg`.
  Tolto AVIF dall'`Accept` delle immagini, con un test. Test prima del codice; 6 mutazioni sulle
  correzioni, tutte uccise. 410 test, luacheck 0. CI e ZIP a posto.
  Prova E-3 nell'emulatore con copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.37.3 dal menu):
  aggiornamento e riavvio senza errori; il capitolo 182 di One Piece letto online scrive la sua voce
  nella mappa (serie, capitolo e data del download, senza titoli né percorsi); dopo «Svuota» il file è tolto e la voce resta; Più
  letti senza «Senza titolo»; sincronizzazione AniList, 0 mutazioni; uscita dal menu di KOReader.
  Trovato: la Cronologia di LibriMela nasconde i file che non esistono più (`history_model.lua`),
  quindi la mappa serve alle statistiche (`Data.scanHistory` chiede `describe` anche per i file
  tolti); punto «Da provare» del CHANGELOG corretto (la Release pubblicata resta com'è). Nella copia
  il Capitolo 181 risulta «File mancante» perché il suo percorso sul Kindle è relativo
  (`./settings/…`) e l'emulatore parte da un'altra cartella: sul Kindle si apre.
- **0.40.3 (13/12/2026), revisione della 0.40.2.** Q1: il test dei loghi disegna
  il widget con `S.render_painted` (nuovo negli stub: un buffer che registra ogni
  `colorblitFromRGB32`), controlla una sola tinta del lato del logo nel colore di
  `Logos.paint_colors` e, di notte, l'inchiostro delle iniziali sovrapposte; di giorno le
  iniziali sono in `theme.bg` (buchi nella maschera). Q2: test della rinomina verso un nome
  già usato, anche con spazi. Q3: `sheet.lua` (foglio di scelte e avviso) e `C.offline_badge`
  tolgono dal contenuto il bordo vero (`math.max(1, C.px(1))`, 3 px sul Colorsoft), non 1 px;
  test sulle larghezze. Punto 4 della richiesta: gli stub misuravano già il `FrameContainer` dal
  contenuto (Q5 della revisione); il buco era il disegno senza buffer, coperto da
  `S.render_painted` per i loghi. 7 mutazioni (M1, M2, M3, i tre bordi, tinta non invertita),
  tutte uccise. 440 test, luacheck 0. `C.offline_badge` non ha più chiamanti raggiungibili:
  lo disegnava solo la griglia della Libreria di Tascabile, tolta nella 0.40.0 (i cataloghi non
  segnano `offline`); corretto comunque, resta per una pulizia futura. CI e ZIP a posto
  (`sha256sum -c` OK, versione interna 0.40.3, stesso contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES), `check_release.sh 0.40.3` OK. Prova E-3 nell'emulatore con copia del
  Kindle (0.36.2 + LibriMela 4.10.22 → 0.40.3 dal menu): installazione e riavvio senza errori;
  dentro LibriMela One Piece con loghi giusti di giorno e di notte (MW `#B45309`, WC `#1E3A8A`,
  AL `#1F2937`, iniziali `#FFFFFF` di notte). Poi, sulla stessa copia, LibriMela disattivato in
  `settings.reader.lua` della copia per vedere i fogli di Tascabile: Esplora › Novità con la
  freccia indietro (R2); loghi giusti da sola di notte; foglio «…» della serie di notte e di
  giorno e avviso «Hai già l'ultima versione» di notte, misurati a piena risoluzione: i fili
  vanno da bordo esterno a bordo esterno, uguali a sinistra e a destra, niente fuori dalla
  scheda (prima 2 px oltre il bordo destro). Segno offline non visto: nessuna schermata lo
  mostra. Un tocco sul confine fra due righe ha spento «Controllo automatico» nella copia:
  riacceso subito, `update_check` uguale a prima. Dopo l'uscita dal menu dati MangaDot uguali a
  prima (21, 21 AniList, 7 in Libreria, 0 in opere, 14 `moved_to`, 1 `source_moves`),
  `anilist.lua` e `queue.lua` invariati, `settings.lua` con le stesse chiavi e `style`/`theme`
  intatti, nessun errore nel log. Ritagli nelle note (`copia-kindle/e3-0403/`).
- **0.40.4 (13/12/2026), ultima pulizia.** R8: con LibriMela acceso che rifiuta Tascabile (altra
  UI API, `LM.refused()`, oppure `attach` che fallisce: `lm_refused` e schermate ricostruite)
  Esplora e Altro dicono «Aggiorna LibriMela (serve la 4.x con UI API 1)». Q4: nome di una
  raccolta fino a 60 caratteri (`text.char_count`, non byte), «nome troppo lungo (max 60
  caratteri)»; maiuscole diverse restano nomi diversi (scelta). Tolti `C.offline_badge`, il ramo
  `item.offline` della griglia e i rami `theme.dark`/`theme.night`/`light_ink` (nessun tema li
  imposta: `Theme.new` dà sempre una palette chiara con `screen_inverted`). Documenti: «Decisioni
  di design» con un solo stile e un solo tema e `Covers:trim` attiva; KNOWN_LIMITATIONS con K9
  sulle schermate di oggi, AniList presente, `S.render_painted`. Sei mutazioni (R8 ×3, Q4 ×3)
  tutte uccise. 440 test, luacheck 0. CI e ZIP a posto (`sha256sum -c` OK, versione interna
  0.40.4, stesso contenuto del tag più LICENSE e THIRD_PARTY_NOTICES), `check_release.sh` OK.
  Prova E-3 nell'emulatore con copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.40.4 dal menu):
  installazione e riavvio senza errori. Confronto dei pixel a piena risoluzione, esclusa la barra
  di stato: dentro LibriMela, di notte, Impostazioni Tascabile e Aspetto identici alla 0.40.2 (0
  pixel diversi, icone comprese); da sola (LibriMela disattivato nella copia), di notte, Esplora,
  Novità, One Piece, foglio «…» e Altro identici alla 0.40.3, e così il foglio «…» di giorno;
  Altro pagina 2 e Aggiornamenti con l'avviso cambiano solo nel numero di versione. Loghi giusti
  di giorno e di notte (MW `#B45309`, WC `#1E3A8A`, AL `#1F2937`, stessi pixel). Da sola Esplora
  dice ancora «attiva LibriMela» (LibriMela spento: giusto); «Aggiorna LibriMela» non si può
  vedere sulla copia (servirebbe un'altra UI API), lo coprono i test. Dopo le due uscite dati
  MangaDot uguali a prima (21, 21 AniList, 7 in Libreria, 0 in opere, 14 `moved_to`, 1
  `source_moves`), `anilist.lua` e `queue.lua` invariati, `settings.lua` con le stesse chiavi e
  `style`/`theme` intatti, nessun errore nel log. Ritagli nelle note (`copia-kindle/e3-0404/`).
  Revisione: base stabile (`correzioni/revisione-0404-tascabile.md`).
- **E-3 della 0.43.4 (15/12/2026), emulatore con copia del Kindle.** Prima LibriMela 4.10.22 →
  4.11.1, poi Tascabile 0.36.2 → 0.43.4, entrambi da Altro › Aggiornamenti (SHA-256 verificati).
  Con LibriMela 4.11.1 e Tascabile 0.36.2 la riga di One Piece diceva «1 nuovo · Cap. 181 · 5% ·
  1 nuovo»; con la 0.43.4 «Cap. 181 · 5% · 1 nuovo». L'avvio dopo i due «Riavvia» è finito nel
  file manager di KOReader (protezione `home_boot_pending` di LibriMela; segnalato a LibriMela),
  il successivo nella Home. Copertine Atsumaru 14/14. 124 serie, `library.lua`, `anilist*.lua` e
  coda uguali, 0 mutation, nessuna `.old` nuova, nessun errore.
- **0.43.4 (15/12/2026): S-12 con LibriMela 4.11.1.** Il provider registrato chiamava
  `M.items(ctx, { v11 = true })` e scartava le opzioni di LibriMela: `new_badge` non arrivava
  e la scheda «Continua a leggere» mostrava «2 nuovi» tre volte (badge, barra, «Riprendi»).
  Ora `items(o)` passa `new_badge`. Il test della 0.43.3 chiamava `M.items` direttamente; quello
  nuovo passa dal provider registrato. Visto sull'emulatore finto con LibriMela 4.11.1.
- **0.45.1 (16/12/2026): titolo nella barra.** Segnalato dall'utente: molto bianco in cima
  alla scheda. La barra (`keep_height`, 68 dp) restava vuota a pagina 1 sopra `big_title`;
  ora `top_bar` dà il titolo (`Series.TITLE_SIZE` 30) su ogni pagina e `big_title` è solo il
  filo. Emulatore: pagina 1 con 3 righe di riquadri (prima 2).
  E-3 (16/12) su copie nuove del Kindle con LibriMela 4.14.8, due volte: 0.44.5 → 0.45.0 e
  0.45.0 → 0.45.1 da Aggiornamenti › Tascabile («Installa», SHA-256, «Riavvia»). Dopo: la
  versione nuova su disco, Esplora con i loghi, scheda della serie col titolo nella barra,
  0 ERROR, statistiche invariate; `anilist_sync.lua` cambia solo `_backup_day`, nessuna
  scrittura verso AniList. Pacchetti rifatti dai tag: 115/115 file uguali (0.45.0 e 0.45.1).
- **0.46.0 (17/12/2026): accorgimenti dell'analisi della 0.45.1.** A-2/A-3 (foglio «Riprova»,
  «No» al Wi-Fi: la ConfirmBox di `promptWifiOn` trovata con `getTopmostVisibleWidget`, il suo
  `cancel_callback` avvisa), A-7 (pull AniList in sola lettura in `onReaderReady`), A-8
  (`ui/undo.lua`: 8 s con «Annulla», AniList trattenuto con `Tracker:hold`/`release`), A-9,
  A-10, G-1…G-9; Content API MINOR 5 (`collections`), UI API MINOR 11 (`grow`), evento
  `TascabileOpenSeries`, `current_chapter()`. Giro nell'emulatore con LibriMela 4.15.0 di
  lavoro (copia della copia del Kindle): visti e corretti la riga doppia sotto la testata
  della serie, quella sopra «DETTAGLI» e il primo catalogo della fonte con copertine
  minuscole (ora una fila grande come le tue serie); 0 ERROR, 0 mutation. Controprova: i due
  difetti tolti a mano fanno fallire il test nuovo. 493 test.
  E-3 (17/12) in tre tempi su una copia nuova del Kindle (LibriMela 4.14.8 + 0.45.1): prima
  LibriMela 4.15.0, poi lo stato intermedio 4.15.0 + 0.45.1 (lettore, Raccolte, Esplora; la
  0.45.1 propone da sola la 0.46.0), infine 0.45.1 → 0.46.0 da Aggiornamenti › Tascabile
  (SHA-256, «Riavvia»). Dopo: Esplora con la riga a tutta larghezza, scheda con una riga sola,
  0 ERROR, 0 mutation; `anilist_sync.lua` cambia solo `_backup_day` e `pulled_at`. Pacchetto
  rifatto dal tag: 116/116 file uguali.
- **0.49.2 (23/12/2026): correzioni dalla revisione della 0.49.0.** `Bridge.wait_page` (l'ultima
  pagina chiedeva la penultima: ricarica continua), `Queue:_give_way` / `_awaited` /
  `_can_prefetch` / `set_prepare_next`, `Early` (data propria, `still`, indice riscritto dopo un
  errore), `Tascabile:onSaveSettings`; scelte in ADR-003. 542 test (15 nuovi; tolta ogni correzione,
  il suo test fallisce, tranne una guardia ridondante in `_give_way`), luacheck 0. Nell'emulatore con
  rete finta: ferma a 23 di 24 con e senza rete, nessuna ricarica, poi una sola; 00.04 aperto con
  00.02 a metà; archivi integri, 0 ERROR.
  E-3 del 23/12/2026: 0.49.0 → 0.49.2 dalla release vera, SHA-256 verificato, versione dopo il
  riavvio, statistiche uguali, 0 ERROR, 0 mutation. Pacchetto rifatto dal tag: 118/118 file uguali.
- **0.49.1 (23/12/2026): nome del capitolo quando KOReader riparte nel lettore.** `main.lua`:
  `register_in_librimela` anche dall'istanza del lettore (prima solo dal FileManager);
  `open_for_host` passa dall'ultima finestra del FileManager (`shared.host`), mai dal lettore, che
  altrimenti resterebbe in memoria. 527 test, luacheck 0. Nell'emulatore: chiusura forzata,
  ripartenza sul capitolo, pannello con serie e capitolo, poi Home ed Esplora.
- **0.49.0 (23/12/2026): leggere mentre scarica (T-7) e capitolo successivo da solo (T-8).**
  `downloads/early.lua`, `zip.grow`, `Queue:open_early` / `extend_early` / `prefetch`,
  `Bridge.wait_page` / `reload_early`, `main.lua` `watch_early` / `need_page` / `prepare_next`; scelte
  in ADR-003. 526 test (17 nuovi: rete lenta e persa, pagina mancante, uscita, sospensione,
  annullamento, riavvio, doppie pagine, spazio, scorrimento continuo), luacheck 0. Nell'emulatore con
  profilo e rete finti (2–25 s per pagina): apertura dopo tre pagine, doppie pagine in ordine, rete
  staccata e tornata, passaggio al successivo mentre si prepara, chiusura forzata e ripartenza
  sull'anteprima; archivi integri, nessun resto, 0 ERROR. Da provare sul Kindle: quanto si nota la
  ricarica e i tempi con la rete vera. Non fatto (non approvato): connessione riusata, pagine
  rimpicciolite dal gateway. Trovato, di prima: KOReader che riparte dentro un capitolo online non
  registra il fornitore di LibriMela (`main.lua`, solo nel FileManager): il pannello mostra il codice
  del file.
  E-3 dalla 0.48.0 (LibriMela 4.17.1): proposta, «Installa» (SHA-256 verificato), «Riavvia»; statistiche
  uguali (626 righe), 0 ERROR, 0 mutation; in libreria solo date di controllo, conteggi dei file e uno
  stato letto da AniList. Subito dopo una release GitHub può rispondere per 60 s con la precedente.
- **0.48.0 (22/12/2026): intervista UX (T-1, T-2, T-3, X-2…X-6) con LibriMela 4.17.0.**
  Pagina della serie D, copertina = serie, attese con «Annulla» (`C.wait_state`, `C.wait_line`,
  `App:tick_wait`, `Catalog:cancel_load`, `Series:cancel_fetch`, `Search:cancel_search`,
  `Updates:cancel_check`), «⋯» (`C.more_tap`), `App:turn_page`, accento `#C2410C`, stati
  «Completata» / «Abbandonata». `Tap:touched`: un'area annidata prendeva i tocchi di quella
  esterna (KOReader passa il gesto ai figli). Nessuna fonte tranne atsu.moe dice quante pagine ha:
  negli altri cataloghi niente «di N». 509 test, luacheck 0, giro nell'emulatore senza ERROR.
  E-3 dalla 0.47.0: proposta, «Installa» (SHA-256 verificato), «Riavvia», dati e statistiche intatti.
  Dopo: con la pagina Aggiornamenti aperta si vede l'avanzamento del download (A32).
- **0.47.0 (18/12/2026): intervista UX (L-1, L-5) con LibriMela 4.16.0, e revisione della 0.46.1.**
  L-1: con la UI API MINOR 12 (`LENGTHS.head_row`, `head_button`) le testate di Tascabile dentro
  LibriMela sono basse: `C.lm_head_button()`, `C.head_action` (nome accanto al pulsante tondo),
  `lm_back_head` / `lm_grow_head` / `lm_series_head` con `hd`; senza MINOR 12 come prima. L-5:
  `More.other_settings()` (`minor_api(12, "openSettings")`) e `More.links_line`, ultima riga di
  Impostazioni Tascabile «Altre impostazioni: LibriMela › · KOReader ›». 505 test, luacheck 0.
  Provato nell'emulatore: testate di Esplora, scheda, Download, Impostazioni; rimandi nei tre sensi.
  Pacchetto rifatto dal tag: 116/116 file uguali. E-3 (18/12) su una copia nuova del Kindle con
  LibriMela 4.15.1 + Tascabile 0.46.1: prima LibriMela → 4.16.0 dalla Home, poi Esplora → la 0.46.1
  propone la 0.47.0 → «Installa» (SHA-256 verificato), «Riavvia», Home e Esplora basse, «Altre
  impostazioni» sulla seconda pagina delle Impostazioni. Primo precaricamento su KOReader vero:
  nessun «modulo non caricato» nel registro e l'aggiornamento non si ferma, quindi tutti i moduli
  si caricano. 0 ERROR, statistiche e sidecar non toccati.
  Dentro anche la revisione della 0.46.1 (`correzioni/revisione-41501-0461-codice.md`):
  Problema 3: `Updater.preload` controlla ogni `require`; un modulo che non si carica va nel
  registro («modulo non caricato prima dell'aggiornamento») e ferma l'aggiornamento prima del
  download, come una cartella illeggibile; i nomi che iniziano con `.` (macOS `._x.lua`) non sono
  moduli. Punto 8: «Riprova» della pagina della fonte rimette `quiet` anche dopo un errore. Test
  nuovi: due livelli di cartelle (P-A), elenco parziale con un modulo leggibile accanto (P-B),
  modulo rovinato, file nascosti, cartella vera del plugin (`ui/screens/series`), ogni modulo vero
  si carica (con le librerie di rete di KOReader finte), `Sheet.undo` vero con `on_close` (U-A),
  «Riprova» con un errore. Controprova: P-A, P-B, U-A, il controllo stretto, i nascosti, il
  `require` e `quiet` fanno fallire un test. E-3 dalla 0.46.1: vedi sotto (primo precaricamento
  su KOReader vero: controllare nel registro la sequenza completa, nessun «modulo non caricato»).
- **0.46.1 (17/12/2026): revisione della 0.46.0** (`correzioni/revisione-41500-0460-codice.md`).
  Problema 1: `Updater.module_names`/`preload` caricano tutti i moduli di `tascabile/` prima di
  `install_flow` (lista parziale → niente aggiornamento). Problema 2: `restore_reads` tiene le
  chiavi di `new` arrivate dopo l'istantanea. Problema 3: «Riprova» della pagina della fonte con
  `quiet = false` solo per quel tocco. Problema 5: «Riprova» mostra l'errore di `Bridge.read`.
  Problema 8: `Tracker:restore` chiama `flush_soon` se la coda rimessa ha voci e l'opera non è
  più trattenuta. Test nuovi per U3, U4, U5, G5, C6 e per ogni correzione; controprova: le 10
  mutazioni (U3, U4, U5, G5, C6, P1, P2, P3, P5, P8) fanno fallire un test. 501 test.
  Non fatti (molto bassi): 6 (fornitore registrato solo nel FileManager), 9 (raccolta «Preferiti»).
  E-3 (17/12) del percorso del problema 1 su una copia nuova del Kindle (LibriMela 4.15.0 +
  0.46.0): la 4.15.0 propone da sola la 4.15.1 sulla Home dopo il controllo in sottofondo,
  «Aggiorna», «Riavvia» (codice 85). Poi Esplora → la 0.46.0 propone la 0.46.1 → «Installa»,
  subito Home › Dune «Riprendi»: la conferma arriva sopra il libro aperto → «Riavvia». Registro:
  «closing reader», `onCloseDocument`, sidecar di Dune scritto, uscita 85, KOReader riparte con
  la 0.46.1; scheda della serie aperta. 0 ERROR, nessun errore Lua, 0 mutation;
  `anilist_sync.lua` cambia solo `_backup_day` e `pulled_at`; statistiche +1 riga e 15 s, la
  lettura di Dune salvata alla chiusura. Pacchetto rifatto dal tag: 116/116 file uguali.
- **0.45.0 (16/12/2026): stile «Mela × giornale» su tutte le schermate** (tavola D e tavole
  E, 1-6 del mockup «Tascabile: le altre schermate»). Scheda serie: `header_mela` con
  `big_title`/`stats_row`, capitoli in riquadri (`chapter_tile`, `tile_rows`, `legend`,
  `chapters_head`); `fit_rows` sceglie righe e altezza (44-64 dp) per riempire ogni pagina;
  `measure` conta i capitoli a righe intere. Componenti nuovi: `C.section_label`, `C.stat`,
  `C.tag`, `C.logo`, `C.button{outline}`. Esplora: `source.icon_url` (MangaWorld
  `apple-icon-180x180.png`, Atsumaru e WeebCentral `apple-touch-icon.png`, tutti PNG verificati;
  BatCave e Read Comics Online rispondono 403) scaricato da `covers:request`. Ricerca:
  `build_strips` (nil se le copertine sarebbero sotto 90 dp: resta `build_mela`). Catalogo:
  `head` con capsule dei filtri e posto riservato ad «Azzera». Novità: `stats`. Dettagli:
  `pairs`/`fact_cell`. Mutazioni uccise: file di copertine, intestazione del catalogo, logo,
  coppie di dati, «+N» in Novità, bollino, altezza dei riquadri. Emulatore (copia del Kindle,
  LibriMela 4.14.8): visti Esplora con i loghi, scheda a riquadri (pagine 1, 2 e «In lettura»),
  Trama, Ricerca, Catalogo con filtro e «Azzera», Novità, Download in corso, Fonti; corretti
  lì «NUOVO» invisibile sul riquadro nero, spazi dei «·», una riga vuota a pagina 1, «Azzera»
  che non entrava, «1 scaricati».
- **0.44.5 (16/12/2026): revisione della 0.44.3** (`correzioni/revisione-41406-0443-codice.md`).
  `C.lm_back_head` passa a `screenHead` testo grigio e pulsanti insieme (un `hgroup`) quando ci
  sono sia `trailing` sia `actions`; resta il limite del 40% (oltre, testata di Tascabile).
  Esplora: `Explore.NAME_MIN_W` (90 dp): sotto, la scheda bassa mette il nome su tutta la riga
  senza iniziale, il numero accanto alla didascalia, e il nome scende fino a 11 pt per restare
  intero; «via gateway» da solo quando la didascalia intera non ci sta. Test con le larghezze
  vere (`max_width`), non più solo `S.render`. Mutazioni uccise: TA-f (limite del 40%), testo
  grigio tolto, schede strette, nome che si stringe, «via gateway» corto.
  E-3 (16/12) su una copia nuova del Kindle, con LibriMela 4.14.8: Aggiornamenti › Tascabile
  «Controlla» → 0.44.5 con le note, «Installa» (SHA-256), «Annulla» sul riavvio: la riga dice
  «Da riavviare» e «Riavvia»; il tocco riavvia KOReader. Dopo: 0.44.5 su disco, Esplora con
  «via gateway», 0 ERROR, statistiche invariate. Pacchetto rifatto dal tag: 115/115 file uguali.
- **0.44.4 (16/12/2026): «Riavvia» in Aggiornamenti.** `Updater.status` dopo un'installazione
  dà lo stato `restart` (prima `available`, e LibriMela proponeva di nuovo «Aggiorna»); la nota
  «Installata la X: riavvia KOReader» resta per le LibriMela prima della 4.14.7. Test in
  `test_update.lua`.
  E-3 (16/12) su una copia nuova del Kindle, con LibriMela 4.14.7 e una sola Tascabile caricata:
  Aggiornamenti › Tascabile «Controlla» → 0.44.4 con le note, «Installa» (SHA-256), «Annulla» sul
  riavvio: la riga dice «Riavvia»; il tocco riavvia KOReader. Dopo: 0.44.4 su disco e in
  Aggiornamenti, Esplora con «via gateway», 0 ERROR, statistiche invariate. Pacchetto rifatto
  dal tag: stesso contenuto della release (115 file). Nota: nell'emulatore in modo Kindle lo script
  collega anche `plugins/tascabile.koplugin` e Tascabile si carica due volte; se l'aggiornamento
  parte da quel percorso sostituisce il collegamento invece della copia (solo emulatore).
- **0.44.3 (16/12/2026): revisione della 0.44.1** (`correzioni/revisione-41403-0441-codice.md`).
  Problema 2: `Explore.card_layout` toglie colonne finché una scheda è sotto `CARD_MIN_W` (120
  dp); altezza bassa se le righe sono più di una; `math.max(0, …)` sullo spazio del numero.
  Problema 3: con 0 fonti `Explore:news_link` («Le tue serie», «Novità ›»); in pochissima altezza
  resta l'etichetta, va via solo la riga. Problema 4: `Explore:safe_body` (pcall su
  `source_body`, poi etichetta e riquadri, poi l'elenco delle fonti). Problema 5: `items()`
  dichiara `cover_dir` se alla prima registrazione mancava (LibriMela lo rilegge dalla tabella
  del fornitore). Problema 7: «Italiano/Inglese · via gateway» sulla scheda (tipo · lingua · via
  gateway non ci stava). TA3 e le altre: ogni test nuovo ucciso dalla sua mutazione.
  E-3 (16/12) su una copia nuova del Kindle con LibriMela 4.14.5: all'avvio Tascabile propone la
  0.44.3 con le note, installata (SHA-256); poi LibriMela 4.14.6 e «Riavvia». Dopo il riavvio
  Aggiornamenti dice 0.44.3, Esplora con «Inglese · via gateway» su BatCave, 0 ERROR,
  statistiche invariate. Pacchetto rifatto dal tag: stesso contenuto della release (115 file).
- **0.44.2 (16/12/2026): dentro LibriMela, schermate nello stile «Mela × giornale».**
  Dal giro di tutte le schermate sulla copia del Kindle (con LibriMela 4.14.4). `C.flat_groups`
  (solo con lo stile librimela e `groupCaption` della UI API v19): `C.group` piatto (riga nera
  `2*border` sopra, separatori da 1 px, niente cornice; `no_top` per la riga dei loghi di
  AniList/Tracking), `C.group_header` con `groupCaption` al margine. `C.page_pad(default)`
  (margine di LibriMela o il default) per le pagine: serie (testata, link, capitoli, righe
  rientrate con `Series.row_inset`), griglia, fonte, dettagli, download, `C.note`, pulsanti di
  Tracking. `C.lm_back_head` usa `screenHead` di LibriMela per le pagine «‹ titolo»
  (`large_header`). Provato nell'emulatore: impostazioni, Aspetto, Download, Backup, AniList,
  serie One Piece, Fonti, Tracking, cataloghi; fuori da LibriMela nessun cambiamento (test).
  E-3 (16/12) su una copia nuova del Kindle con LibriMela 4.14.3: Altro › Aggiornamenti, 0.44.1 →
  0.44.2 (nota nel dialogo, SHA-256 verificato), poi LibriMela 4.14.4 e «Riavvia». Dopo il riavvio
  Aggiornamenti dice 0.44.2, 0 ERROR, statistiche solo in aumento (626 → 628 righe). Pacchetto
  rifatto dal tag: stesso contenuto della release (115 file; cambiano solo le date nello zip).
- **0.44.1 (15/12/2026): copertine nella Home e nella Libreria di LibriMela sul Kindle.**
  L'utente: «non vedo le copertine dei manga in home e in libreria». Dal Kindle (solo lettura):
  log «Tascabile: dati in ./settings/tascabile»; `DataStorage:getSettingsDir()` è relativa, quindi
  `cover_file` = `./settings/tascabile/covers/…` e `registry.coverOk` di LibriMela (4.10.29+:
  assoluto, dentro `cover_dir` o `<impostazioni>/tascabile`, anch'essa relativa) le scarta tutte.
  `Context.absolute` (realpath, poi cartella corrente) dopo `mkdirp`; il fornitore dichiara
  `cover_dir = ctx.data_dir`. Vale anche per `online_dir`: `owns` confrontava il percorso
  assoluto dei capitoli letti online con quello relativo. L'emulatore usava sempre percorsi
  assoluti: riprodotto con la cartella dati «.» (KO_HOME=.) e serie finte con copertine in
  cache: 0.44.0 riquadri grigi, 0.44.1 copertine in Home e Libreria. Test nuovo, che fallisce
  togliendo l'una o l'altra metà della correzione.
  E-3 (16/12) sulla copia del Kindle con LibriMela 4.14.1: aggiornamento 0.43.5 → 0.44.1 da Altro ›
  Aggiornamenti (nota della 0.44.1 nel dialogo, installata; poi LibriMela 4.14.2 e «Riavvia»).
  Dopo il riavvio Aggiornamenti dice 0.44.1, Home con One Piece e le copertine, 0 ERROR;
  statistiche solo in aumento (pagine girate in Dune). Zip della release uguale byte per byte
  alla build pulita dal tag (115 file). Copia cancellata.
- **0.44.0 (15/12/2026): Esplora nuova (mockup «D2» scelto dall'utente: «usa bene tutto lo
  spazio»).** Fonti in cima come schede (`explore_source` nelle impostazioni), ricerca in tutte le
  fonti, «Le tue serie qui» (copertine con `Grid.cell`, solo il titolo) e «Cataloghi di …» a
  riquadri (`Explore.LISTING_ICONS`; icone nuove `star`, `flame`, `plus`). `source_body` divide
  l'altezza: copertine fino a 2:3 della cella, più basse = più strette e più colonne; sotto 80 dp
  una riga di testo; con pochissimo spazio restano solo i cataloghi. Tolti `choose_scope`, il gruppo
  Novità e le pagine di fonti. Visto sull'emulatore finto (serie inventate) con LibriMela 4.14.1:
  Colorsoft da solo e dentro LibriMela, Paperwhite 1072×1448 B/N dentro e fuori; schede, scheda
  scelta → pagina della fonte, riquadro → catalogo, «Novità ›»; 0 traceback.
  E-3 su una copia nuova del Kindle con LibriMela 4.14.1 (0.43.5 → 0.44.0 da Altro › Aggiornamenti):
  il controllo trova 0.44.0 con la nota giusta, «SHA-256 verificato», «Riavvia»; dopo il riavvio
  Esplora nuova con i dati veri (3 fonti su una riga, MangaWorld +1, cinque copertine, cataloghi),
  piena fino alla barra, 0 traceback. Statistiche e `.sdr` invariati; `library.lua` e
  `anilist_sync.lua` cambiano solo nelle date dei controlli (AniList in sola lettura), `settings.lua`
  nello stato dell'aggiornamento; One Piece passa a «1 mancante» perché il capitolo in cache è salvato
  col percorso `/mnt/us/…`, che sul PC non c'è (sul Kindle sì; il conteggio non è cambiato).
  Nell'emulatore Tascabile deve stare solo nella cartella dati: con anche il collegamento nella
  cartella plugin dell'emulatore l'aggiornamento sostituisce il collegamento e KOReader carica ancora
  la copia vecchia della cartella dati (sul Kindle le due cartelle sono una). Asset della release:
  stessi 115 file della build pulita, uguali byte per byte; lo zip cambia solo nel campo «creato su».
- **0.43.5 (15/12/2026): Esplora dentro LibriMela.** Con LibriMela 4.11+ il titolo grande ha la
  riga nera sotto (`largeTitle` = `screenHead`), larga quanto lo spazio del titolo: arrivava al
  nome «Download». `C.large_header` lascia 16 di spazio tra il titolo e i pulsanti (non con
  `trailing`). Visto sull'emulatore finto con LibriMela 4.14.0. E-3 su una copia nuova del Kindle con
  LibriMela: il controllo trova 0.43.5 con la nota giusta, «SHA-256 verificato»; dopo il riavvio Esplora
  ha lo spazio, 0 traceback; `library.lua` e `anilist_sync.lua` cambiano solo nelle date dei controlli
  (AniList in sola lettura). Asset della release: stessi 112 file della build pulita, uguali byte per
  byte; lo zip cambia solo nel campo «creato su» (build pulita da Windows, release da Linux).
- **E-3 della 0.43.3 (15/12/2026), emulatore con copia del Kindle** (0.36.2 → 0.43.3 da Altro ›
  Aggiornamenti, LibriMela 4.10.22). Aperta solo la Libreria di LibriMela, nessuna scheda:
  copertine Atsumaru 4/14 → 14/14, WeebCentral 17/21 → 21/21, MangaWorld 54/61 → 60/61,
  MangaDot (tolta) ferma a 6/21. `library.lua` non riscritto. Home: «Cap. 181 · 5% · 1…», la
  percentuale del capitolo resta. 124 serie, `anilist*.lua` e coda uguali, 0 mutation, nessuna
  `.old` nuova; cambiano solo `_backup_day` e lo stato degli aggiornamenti. Errori: nessuno.
- **0.43.3 (15/12/2026): correzioni dalla revisione di 0.43.2 + LibriMela 4.10.37**
  (`correzioni/revisione-41037-0432.md`). Copertine: `Covers.fix` porta anche il poster
  originale di Atsumaru (`/static/posters/<id>.<ext>`) a «-medium.webp»; in `_pump` un 404 sulla
  media ripiega sull'indirizzo salvato (`entry.fallback`), un errore passeggero no; `path` trova
  anche la copertina già in cache con l'indirizzo salvato; `trim` tiene entrambe. Le 14 serie
  Atsumaru della copia hanno tutte la media sul CDN (30–89 KB). `librimela_library.cover_for`:
  `items` e `describe` chiedono la copertina che manca (`Covers:request`, Referer della fonte) e
  alla consegna `changed_soon`; una fonte tolta solo dalla cache. S-12: novità in fondo alla
  didascalia con LibriMela ≤ 4.10, in testa con UI MINOR ≥ 9 (`v19()`, 4.11.0: `cardStats` legge
  l'ultima parte), niente con `opts.new_badge` (Content API MINOR 4, 4.11.1). S-03: `Queue:clear_finished` restituisce i capitoli
  con pagine parziali, l'avviso lo dice. S-05: `Updater.auto_enabled` segue
  `ui/librimela.auto_update_check()` (UI API MINOR 10 `autoUpdateCheck`, LibriMela 4.11.1, solo
  booleani, in `pcall`), altrimenti `update_check`. Nomi e versioni concordati con LibriMela.
  Test nuovi per le conferme di `clear_queue` e del file importato e per `onShow` (buchi della
  revisione). Test che falliscono prima; 29 mutazioni uccise. 467 test, luacheck 0/0.
- **0.43.2 (14/12/2026): S-13.** `ui/librimela.home_after_reader()`: UI API stessa versione,
  MINOR ≥ 8 e `homeAfterReader` funzione, chiamata in `pcall`, vale solo `true`. All'init del
  FileManager, se è vera e il lettore non ha rifiutato il file (N-06), non si prepara
  `_tasc_reopen`: arriva la Home di LibriMela. Senza LibriMela, MINOR < 8, altra UI API, funzione
  assente o in errore: riapertura come prima (T-08). Test che fallisce prima; 7 mutazioni, 6
  uccise, 1 equivalente (senza il controllo del tipo il `pcall` dà già falso). 462 test,
  luacheck 0/0. Emulatore con simulazione Colorsoft e LibriMela 4.10.37: casetta dal menu in
  alto del lettore, sia da un numero aperto dalla Libreria sia da «Leggi il successivo» nella
  scheda, porta alla Home («Numero 4 · 12%», «serie 50%»); «Torna a Esplora» a fine numero
  riapre la scheda. Ritagli in `analisi-ux/tascabile-gruppo3/`. E-3 nell'emulatore con copia
  del Kindle (copia nuova, 0.36.2 + LibriMela 4.10.22 → 0.43.2 da Altro › Aggiornamenti, SHA-256
  verificato, «Riavvia», plugin spostato come prima). Con LibriMela 4.10.22 (MINOR < 8) tutto
  come nella 0.43.0: One Piece dalla Home al capitolo 181, la casetta riporta alla Home, One
  Piece primo al 15%. Uscita dal menu. Dati: 124 serie, `anilist.lua` e `anilist_sync.lua`
  uguali, 0 `mutation`, nessuna `.old` nuova, coda senza lavori prima e dopo. Ritagli nelle note
  (`copia-kindle/e3-0432/`). Non provato sul Kindle fisico.
- **0.43.1 (14/12/2026): copertine di Atsumaru.** Segnalato dall'utente: niente copertine di
  Atsumaru nella Home. Causa sul sito: `/api/manga/page` dà `poster.mediumImage` come
  «-w360.avif» (elenchi e ricerca restano «-medium.avif»); `Atsu.image` ne faceva «-w360.webp»,
  che il CDN non ha (404, anche «-w240.webp»), quindi `Covers.failed` e, dopo `upsert`, un
  `cover_url` rotto in Libreria. Provato sul CDN: «-medium.webp» (360×540, 45–81 KB) e
  «-large.webp» (400×600) ci sono per ogni poster; le originali arrivano a 7,5 MB (oltre i 2 MB
  di `MAX_COVER`). Correzione: `Atsu.image` porta «-wN.avif» a «-medium», `Covers.fix` legge un
  `cover_url` del CDN in «-wN.webp» come «-medium.webp» in `path`, `request` e `trim` (nessuna
  riscrittura della Libreria). Sulla copia del Kindle 4 copertine Atsumaru su 14 in cache.
  La risposta vera della scheda dà «-medium.webp», scaricata (200, WebP 360×540). Test che
  falliscono prima; 8 mutazioni uccise. 461 test, luacheck 0/0.
  E-3 nell'emulatore con copia del Kindle (copia nuova, 0.36.2 + LibriMela 4.10.22 → 0.43.1 da
  Altro › Aggiornamenti, SHA-256 verificato, «Riavvia»; plugin spostato come nella 0.43.0).
  Atsumaru: 14 serie, 4 copertine in cache, indirizzi di prima del cambio del sito; Tomodachi
  Game senza copertina (originale 6,5 MB). Aperta la sua scheda: `cover_url` `…-medium.webp`,
  copertina arrivata e visibile nella Libreria di LibriMela (5 su 14). Uscita dal menu. Dati:
  124 serie, `anilist.lua` e `queue.lua` uguali, 0 `mutation`, nessuna `.old` nuova; cambiano
  `tracking.checked_at` (controllo AniList in lettura) e quel `cover_url`. Ritagli nelle note
  (`copia-kindle/e3-0431/`). Non provato sul Kindle fisico.
- **0.43.0 (14/12/2026): analisi dell'interfaccia, gruppo 3.** S-06 `App:open_search`: una
  ricerca da una pagina di risultati (`is_search_result`) prende il posto della precedente;
  tolta la riga «Cerca in …» della pagina di una fonte. S-11: impostazioni aperte dall'Altro di
  LibriMela (`current_tab() == "more"`) con `host_origin = "more"` e `entry` sulla pagina, così
  «indietro» torna all'Altro; `More:open("fonti")` apre `screens/sources`; Download senza gruppi
  vuoti; «Libera spazio…» (`Downloads.delete_read`); `Sheet.wait` per l'attesa di un capitolo
  (pagina dal file di avanzamento solo se la coda lavora su quel capitolo, stato dell'attesa,
  tocco fuori ignorato, «Annulla» o Indietro annullano; testo riletto ogni 2 s e ridisegnata
  solo la scheda); capsule della scheda serie e pulsanti di `series_sources` a 44; Download con
  una `C.live` per riga e `Downloads:patch` (righe cambiate e scheda di stato, ricostruzione se
  cambiano numero o ordine delle righe o lo spazio); `App:refresh_region` anche dentro LibriMela
  (nella simulazione Colorsoft la zona 34,257 1204×411 coincide con la scheda di stato sotto la
  barra di LibriMela). S-12 `progress_label = "serie"` (Content API MINOR 3). S-07: conferma ed
  avviso di `Bulk.delete_downloads` di una serie a fumetti con «numeri». Test nuovi che
  falliscono prima; 32 mutazioni uccise (6 di S-06, 26 di S-11, S-12 e S-07). 459 test,
  luacheck 0. Simulazione Colorsoft (profilo finto, dentro LibriMela): attesa «Preparazione del
  numero» con «Avvio del download…» e il solo «Annulla», poi il numero aperto; scheda della serie
  con le capsule più alte che entra ancora nello schermo; Download vuoto in un riquadro; Download
  durante un download (gateway finto rallentato) con la scheda che si aggiorna da sola; la pagina
  di una fonte con la sola lente. Con LibriMela 4.10.37 nello stesso emulatore: impostazioni
  aperte dall'Altro con l'Altro acceso, «Fonti» che apre l'elenco, «indietro» che torna all'Altro;
  nella Home «serie 33%» accanto a «Numero 2 · letto». Ritagli in `analisi-ux/tascabile-gruppo3/`.
  Prova E-3 nell'emulatore con copia del Kindle (copia nuova, 0.36.2 + LibriMela 4.10.22 →
  0.43.0 da Altro › Aggiornamenti di LibriMela, SHA-256 verificato, «Riavvia»; la 0.43.0 scritta
  al posto del collegamento di `inst/` spostata nella cartella dei dati, una cartella sola come
  sul Kindle). Riavvio senza errori, «Installata 0.43.0». Download vuoto in un riquadro; scheda
  di One Piece con le capsule a 44 (fonti e AniList compresi) che entrano nello schermo. Con
  LibriMela 4.10.22 le impostazioni aperte dall'Altro tornano ancora a Esplora: la parte di
  LibriMela di S-11 arriva con la 4.10.36. Dalla Home One Piece al capitolo 181 pagina 1 di 20;
  tornati alla Home è primo al 15%. Uscita dal menu di KOReader. Dati: 124 serie prima e dopo,
  `anilist.lua` uguale, 0 `mutation`, nessuna `.old` nuova; in `library.lua` cambiano cronologia,
  data di lettura, `_backup_day` e `paths` (la cache «(2).cbz», effetto della copia), in
  `settings.lua` lo stato degli aggiornamenti e `_backup_day`. Ritagli nelle note
  (`copia-kindle/e3-0430/`). Non provato sul Kindle fisico.
- **0.42.0 (14/12/2026): analisi dell'interfaccia, gruppo 2.** S-05 `M.hosting()` (LibriMela
  ospita Tascabile): dentro LibriMela niente «Barra di stato», «Colori», «Refresh completo», pagina
  Aggiornamenti e «Inverti la direzione di lettura»; `hide_footer` non agisce; `refresh` senza
  `full` periodici; i valori salvati restano. S-03 conferme solo dove si cancella un file
  (`clear_queue`, cache, download, importati, backup, aggiornamento restano), le altre azioni
  subito con un avviso solo se riuscite. S-07 `text.unit_word`/`chapter_end_title`,
  `Series:unit`, `unit()` in `bridge.lua`: «Numero» in un fumetto (anche «Issue N» della fonte in
  `describe`), «Torna a Esplora», testi di U-17, `settings_path` nei messaggi. S-09
  `Updater.saved_release`: con `done` e stato «available» la conferma «Installa» subito, senza
  rete; con `done` niente «Hai già l'ultima versione». Test nuovi che falliscono prima; 39
  mutazioni uccise, una equivalente tolta (`parse_version` già in `newer`). 454 test, luacheck 0.
  Simulazione Colorsoft (LibriMela 4.10.35, profilo finto): Impostazioni Tascabile senza
  Aggiornamenti, Aspetto con le sole colonne, Lettura senza barra di stato; fine del numero
  «Numero finito» / «Numero successivo: Numero 2» / «Torna a Esplora», che apre la scheda; menu
  «…» e «Scarica numeri» con «numeri»; uguale di notte; 0 errori. Ritagli in
  `analisi-ux/tascabile-gruppo2/`. Prova E-3 nell'emulatore con copia del Kindle (0.36.2 + LibriMela
  4.10.22 → 0.42.0 da Altro › Aggiornamenti di LibriMela, SHA-256 verificato, «Riavvia»).
  Il primo giro è stato rifatto: nell'emulatore KOReader carica i plugin anche da `inst/`, dove
  era rimasta la 0.41.0 della prova precedente, e partivano due Tascabile. Rifatto con copia
  nuova e una cartella sola come sul Kindle (la 0.42.0 scritta dall'aggiornamento al posto di
  quella dei dati). Riavvio senza errori, nessuna `.old` nuova, 0 `mutation` verso AniList.
  S-09: «Controlla» con la 0.42.0 aggiorna la riga («Aggiornato · controllo oggi») senza avviso
  da chiudere. Impostazioni Tascabile senza Aggiornamenti, Lettura senza barra di stato. Dalla
  Home un tocco su One Piece apre il capitolo 181 alla pagina salvata (tendina «Capitolo 181 ·
  MangaWorld»); tornati alla Home One Piece è primo e al 15%. Uscita dal menu di KOReader. Dati:
  124 serie prima e dopo, `anilist.lua` uguale; in `library.lua` cambiano solo cronologia, data
  di lettura e `_backup_day`, in `settings.lua` lo stato degli aggiornamenti (più la chiave
  nuova `update_status.notes`), in `queue.lua` e `anilist_sync.lua` solo date. Come nella
  0.41.0, il capitolo in cache con il percorso relativo del Kindle è stato riscaricato come
  «(2).cbz» (effetto della copia). Ritagli nelle note (`copia-kindle/e3-0420/`). Non provato sul
  Kindle fisico.
- **0.41.0 (14/12/2026): analisi dell'interfaccia, gruppo 1, più quanto era su main dopo la
  0.40.4.** Scelte dell'utente (note `analisi-ux/scelte.md`): S-01 `M.open_item` (serie già
  aperta: `M.read` con `direct`, e `onCloseDocument` non riapre la scheda; mai aperta o in pari:
  la scheda), S-08 `Series:download_button` (56 × riga, `enqueue`, tocco lungo = menu), S-14
  `label` delle azioni di `C.large_header`, S-15 spunta per `downloaded`/`imported`, S-16
  `C.pager` con il numero a sinistra e le frecce a destra in posti fissi, S-17 niente «N
  disponibili», S-18 `COVER_SHARE` 0,13, `TITLE_SIZE` 24, righe 46; S-19 niente da fare;
  «1 capitolo in coda». Stile «Kindle» scartato (NEXT_TASKS §2). Test nuovi che falliscono prima
  delle correzioni; 8 mutazioni (S-01 ×3, S-08 ×2, S-16, S-14, S-18) tutte uccise. 446 test,
  luacheck 0. Simulazione Colorsoft (LibriMela 4.10.35 con la Home attiva, gateway di prova,
  profilo copiato prima e dopo): dalla Home al capitolo di «Alfa di prova» prima 2 tocchi e 3
  `full`, ora 1 tocco e 1 `full`; chiuso il capitolo si torna alla Home con 1 `full`; uguale di
  notte; la ⬇ mette in coda senza lampi; scheda con 5 numeri invece di 4; 0 ERROR. Confronti in
  `analisi-ux/tascabile-gruppo1/`. Prova E-3 nell'emulatore con copia del Kindle (0.36.2 +
  LibriMela 4.10.22 → 0.41.0 dal menu Aggiornamenti, SHA-256 verificato, «Riavvia»): riavvio
  senza errori, nessuna `.old` nuova, 0 `mutation` verso AniList. Dalla Home un tocco su One Piece
  apre il capitolo 181 alla pagina salvata; chiuso, si torna alla Home con One Piece primo e
  sempre al 15%. Scheda di One Piece con ⬇ e frecce a destra, di giorno e di notte. Uscita dal
  menu di KOReader. Dati: 124 serie prima e dopo, `anilist.lua` uguale; in `library.lua`
  cambiano solo date di controllo e cronologia, in `queue.lua`, `settings.lua` e
  `anilist_sync.lua` solo date e stato degli aggiornamenti. Effetto della copia: la voce in cache
  del capitolo aveva il percorso relativo del Kindle («./settings/…»), che nell'emulatore non si
  risolve, quindi il capitolo è stato riscaricato come «(2).cbz» con la stessa posizione (5%); il
  vecchio file resta. Ritagli nelle note (`copia-kindle/e3-0410/`). Non provato sul Kindle
  fisico.
- **Prima, su main dopo la 0.40.4.** N1: `text.char_count`
  conta un byte fuori da una sequenza UTF-8 valida come un carattere. N2: con UI API 1 e `attach`
  che fallisce, «LibriMela non ha accettato Tascabile: riavvia KOReader» e l'errore nel registro;
  «Aggiorna LibriMela» resta per un'altra UI API. N3: tolti `Grid.offline_label`, il ramo offline
  di `Grid.build_list`, i campi offline di `Grid.from_entry` e il commento orfano. N5: TEST.md e
  NEXT_TASKS §7. Funzioni nuove ancora congelate («Precarica capitolo dopo», «Impostazioni per
  serie»). Poi (14/12/2026), senza release: skill condivise aggiornate (21 file, `sha256sum -c`
  OK); `emu-iso.sh librimela` riceve una cartella estratta da Windows e vuole `KODEV` e `DISP`
  propri; AGENTS, CONTRIBUTING e TEST allineati alla prova E-3 e senza copia MTP sul Kindle; K12
  senza «apertura di Libreria». Poi T-08 di LibriMela (`KNOWN_LIMITATIONS` §5 di LibriMela, due
  lampi chiudendo un capitolo): `main.lua` riapre la serie con l'evento Show del FileManager
  (`Tascabile:onShow`, non consumato), prima del disegno, come LibriMela in cef9440; il
  `nextTick` resta come ripiego e non riapre una seconda volta. Test nuovo, che fallisce prima
  della correzione; tre mutazioni (riapre due volte, Show consumato, niente ripiego) tutte
  uccise. 441 test, luacheck 0. Simulazione Colorsoft (`tools/colorsoft_sim` di LibriMela
  12b4a85, `emu-iso.sh` in cartelle proprie, LibriMela 4.10.35 in modo nativo, gateway di prova,
  «Alfa di prova» n. 1 chiuso verso la scheda): con la 0.40.4 due refresh, `full` GC16 e poi
  `full` GCC16; con la correzione uno solo, `full` GCC16, stessa scheda; 0 ERROR. Non provato
  sul Kindle fisico né con la Home di LibriMela in modo autonomo.
- **0.40.2 (13/12/2026), loghi in notte.** Nella prova E-3 della 0.40.1 (copia del Kindle,
  modalità notte attivata da Controlli di LibriMela) i loghi della scheda serie erano quadratini
  bianchi senza lettere. Causa: il quadratino conteneva solo uno spazio di 1 px, e in KOReader
  `FrameContainer:getSize()` ignora `width`/`height`; con dimensione 1×0 `Tint` non tinge e
  dipinge il quadratino nero, cioè bianco a schermo, e le iniziali nere spariscono. La suite non
  lo vedeva perché il test non misurava il quadratino e gli stub dipingono senza buffer, quindi
  `Tint` prende sempre il ramo senza colore (correzione: qui c'era scritto che gli stub rispettano
  `width`, ma misurano il `FrameContainer` dal contenuto come KOReader). Ora il contenuto è un
  `CenterContainer` del lato del logo; il test controlla la dimensione del contenuto (mutazione
  che rimette la 0.40.1 uccisa). Provato prima del rilascio sulla copia con la 0.40.1 e il solo
  `logos.lua` nuovo: di notte MW `#B45309`, WC `#1E3A8A`, AL `#1F2937`, iniziali `#FFFFFF`.
  439 test, luacheck 0.
  CI e ZIP a posto (`sha256sum -c` OK, versione interna 0.40.2, stesso contenuto del tag più
  LICENSE e THIRD_PARTY_NOTICES), `check_release.sh 0.40.2` OK. Prova E-3 nell'emulatore con
  copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.40.2 dal menu): installazione e riavvio senza
  errori; Libreria di LibriMela con le serie di Tascabile; One Piece aperta: di giorno loghi
  giusti; modalità notte attivata da Controlli con la scheda aperta: MW `#B45309`, WC `#1E3A8A`,
  AL `#1F2937`, iniziali `#FFFFFF`. Esplora con il solo gruppo Novità; Impostazioni Tascabile ›
  Aspetto con «Colonne dei cataloghi: 4» (il valore salvato dallo Scaffale) e «Copertine e
  accento a colori, anche in modalità notte»; nessuna riga Raccolte, perché la copia non ha
  raccolte. `style = "scaffale"` e `theme = "bianco"` intatti, `settings.lua` con le stesse
  chiavi. Dopo l'uscita dal menu dati MangaDot uguali a prima (21, 21 AniList, 7 in Libreria, 0
  in opere, 14 `moved_to`, 1 `source_moves`), `anilist.lua` e `queue.lua` invariati, nessun
  errore nel log. Non provato sulla copia: Tascabile da solo (R2, coperto dal test) e rinomina o
  eliminazione di una raccolta (coperte dal test).
- **0.40.1 (13/12/2026), revisione della 0.40.0.** R1: in notte le iniziali dei loghi a colori
  si dipingono sopra il colore nel nero del testo (lo schermo le mostra bianche), non più come
  buchi che mostravano lo sfondo, visto nero; `C.inverted`/`C.paint_hex` in `components.lua`,
  `Logos.paint_colors` per il test di contrasto (≥ 3:1 per ogni logo, giorno e notte). R2:
  senza LibriMela `open_section` cambia scheda solo per le voci della barra (Esplora, Altro);
  Novità va sopra Esplora con la freccia indietro. R3, R7: testi di Altro › Download e Aspetto.
  R4: README. R5: Altro › Raccolte (anche dentro LibriMela, Impostazioni Tascabile) con
  Rinomina… e Elimina… (`Library:rename_collection`, nuovo; `delete_collection` lascia le serie
  in Libreria). R6: «Colonne dei cataloghi» (2, 3, 4) in Aspetto, stessa chiave
  `library_columns`. Test su `continue_reading` con una fonte non caricata (Z7). Commento di
  `_requeue_sources_back` corretto. Restano, innocui, i rami `theme.dark`/`light_ink` in
  `components.lua` e il caso R8 (LibriMela che rifiuta l'attach), solo annotato.
  8 mutazioni (Z5, Z7, R1 ×2, R2, R5 ×2, R6), tutte uccise. 439 test, luacheck 0. CI e ZIP a
  posto, `check_release.sh 0.40.1` OK. Prova E-3 con copia del Kindle (0.36.2 + LibriMela
  4.10.22 → 0.40.1 dal menu): installazione e riavvio senza errori; Libreria di LibriMela con le
  serie di Tascabile; One Piece aperta, di giorno loghi corretti; **di notte loghi bianchi senza
  lettere** (corretto nella 0.40.2). Dopo l'uscita dal menu dati MangaDot uguali a prima (21, 21
  AniList, 7 in Libreria, 0 in opere, 14 `moved_to`, 1 `source_moves`), `anilist.lua` e
  `queue.lua` invariati, `settings.lua` con le stesse chiavi e `style`/`theme` salvati intatti,
  nessun errore nel log.
- **0.40.0 (13/12/2026), gruppo 4: solo Mela, dentro LibriMela.** Decisione dell'utente del
  13/12/2026 («Togli tutto»): tolte Home, Libreria e Cronologia di Tascabile (`home.lua`,
  `library.lua`, `history.lua`), gli stili Scaffale e Indice e i temi Paper, Bianco, Alto
  contrasto e Scuro. Senza LibriMela si apre su Esplora (Novità, ricerca, fonti) e Altro, con la
  riga «Per Libreria e Cronologia attiva LibriMela»; la base della pila è Esplora in entrambi i
  casi. Le impostazioni salvate (`scaffale`, `indice`, `dark`, `paper`…) restano nel file e si
  leggono come Mela (`Style.get`, `Theme.new`); `storage/library.lua` e le raccolte non cambiano.
  Notte: palette Mela chiara con `screen_inverted`, come LibriMela. «Non aggiunti» di AniList in
  Altro › AniList. Pulizia: tolti i rami `C.style.mela` sempre veri e i loro `else` (schermate,
  componenti, `sheet.lua` senza modo «native»); `style.lua` resta con le due varianti di Mela
  (da sola e dentro LibriMela: carattere dei titoli dai token, barra delle pagine completa).
  Restano, innocui, i rami `theme.dark`/`theme.night` in `components.lua` (il tema non li
  imposta più). Punti bassi della revisione della 0.39.4: P1 fonte «non caricata» (nome e
  stato, pulsante «Fonte non caricata», nessun invito a scollegarla); P2 `continue_reading` con
  `Registry.retired` e download `source_missing` rimessi in coda all'avvio della coda; P3
  `settle_gone_works` opera per opera, tutto o niente; P4 `peek_chapter_data` ripara una volta
  un file danneggiato; P5 `Context.new` regge un errore di `settle_gone_works`. 16 mutazioni
  (P1–P4 e gruppo 4), tutte uccise dopo due test rafforzati (avvio della coda, opera
  ripristinata). 435 test, luacheck 0. CI e ZIP a posto (`sha256sum -c` OK, versione interna
  0.40.0, stesso contenuto del tag più LICENSE e THIRD_PARTY_NOTICES), `check_release.sh 0.40.0`
  OK. Prova E-3 nell'emulatore con copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.40.0 dal
  menu): riavvio senza errori; nella cartella installata non restano `home.lua`, `library.lua`
  né `history.lua`. Dentro LibriMela come prima: Home e Libreria di LibriMela con le serie di
  Tascabile, One Piece aperta dalla Libreria (scheda Mela, «Riprendi · Cap. 181»), indietro
  torna alla Libreria di LibriMela; in Esplora il gruppo «Tascabile» ha solo Novità, senza la
  riga «Per Libreria e Cronologia attiva LibriMela». La copia aveva salvati `style = "scaffale"`
  e `theme = "bianco"`: letti come Mela, e `settings.lua` non è stato riscritto dalla 0.40.0
  (stesse chiavi, stessi valori, ultima scrittura prima dell'installazione). Dopo l'uscita dal
  menu dati MangaDot uguali a prima (21, 21 AniList, 7 in Libreria, 0 in opere, 14 `moved_to`,
  1 `source_moves`), `anilist.lua` e `queue.lua` invariati, nessun errore nel log. Non provato
  qui: Tascabile da solo (senza LibriMela) sulla copia, e la modalità notte.
- **0.39.4 (13/12/2026), revisione della 0.39.3.** R1: `Registry.definitions()` carica ogni
  modulo con `pcall(require)`, salta quello rotto (un avviso nel log, l'elenco si costruisce una
  volta) e assegna comunque l'elenco: in LuaJIT un `require` fallito resta fallito, e la 0.39.3
  dava errore a ogni `definitions()`/`Context.new`. Una fonte saltata non è `retired`, quindi
  nessuna principale si sposta. Il test ora non rimette il modulo: lo fa fallire a ogni
  `require`, con registro e Context nuovi, e controlla le altre fonti, un solo avviso, due
  `Context.new` e la principale della fonte rotta. R2/R3: `carry_progress` cerca il capitolo con
  `peek_chapter_data` e apre `chapter_data` solo per scrivere; test di riapertura senza
  salvataggi né file dei capitoli tenuti aperti. R4: `Context.new` salta `settle_gone_works` con
  l'indice in sola lettura, e la protegge con un `pcall`. 5 mutazioni (registro della 0.39.3,
  log, riga dell'idempotenza, `peek`, sola lettura), tutte uccise. 434 test, luacheck 0. CI e
  ZIP a posto, `check_release.sh 0.39.4` OK. Prova E-3 nell'emulatore con copia del Kindle
  (0.36.2 + LibriMela 4.10.22 → 0.39.4 dal menu): riavvio senza errori, nessun avviso «fonte non
  caricata» nel log (tutte le fonti si caricano); Home come prima; dopo l'uscita dal menu dati
  MangaDot uguali a `library.lua.bak` (21, 21 AniList, 7 in Libreria, 0 in opere, 14
  `moved_to`); mappa 13/13 con nome; account AniList invariato; log pulito.
- **0.39.3 (13/12/2026), revisione della 0.39.2.** Q1: `link` legge le date di lettura di
  tutte le voci prima dell'unione (`before`); `carry_progress(old, new, before)` non torna mai
  indietro (nuova già a un numero uguale o più alto, o letta più di recente secondo `before`).
  Q2: capitolo mancante → il più vicino sotto, senza pagina; `_settle_gone(work, prefer,
  before)` sostituisce `_replace_gone_primary` e porta il capitolo in corso dalla fonte tolta
  letta per ultima anche quando la principale è già attiva (unione automatica, «Rendi
  principale» via `make_primary`); `settle_gone_works()` all'apertura del Context sistema le
  opere collegate nella 0.39.0–0.39.1; `continue_reading` mette la principale attiva al posto di
  una voce di fonte tolta. Q3: `Registry.retired` (solo `FORMER_NAMES`) per le regole delle
  opere; `definitions()` assegna l'elenco solo a caricamento finito. Q4: `series_list` mostra la
  principale al posto di una secondaria con download. Q5: `tracking_off` passa con
  `_set_primary` e `_merge_library`. Q6: `unlink` della principale preferisce una fonte attiva.
  Q7: numeri ripetuti → stessa posizione relativa. «Rendi principale» nascosto per una fonte
  tolta. 19 mutazioni, tutte uccise (3 dopo test aggiunti). 432 test, luacheck 0. CI e ZIP a
  posto, `check_release.sh 0.39.3` OK. Prova E-3 nell'emulatore con copia del Kindle (0.36.2 +
  LibriMela 4.10.22 → 0.39.3 dal menu): note complete dall'inizio nel dialogo; riavvio senza
  errori; Home di LibriMela come prima (MF Ghost cap. 81 sulla voce Atsumaru). Le serie MangaDot
  della copia non sono in opere, quindi `settle_gone_works` non cambia niente: dopo l'uscita dal
  menu 21 serie MangaDot, 21 con AniList, 7 in Libreria, 0 in opere, 14 `moved_to`, come in
  `library.lua.bak`; mappa 13/13 con nome; account AniList invariato; log pulito. Opere
  collegate nella 0.39.0–0.39.1 e collegamento di una serie MangaDot in corso: da provare sul
  Kindle.
- **0.39.2 (13/12/2026), revisione della 0.39.0–0.39.1.** P1: `Works:link` chiama
  `_replace_gone_primary(work, other)` (anche nel ramo «stessa opera»): una principale di una
  fonte tolta passa a `other` se attiva, altrimenti alla migliore delle attive
  (`M.better_primary`), con `make_primary` (stato, Libreria, preferito, raccolte,
  tracciamento) e `carry_progress` (capitolo in corso per numero, con pagina; ripresa dalla
  vecchia `core/source_move.lua`). Vale per Gestisci fonti e per l'unione automatica (P5).
  `continue_reading`: in un'opera vince una fonte attiva, poi l'ultima letta. `SeriesSources`
  all'uscita porta la scheda sulla nuova principale. P2: `App:cover_path(screen, url, referer,
  source)`: fonte tolta → solo la cache (10 chiamate aggiornate). P3: test di `moved_to`. P6:
  niente «download» in `item_actions` per una fonte tolta. P7: messaggio «…oppure toglila dalla
  Libreria», con «diventa la principale e riprende dal capitolo in corso». P8: commento del test.
  P4: K15, README (blocco storico), DESIGN (filtro della Libreria). Dentro anche 60ef12c
  (`excerpt`); nel CHANGELOG niente «## [» citato, perché le versioni installate hanno ancora
  il difetto. 12 mutazioni (P1 ×3, stessa opera, Continua a leggere, moved_to, scheda, P2
  ×3, P6), tutte uccise. 423 test, luacheck 0. CI e ZIP a posto, `check_release.sh 0.39.2` OK.
  Prova E-3 nell'emulatore con copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.39.2 dal menu):
  il dialogo di aggiornamento mostra di nuovo tutti i punti dall'inizio; riavvio senza errori.
  «Apocalypse Zero» (MangaDot) si apre con «Collega una fonte»; Gestisci fonti mostra MangaDot
  «non più disponibile» come principale e propone serie Atsumaru con titoli diversi, quindi
  non collegate. Nella copia l'unica serie MangaDot con un capitolo in corso («MF Ghost») era
  già stata spostata (`moved_to`): Home apre la voce Atsumaru al cap. 81. Il collegamento a una
  serie MangaDot in corso resta da provare sul Kindle (CHANGELOG). Uscita dal menu: mappa con 13
  voci, tutte col nome; serie MangaDot come in `library.lua.bak` (21, 21 con AniList, 7 in
  Libreria, 14 `moved_to`); account AniList invariato; log pulito.
- **0.39.1 (13/12/2026), revisione della 0.38.3.** `check_release.sh`: di nuovo ancoraggi
  (`^…$`) con i punti della versione protetti (`${V//./\\.}`): fermano «### [V]», VERSION in un
  commento o con testo dopo, README fuori dalla riga «> **Stato»; provati su file finti. Test:
  `Catalog:on_page` oltre gli elementi caricati con `has_more` (pagina nuova, `load_more`,
  «page»); il controllo statico conta ogni `refresh(` del corpo di `on_page` contro i
  `refresh("page")` (vede anche il secondo di Catalog). README: 4.10.28 basta per le schermate
  di Tascabile, 4.10.29 consigliata per il lettore. 3 mutazioni sul catalogo (niente
  caricamento, «ui», «flip»), tutte uccise. 417 test, luacheck 0. CI e ZIP a posto,
  `check_release.sh 0.39.1` OK. Prova E-3 nell'emulatore con copia del Kindle (0.36.2 +
  LibriMela 4.10.22 → 0.39.1 dal menu): riavvio senza errori; Più letti e uscita dal menu: mappa
  con 13 voci, tutte col nome; account AniList invariato; log pulito. Il dialogo di
  aggiornamento mostrava solo l'ultimo punto delle note: `Updater.excerpt` cercava «## [»
  anche a metà riga e la nota citava «### [X.Y.Z]». Corretto dopo il tag (intestazione solo a
  inizio riga, test in `test_update`, 418 test); esce con la prossima release, la Release
  0.39.1 resta com'è.
- **0.39.0 (13/12/2026), gruppo 3: avanzi di MangaDot.** Scelta dell'utente («Toglile pure»),
  passata dalla sessione di analisi, con 21 serie MangaDot non spostate sulla copia del Kindle.
  Tolti `core/source_move.lua` (97 righe), `ui/source_move.lua` (173), `Registry.RETIRED` e la
  domanda all'apertura in `main.lua`. `Registry.gone` dà solo `{ name }`; il nome «MangaDot»
  resta in `FORMER_NAMES` (solo per i messaggi e il filtro «Fonte» di LibriMela). Il messaggio di
  una fonte tolta aggiunge «oppure puoi toglierla dalla Libreria». `moved_to` resta letto in
  `continue_reading` (librerie spostate dalla 0.31 alla 0.38). Restano `Registry.gone` e le frasi
  «non più disponibile» (valgono anche per una fonte sconosciuta da un backup), il logo e le
  regole delle opere. Test: tolti `test_source_move` (5) e i 5 test dello spostamento in
  `test_ui_smoke`; il test dell'unione automatica che non sceglie una fonte tolta è passato in
  `test_works`; il test della serie MangaDot ora controlla id AniList, stato, letture, niente
  `source_moves`, moduli assenti e la rimozione a mano dalla Libreria. 4 mutazioni (senza il
  nome, messaggio senza Libreria, fonte tolta principale, MangaDot come fonte esistente), tutte
  uccise. 417 test, luacheck 0. CI e ZIP a posto, `check_release.sh 0.39.0` OK. Prova E-3
  nell'emulatore con copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.39.0 dal menu), con le 21
  serie MangaDot: riavvio senza errori; aprendo Tascabile (Esplora › Libreria di Tascabile)
  nessuna domanda; una serie MangaDot in Libreria si apre senza errori con «MangaDot · non più
  disponibile», «Collega una fonte» e il collegamento AniList. Dopo l'uscita dal menu: ancora 21
  serie MangaDot, 21 con id AniList, 7 in Libreria, come nella copia di sicurezza; il vecchio
  `source_moves` della 0.36.2 resta com'era; file dell'account AniList invariato; nessun errore
  nel log. Il filtro «Fonte» della Libreria non elenca le fonti tolte (come prima). La sezione
  [0.39.0] del CHANGELOG iniziava con «Lo spostamento…» senza «Tolto»: nel dialogo di
  aggiornamento si leggeva male; corretta nel repository, la Release resta com'è.
- **0.38.3 (13/12/2026), revisione della 0.38.1–0.38.2.** `C.pager`: «Vai alla pagina» con la
  pagina mostrata non chiama `on_change`. `Catalog:on_page` oltre la fine di un elenco senza
  `has_more`: nessun refresh. `OnlineNames:_set`: una data nel futuro diventa `clock()`.
  `check_release.sh`: il commit deve essere in cima al ramo sul remoto (`git ls-remote origin
  refs/heads/<ramo>`, non più `@{u}`); confronti con `grep -F`. README: LibriMela 4.0 (serie),
  4.3 (azioni), 4.10.28 (Correzione colori; consigliata 4.10.29). Test: controllo statico su
  tutto il corpo di ogni `on_page` e di ogni callback `function(pg|p) self.page = …` (≥ 23);
  refresh completo dopo `full_refresh_every` cambi «page»; data della cronologia con l'orologio
  della mappa spostato (la cronologia usa quello della libreria); uscita senza modifiche che non
  scrive e errore di `save_if_dirty` che non esce. 10 mutazioni (data nel futuro, stessa pagina,
  catalogo oltre la fine, Q6, Q1, Q1b, Q1c, M5b, N2, N6), tutte uccise. 426 test, luacheck 0.
  Gruppo 3 fermo: sulla copia del Kindle ci sono 21 serie MangaDot non spostate. CI e ZIP a posto,
  `check_release.sh 0.38.3` OK. Prova E-3 nell'emulatore con copia del Kindle (0.36.2 +
  LibriMela 4.10.22 → 0.38.3 dal menu): aggiornamento e riavvio senza errori; Più letti e uscita
  dal menu: mappa con 13 voci, tutte col nome; file dell'account AniList invariato; nessun errore
  nel log.
- **0.38.2 (13/12/2026), revisione della 0.38.0.** `App:refresh("page")`: il vero cambio pagina
  di una schermata (23 chiamate dei paginatori: `self.page = target|pg|p`); conta per il refresh
  completo come "flip". Solo "page", con copertine e tema a colori, chiede `refreshMode("ui",
  true, true)`; "flip" (aprire una schermata, indietro, scheda, filtro, ordine, colonne, vista)
  non lo chiede più. Tema grigio: mai flashui. Tolto il ramo `path.bb` di `C.cover` (nessuno lo
  usava). Test: casi che non lampeggiano (apertura, indietro, scheda, filtro, ordine, colonne),
  controllo statico dei paginatori, tema grigio delle copertine (X1, X2). CHANGELOG [0.38.0] con
  il menu giusto (Schermo e refresh › Correzione colori); commento del test sulla MINOR 6. 7
  mutazioni, tutte uccise. 424 test, luacheck 0. (I punti della revisione 0.37.6 erano già nella
  0.38.1.) CI e ZIP a posto, `check_release.sh 0.38.2` OK. Prova E-3 nell'emulatore con
  copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.38.2 dal menu): aggiornamento e riavvio senza
  errori; Più letti e uscita dal menu: mappa con 13 voci, tutte col nome; file dell'account
  AniList invariato; nessun errore nel log. La copia ha LibriMela 4.10.22, senza Correzione
  colori: il lampo a Forte lo provano solo i test.
- **0.38.1 (13/12/2026), revisione della 0.37.6.** `main.lua`: `onFlushSettings` e `onSuspend`
  salvano la mappa della cache online se ha modifiche in sospeso (KOReader butta i timer
  all'uscita); senza contesto non lo creano. Caso D: un file ancora nella cache (registrato in
  `paths`) prende il nome dalla mappa se la voce è dello stesso capitolo, altrimenti lo impara
  con la data del file (`mtime`). Caso E: con la mappa piena una voce più vecchia di tutte non
  entra, `learn` dà false senza `dirty` e `remember` non lo tratta come errore. Test contro
  M1–M5 della revisione (timer che salva e si riprogramma, formule di cartella di lavoro e
  avanzamento scritte nel test, date conservate). `tests/run.lua` installa gli stub con
  `TASCABILE_TEST`: ogni file gira da solo (somma 423). `scripts/check_release.sh` nel
  repository (anche tag sul remoto con `git ls-remote`, «Stato» del README, commit già sul
  remoto), citato in CONTRIBUTING e README. README: LibriMela 4.3+ (Content API 1.1) e 4.10.29+
  (MINOR 7). Misure caso D, 60 serie e 200 file in cache: 0.38.0 1460 e 1381 ms (60 archivi a
  ogni avvio), 0.38.1 1262 e 7,8 ms (0 archivi al secondo). 12 mutazioni, tutte uccise. 423
  test, luacheck 0. CI e ZIP a posto; `scripts/check_release.sh 0.38.1` dà OK (e FERMO con 0.38.0).
  Prova E-3 nell'emulatore con copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.38.1 dal menu):
  aggiornamento e riavvio senza errori; la mappa non c'era; Più letti e uscita da Spegni › Esci
  da KOReader circa 5 s dopo: dopo l'uscita la mappa ha 13 voci, tutte col nome (11 nella prova
  della 0.37.6: in più i file ancora in cache, caso D). Nella prova non si distingue se ha scritto
  il timer o FlushSettings: lo prova il test. File dell'account AniList invariato.
- **0.38.0 (13/12/2026), colori.** UI API MINOR 7 di LibriMela 4.10.29 (`ui/librimela.lua`:
  `color_level`, `saturate`, `refresh_mode`, solo con la MINOR 7, ognuna in `pcall`; un livello
  sconosciuto vale Spenta). Le copertine in cache (`C.covers_begin(cache, fix)`) hanno il livello
  nella chiave: un livello nuovo decodifica e satura una volta, le copertine del livello di prima
  si liberano; a Spenta `saturate` non si chiama. (Il ramo delle copertine in memoria di KOReader, saturato
  qui, non lo usava nessuna schermata: tolto nella 0.38.2.) `App:refresh("flip")` chiede `refreshMode("ui", true, true)` solo se
  la schermata ha copertine: a Forte "flashui", altrimenti "partial" come prima. Il livello si
  rilegge a ogni ricostruzione, quindi anche con `on_refresh`. Nei capitoli aperti nessuna regola
  di Tascabile: decide LibriMela pagina per pagina. Revisione 0.37.5: tolti `client_id`,
  `set_client_id`, `authorize_url` e le rotte QR del gateway di prova (la riga `client_id=` di
  anilist.txt si ignora, l'uscita dall'account lascia gli altri dati del file); KNOWN_LIMITATIONS,
  NEXT_TASKS e commenti aggiornati; messaggio di Atsumaru con i titoli per adulti
  (`hides_adult`); frasi del CHANGELOG [0.37.5]. Simula Colorsoft sulla copia del Kindle con
  LibriMela 4.10.29: croma media delle copertine di Tascabile da 8,5 (Spenta) a 11,1 (Media),
  quelle di LibriMela da 8,7 a 10,6. Test prima del codice; 14 mutazioni, 12 uccise (le
  2 sopravvissute toglievano controlli ridondanti sul tema grigio, poi tolti dal codice). 419 test, luacheck 0. CI
  e ZIP a posto, controllo prima del tag superato. Prova E-3 nell'emulatore con copia del Kindle
  (0.36.2 + LibriMela 4.10.22 → 0.38.0 dal menu): aggiornamento e riavvio senza errori; file
  dell'account AniList invariato, ancora collegato, «Sincronizza ora» senza `mutation`; Più letti
  senza «Senza titolo»; nei dati cambiano solo i contatori della serie e lo stato del controllo
  aggiornamenti; uscita da Spegni › Esci da KOReader. (Con LibriMela 4.10.22 la Correzione colori
  non c'è: le copertine restano com'erano, come previsto.)
- **0.37.6 (13/12/2026), revisione della 0.37.3.** `describe` ricorda nella mappa il nome dei
  capitoli delle voci vecchie (`OnlineNames:learn`: in memoria, salvato dopo 5 s o con
  `Context:save`), sia per le voci della 0.37.3 senza nome sia per le letture trovate nella
  cronologia: l'archivio dei capitoli si apre una volta, poi più. Voci della mappa controllate una
  a una (id esadecimale, serie, capitolo stringa o numero; nome facoltativo); un capitolo tabella è
  rifiutato. Test sul limite predefinito di 500. Una formula sola per il codice di un capitolo
  (`OnlineNames.chapter_code`): file online, file di avanzamento della coda e cartella di lavoro.
  L'espulsione resta per data di download (scritto nel modulo e in ARCHITETTURA). CHANGELOG della
  0.37.3 con i casi veri invece di «sempre». Misure: 60 serie da 1500 capitoli, 200 voci senza
  nome: 0.37.5 1443 e 1353 ms (60 archivi a ogni avvio), 0.37.6 1254 ms al primo avvio e 5,6 ms
  al secondo (0 archivi). Copia del Kindle (18 voci): 0.37.5 85 e 92 ms (11 archivi), 0.37.6 89 e
  0,4 ms (0 archivi). Test prima del codice; 6 mutazioni, tutte uccise. 416 test, luacheck 0. CI e ZIP
  a posto; il commit di versione è passato dal controllo prima del tag (albero pulito, file attesi
  nel commit, VERSION e CHANGELOG). Prova E-3 nell'emulatore con copia del Kindle (0.36.2 +
  LibriMela 4.10.22 → 0.37.6 dal menu): aggiornamento e riavvio senza errori; la mappa non c'era,
  dopo l'apertura di Statistiche › Più letti ha 11 voci, tutte col nome del capitolo (letture
  trovate nella cronologia); Più letti senza «Senza titolo»; nei dati cambiano solo i contatori
  della serie (il file del Capitolo 181 manca nella copia: percorso relativo) e lo stato del
  controllo aggiornamenti; uscita da Spegni › Esci da KOReader.
- **0.37.5 (13/12/2026), pulizia gruppo 2 e revisione della 0.37.1-0.37.2.** Il tag v0.37.4 è
  senza release: `git add` si è fermato su un percorso già tolto e il commit «Tascabile 0.37.4»
  conteneva solo la fixture cancellata; la CI ha fermato la release (tag diverso dalla versione).
  Il tag resta (niente cancellazioni di riferimenti senza permesso), il contenuto esce come 0.37.5. Tolto l'accesso
  ad AniList con codice QR (`Gateway:anilist_login/anilist_poll`, schermata, test, sezione di
  `docs/GATEWAY.md`): nessun gateway aveva le rotte; resta `anilist.txt`. Il fornitore per
  LibriMela è solo Content API 1.1 (via `actions`, `menu` e il bivio per gli host senza MINOR).
  `Settings._no_adult` resta per ora. Dalla revisione: la mappa della cache online tiene anche il
  nome del capitolo, così `describe` non carica l'archivio dei capitoli (la cronologia di lettura
  resta per le letture di prima); un nome solo per i file online (`OnlineNames.file_name`), usato
  dalla coda e da `describe`; nomi della 0.8.0 (separatore `/`) ritrovati; voci rovinate della
  cronologia saltate una a una; test sul limite di 200 voci; test sui nomi dei generi di
  MangaWorld («Adulti», «Hentai»); Atsumaru prova ogni campo copertina con `Atsu.image`;
  messaggio neutro in `catalog.lua`; tolta la fixture `weebcentral/latest-1-2026-11.html`; righe
  vuote prima dei titoli del CHANGELOG. Test prima del codice; 13 mutazioni, tutte uccise (M1c,
  M3a, M4c della revisione comprese). Tempi di `describe` sulla cronologia della copia del Kindle
  (PC, 18 voci): 0.37.3 55,7 ms con 9 archivi, 0.37.4 73,5 ms con 11 archivi ma 14 righe
  descritte invece di 11 (le 3 in più sono letture vecchie, ritrovate coi nomi della 0.8.0).
  Le letture nuove non caricano archivi. 414 test, luacheck 0. CI e ZIP a posto. Prova E-3
  nell'emulatore con copia del Kindle (0.36.2 + LibriMela 4.10.22 → 0.37.5 dal menu): aggiornamento
  e riavvio senza errori; il Capitolo 182 letto online scrive nella mappa serie, capitolo e
  «Capitolo 182»; dopo «Svuota» Più letti senza «Senza titolo»; nella Libreria di LibriMela la
  pressione lunga su una serie di Tascabile mostra le azioni 1.1 (Leggi il successivo, Segna tutto,
  Scarica capitoli…, Apri la scheda…); Altro › AniList collegato, sincronizzazione senza
  `mutation`; uscita da Spegni › Esci da KOReader.
- **0.49.3 (24/12/2026): velocità.** Scelte dall'utente dal
  rapporto di ottimizzazione. Connessione riusata tra le pagine di un capitolo
  (`network/keepalive.lua`), controllo delle prime pagine ogni 0,25 s con il testo riletto ogni
  secondo (`Sheet.wait`, `check`), schermate costruite una volta sola all'apertura
  (`build_on_show`), barra di stato tolta prima del primo disegno. Misure sul PC: capitolo di 20
  immagini da 400 KB con 80 ms di andata e ritorno 5,1 → 1,9 s; capitolo vero di 15 pagine (copia
  del Kindle) con 6 ms 1,2 → 0,3 s (server locale, anche con i file Lua
  di LuaSocket e LuaSec della stabile v2026.07.1). Emulatore con copia del Kindle: apertura di
  Esplora da 9 a 4 copertine decodificate, scheda di una serie da 5 a 0; schermate uguali pixel per
  pixel tranne l'orologio. 553 test, luacheck 0. Un server guasto che dichiara una
  lunghezza più corta del vero non mette più i resti di un'immagine al posto della pagina dopo
  (trovato dalla revisione prima della release). **Non provato:** Kindle, fonti vere.
  E-3 del 24/12/2026 (emulatore con copia del Kindle di oggi): 0.49.2 → 0.49.3 dal menu di LibriMela
  4.17.1, SHA-256 verificato, nessuna cartella `.old` rimasta, 24 capitoli e tutti i libri uguali;
  nella Libreria cambiata solo la lettura fatta durante la prova; 0 errori.
- **0.49.4 (24/12/2026):** corretti i difetti delle revisioni: immagini
  interrotte, capitoli MangaWorld incompleti, copertine oltre 2 MB, precedenza al capitolo toccato,
  titoli e stati di MangaWorld, 100% alla chiusura, connessione rimasta ferma. 562 test. Prove con la
  copia del Kindle dell'utente: 393 pagine e 340 copertine vere accettate, nessuna delle 2199 copie
  tagliate; con un server locale che ne taglia tre per capitolo, 60/60, 18/18 e 15/15 pagine identiche
  (0.49.3: 57, 15 e 12). Nell'emulatore (Colorsoft), pagine vere a 0,4 s l'una e nessuna rete: il
  capitolo toccato durante un download normale si apre dopo 3 s invece di 10, quello lasciato riprende
  e finisce intero; chiuso sull'ultima pagina in arrivo resta al 20% invece del 100%. Non provato: siti
  veri, copertine grandi dal sito, risveglio e Kindle vero. Se il Kindle si addormenta a metà di una
  pagina, al risveglio l'attesa può ancora arrivare a circa 17 s. Release: ZIP verificato (SHA-256,
  stesso contenuto del tag più LICENSE e THIRD_PARTY_NOTICES). E-3 del 24/12/2026 (emulatore con copia
  del Kindle): 0.49.3 → 0.49.4 dal menu di LibriMela 4.17.1, SHA-256 verificato, nessuna cartella
  `.old`, capitoli e libri uguali; nella Libreria cambiati solo il giorno del backup e la lettura
  fatta durante la prova; 0 errori.
- **0.49.5 (24/12/2026):** corretti i punti della sua revisione: pulsanti
  «Pagina N» contati e non letti come numeri, HTML del capitolo interrotto, capitolo toccato dopo una
  caduta della rete, messaggio e pausa per le immagini sempre incomplete. 567 test; coperte le quattro
  mutazioni che sopravvivevano. Sul sito vero, 12 capitoli (solo HTML): pulsanti e immagini uguali in
  tutti, risposta a blocchi, quindi un'interruzione si riconosceva già. Emulatore con copia del Kindle:
  capitolo toccato aperto dopo 2,7 s, 3 capitoli interi, 0 errori. Resta: immagini dal Network Gateway
  non controllate fino in fondo. Non provato: Kindle vero. Seconda revisione positiva
  (2500 sequenze della coda, HTML tagliato in 1615 punti); dopo, tolti dal registro l'indirizzo
  dell'immagine e il titolo della serie. Release: ZIP verificato (SHA-256, stesso contenuto del tag
  più LICENSE e THIRD_PARTY_NOTICES). E-3 del 24/12/2026 (emulatore con copia del Kindle): 0.49.4 →
  0.49.5 dal menu di LibriMela 4.17.1, SHA-256 verificato, nessuna cartella `.old`, capitoli e libri
  uguali; nella Libreria cambiati solo il giorno del backup e l'ora dell'ultima lettura; 0 errori.
- **0.50.0 (24/12/2026):** velocità. Salvataggi di Libreria e progressi dopo la schermata
  (`Context`: rinvio di 1-5 s; chiusura del libro, pausa e uscita salvano subito), miniature già alla
  misura giusta in `thumbs` (30 MB), testi chiesti in gzip (`network/gzip.lua`; mai immagini, file e
  gateway), CRC calcolato una volta, copertine a gruppi di 6 (al massimo 3 s, si fermano al primo
  errore passeggero), `verify_files` solo sulle serie cambiate, ridisegno al cambio di rete solo se
  serve. Corretti: riavvio a metà capitolo, pagine aggiunte dalla fonte, copie promosse nella cache.
  Emulatore con copia del Kindle (una misura per caso): Home dopo Esplora 253 → 65-110 ms, Esplora
  riaperta 156 → 38-45 ms, primo fotogramma del fumetto 1458 → 469-571 ms. Siti veri: Home di
  MangaWorld 178 → 20 KB. Provate e scartate le pagine in JPEG grigio: 276 → 271 KB, più lente da
  scrivere e da leggere. Revisione: due difetti medi e uno basso, corretti con i loro test. 589 test.
  Non provato: Kindle vero. Release: ZIP verificato (SHA-256, stesso contenuto del tag più LICENSE e
  THIRD_PARTY_NOTICES). E-3 del 24/12/2026 (emulatore con copia del Kindle): prima LibriMela 4.17.1 →
  4.18.0, poi 0.49.5 → 0.50.0 dal menu di LibriMela, SHA-256 verificato; 165 file di capitoli, libri e
  Libreria uguali, 0 errori.
- **0.50.1 (24/12/2026):** logica, dopo una rilettura di tutto il codice (elenco nel CHANGELOG, un
  test per difetto in `test_logic.lua` e `test_tracker.lua`). Novità interne: `Library:batch`,
  `set_read_many`, `place_dropped` (posizione di un capitolo tolto dalla fonte),
  `text.listed_chapter_number` (prologhi ed extra senza numero: l'elenco tiene l'ordine del sito),
  `Tracker:_unqueue`, `Queue:_delete_many`; tolto il codice mai usato. Le cartelle `.sdr` dei capitoli
  eliminati restano apposta: LibriMela ci riconosce i capitoli in Cronologia e Statistiche.
  Copia del Kindle (128 serie, codice su PC): conteggi uguali alla 0.50.0, backup e ripristino riusciti,
  10 capitoli eliminati in 15 ms (prima 282). Revisione: cinque difetti medi e sei bassi, corretti.
  615 test. Non provato: Kindle vero. Release: ZIP verificato (SHA-256, stesso contenuto del tag più
  LICENSE e THIRD_PARTY_NOTICES). E-3 del 24/12/2026 (emulatore con copia del Kindle): 0.50.0 →
  0.50.1, poi LibriMela 4.18.0 → 4.18.1 dal menu di LibriMela, SHA-256 verificato; 165 file di
  capitoli, libri e Libreria uguali, 0 errori.
- **Skill per gli agenti (08/12/2026):** le 7 skill condivise con LibriMela (uguali byte per byte)
  sostituiscono `koreader-eink-mela`; i documenti che le skill trovano diversi dal codice
  (AGENTS §3, `docs/DESIGN.md`, `docs/TEST.md`, `S.COLOR`, `Covers:trim`) attendono l'approvazione.
- **Limiti aperti e cosa guardare sul dispositivo:** [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md).

## Prove sul Kindle

L'utente prova le release e comunica l'esito in chat («provata la X, ok» oppure il problema).
L'assistente aggiunge qui una riga: versione, data, esito. Un problema va anche in
[NEXT_TASKS.md](NEXT_TASKS.md).

| Versione | Data | Esito |
|---|---|---|
| 0.1.0 | 29/11/2026 | Ok: capitolo MangaWorld scaricato, CBZ aperto nel lettore nativo |
| 0.2.0 | 29/11/2026 | Problema: non si poteva uscire (corretto nella 0.2.1) |
| Release recenti (versioni esatte non registrate) | entro l'08/12/2026 | Ok: nessun problema segnalato dall'utente |
| 0.36.1 (con LibriMela 4.10.22), Kindle Colorsoft | 13/12/2026 | Ok, nessun problema rilevato dall'utente: tutti i punti «Da provare sul Kindle» dalla 0.31.0 alla 0.36.1. Le prove per «Colorsoft e Paperwhite» valgono per il Colorsoft; il Paperwhite si prova solo nell'emulatore (l'utente non lo ha). Dopo sono arrivate due segnalazioni: titoli 18+ e copertine schiacciate su Atsumaru (0.36.2, 0.36.3) |

L'utente non usa più SimpleUI (13/12/2026): integrazione tolta nella 0.37.0.

## Decisioni di design

- **Il design Mela è l'unico stile** (id `libreria`; dentro LibriMela lo stile interno
  `librimela`, con i suoi token). Scaffale e Indice sono stati tolti nella 0.40.0 (gruppo 4 della
  pulizia): uno stile salvato da una versione precedente resta scritto nelle impostazioni e si
  legge come Mela, così si può tornare indietro.
- **Tema Mela, l'unico dalla 0.40.0.** Paper, Bianco, Alto contrasto e Scuro sono stati tolti; un
  tema salvato prima resta scritto e si legge come Mela. La notte è sempre l'inversione di KOReader
  (`screen_inverted`), anche da sola: nessuna palette scura propria. Il vecchio passaggio una tantum
  da Paper a Mela (`Settings._mela_once`, chiave `mela_v012`) resta, senza aumento dello schema.
- **Colore di richiamo.** L'arancione di LibriMela (`#E8590C`, `UI.ACCENT`) solo con il rendering a
  colori, dipinto con `colorblitFromRGB32` (`C.tint`) perché i FrameContainer riducono i colori al
  grigio; in modalità notte già invertito. In bianco e nero resta l'inchiostro nero in grassetto
  (confermato dall'utente, non grigio scuro).
- **Coerenza con LibriMela (volute):** colori da `UI.COLOR`; pulsanti tondi da 48 con anello
  grigio; gruppi con raggio 12 e filo `#E2E2E2` per le righe dense (LibriMela usa 22), dentro
  LibriMela il raggio viene dal token `radius_card`; pager «Pagina X di Y» dentro LibriMela,
  «1 / N» da solo.
- **Ritorno dalla lettura (N-03):** le pile delle schermate si conservano (stessa pagina, stesso
  filtro). Una lettura partita dalla Home o dalla Libreria di LibriMela torna alla scheda della serie
  nella stessa scheda di LibriMela; poi «indietro» porta alla griglia.
- **Dentro LibriMela niente schede di Tascabile:** Esplora è la radice (0.13.0).
- **Widget di LibriMela quando l'API li offre** (UI API 1.3+: fogli, conferme, avvisi, campi di
  testo, gruppi, interruttori, stati vuoti), altrimenti ricostruiti da Tascabile con lo stesso
  aspetto. I mattoni passano dall'involucro `M.safe` (`ui/librimela.lua`); nove chiamate hanno
  invece un `pcall` diretto (un errore viene ignorato o fa usare il componente di Tascabile): `active`,
  `iconFile`, `enableTopDrawer` e `currentTab` in `ui/librimela.lua`, `attach`, `setTab`, `tokens`
  e `update` in `ui/app.lua`, `menu` in `ui/sheet.lua`.
- **Cache delle copertine (08/12/2026):** limite di 60 MB, **mai togliendo le copertine delle serie
  in Libreria**. Dalla 0.32.0 `Covers:trim` (`Context:trim_covers`) gira una volta per sessione di
  KOReader, due minuti dopo il primo FileManager (`main.lua`), e alla fine di un giro di «Ultimi
  aggiornamenti»; il limite non è rigido (KNOWN_LIMITATIONS).
- **Finestre di KOReader sostituite (0.19.0).** PathChooser, TextViewer e QRMessage diventano pagine
  o finestre di Tascabile (`screens/files.lua`, `screens/textpage.lua`, `Sheet.qr`), con l'aspetto
  dello stile in uso. Restano di KOReader solo i messaggi del lettore e l'errore di
  apertura (fuori dalla finestra di Tascabile; LibriMela li ridisegna) e i campi di testo
  (`InputDialog`, ridisegnato da LibriMela).
- **0.50.2 (26/12/2026):** pagine bianche leggendo mentre scarica (segnalata dall'utente su One
  Piece da Atsumaru). Dal registro del Colorsoft: `read error: No such file or directory`, poi
  `cannot decode image on page, leaving it blank`, dal secondo in cui il worker rinominava il CBZ
  finito sopra l'anteprima aperta; i CBZ copiati dal Kindle sono interi. Sulla memoria utente del
  Kindle un file sostituito mentre è aperto non si legge più; su Linux sì, per questo l'emulatore
  non lo mostrava. Ora il worker lascia `.part` accanto all'anteprima, `Queue:_place` lo mette al
  suo posto nel processo del lettore e `Tascabile:open_finished` riapre il documento alla stessa
  pagina (nello scorrimento continuo, nello stesso punto); un'anteprima annullata e aperta resta
  fino alla chiusura (`promoted_cache`). `KINDLEFS=1` (`scripts/kindlefs.c`) rifà quella memoria.
  Emulatore Colorsoft, copia del Kindle, pagine vere del capitolo: prima 7 immagini non lette, dopo
  0; provati anche scorrimento continuo e annullamento. Non provato sul Kindle vero.
  E-3 (26/12/2026, copia del Kindle nell'emulatore): 0.50.1 → 0.50.2 dal menu Aggiornamenti, 165
  file di libreria, capitoli e libri identici, 0 errori; poi la stessa lettura di One Piece con la
  versione scaricata e LibriMela 4.19.1: 0 immagini non lette.
- **0.51.0 (26/12/2026):** capitoli di Atsumaru solo in AVIF (scelta dell'utente: avviso chiaro e
  pulsante verso un'altra fonte). `Atsu:pages` prova le altre versioni dello stesso capitolo, poi dà
  un errore «unreadable»; `Bridge.read_failed` propone lo stesso numero nelle fonti collegate
  (`Library:same_chapter_elsewhere`) o dice dove cercarlo. Scartati: un decodificatore AVIF nel
  plugin (un binario per ogni modello da compilare e aggiornare) e la conversione nel gateway.
  Revisione: cinque osservazioni, tre corrette (suggerimento, fonte non disponibile, errore su una
  versione). Restano: senza rete non si propone la copia già scaricata da un'altra fonte; dopo il
  pulsante «successivo» segue la lista della nuova fonte. Emulatore Colorsoft, copia del Kindle,
  risposte finte: messaggio, pulsante, lettura da MangaWorld con 0 immagini non lette. Non provato
  sul Kindle vero.
  E-3 (26/12/2026, copia del Kindle nell'emulatore): 0.50.2 → 0.51.0 dal menu Aggiornamenti con
  LibriMela 4.19.1, 165 file di libreria, capitoli e libri identici, riavvio con 0 errori.
