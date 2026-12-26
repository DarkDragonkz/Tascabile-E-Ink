# Limiti noti

Cosa resta aperto, e perché. Le prove sul Kindle fatte dall'utente e il loro esito sono in
[CHECKPOINT.md](CHECKPOINT.md), tabella «Prove sul Kindle».

## Da guardare nelle prove sul Kindle

Le prove dello sviluppo si fanno nell'emulatore di KOReader (WSL) e con i test automatici: queste
voci si vedono solo sul dispositivo.

| # | Verifica | Su quale dispositivo | Cosa guardare |
|---|---|---|---|
| K1 | Aggiornamento dall'app (OTA) alla release più recente e riavvio automatico di KOReader | Colorsoft | La release si scarica, lo sha256 torna, KOReader si riavvia e Tascabile riparte |
| K2 | HTTPS con la verifica dei certificati (senza bundle nessuna richiesta parte) | Colorsoft e Paperwhite | Le fonti si aprono; «Verifica il Network Gateway» e «Controlla aggiornamenti» riescono. Se compare «Certificati di sistema non trovati», la build di KOReader non ha `data/ca-bundle.crt`: annotare la versione di KOReader |
| K3 | Download dalle fonti reali (MangaWorld, WeebCentral, BatCave e Read Comics Online tramite gateway) | Colorsoft | Un capitolo per fonte, tempi e memoria |
| K4 | Wi-Fi che cade e riposo/risveglio durante un download | Colorsoft | La coda aspetta («In attesa della rete»), al risveglio riparte, nessun capitolo «non riuscito» |
| K5 | Fonte irraggiungibile con il Wi-Fi acceso | Colorsoft | Gli altri capitoli continuano; la riga «X non risponde: riprova tra N minuti» |
| K6 | Network Gateway vero: pagine e immagini di BatCave e Read Comics Online | Colorsoft | Copertine e tavole dal gateway, token mai nei registri |
| K7 | Lettore: destra-sinistra, doppie pagine divise, zoom e ritaglio, webtoon in scorrimento continuo, ripresa della pagina, capitolo successivo, fine capitolo, uscita; gesture e tasti pagina | Colorsoft | Come nell'emulatore |
| K8 | Resa di palette, colore di richiamo, icone SVG e simboli (✓ ● ◐ ☐ ☑), notte e refresh sul Kaleido; ghosting | Colorsoft | Leggibilità del grigio e dell'arancione |
| K9 | Paperwhite fisico in bianco e nero (misure in [TEST.md](../TEST.md), «Dispositivi») | Paperwhite | Esplora, scheda, Download e lettore di Tascabile; Home e Libreria di LibriMela (Tascabile non ha più Libreria propria dalla 0.40.0) |
| K10 | Integrazione con LibriMela: Riprendi, Libreria (anche in orizzontale: Segnalazione 14, corretta in LibriMela 4.10.10), menu di una serie con «Segna tutto come letto» ed «Elimina capitoli scaricati», filtro «File locali», ordine «Aggiornati», Cerca e Altro in orizzontale (Segnalazione 13), Altro › Aggiornamenti, ritorno dalla lettura da Alfa (T-07/INV-061), una sola «Esplora» nella barra delle schede (INV-060, mai riprodotta) | Colorsoft | Nessuna schermata tagliata, nessuna voce doppia |
| K11 | Tastiera a schermo nei campi (ricerca, «Vai al numero», token) | Colorsoft | Il campo del token resta mascherato |
| K12 | Tempi (apertura di scheda e capitolo; salvataggio della libreria sulla memoria del Kindle), memoria di KOReader con la coda attiva e con la Libreria di LibriMela aperta, batteria in un download lungo, costo del controllo DNS con le fonti reali | Entrambi | Misure del modello sul PC: `luajit tests/bench.lua` (non sono tempi del Kindle) |
| K13 | Backup e ripristino della Libreria con capitoli letti online | Colorsoft | Il backup riesce con i percorsi relativi del Kindle; il ripristino ritrova i file |
| K14 | AniList: accesso con `anilist.txt`, capitolo inviato a fine lettura, domanda quando AniList torna indietro, importazione della lista, capsule delle fonti e «Gestisci fonti» | Colorsoft e Paperwhite | Nessun token nei registri; la riga delle fonti non spinge i capitoli fuori dalla prima pagina |
| K15 | Atsumaru (al posto di MangaDot): scheda di una serie lunga (One Piece: lista capitoli di 282 KB in JSON), un capitolo scaricato, ricerca globale con cinque fonti, importazione da AniList; una serie MangaDot collegata ad Atsumaru da «Gestisci fonti» (0.39.2; lo spostamento all'apertura è stato tolto nella 0.39.0) | Colorsoft e Paperwhite | Tempo e memoria all'apertura della scheda; copertine WebP; serie collegata che riprende con letture e capitolo in corso; CBZ MangaDot ancora leggibili da Download |

**Prove dell'utente, 13/12/2026:** Tascabile 0.36.1 con LibriMela 4.10.22, su Kindle Colorsoft.
Tutti i punti «Da provare sul Kindle» dalla 0.31.0 alla 0.36.1: nessun problema rilevato
dall'utente. Le voci K1-K15 per il Colorsoft, anche quelle marcate «Colorsoft e Paperwhite» o
«Entrambi», valgono come provate sul Colorsoft. La parte Paperwhite (K2, K9, K12, K14, K15) resta
un limite noto: l'utente non ha un Paperwhite e si prova solo nell'emulatore. Le due segnalazioni
arrivate dopo (titoli 18+ e copertine di Atsumaru) sono corrette nella 0.36.2 e nella 0.36.3.

## Limiti di funzionamento

- **Accesso ad AniList:** solo con il file `anilist.txt`, che richiede un client AniList
  creato dall'utente. L'accesso con il codice QR è stato tolto nella 0.37.5: chiedeva al
  Network Gateway rotte che nessun gateway aveva.
- **AniList:** solo manga (non romanzi, non comics); una serie entra nella lista di AniList al
  primo capitolo letto, non al collegamento. Il token dura un anno e non si rinnova da solo.

- **Download dalle fonti reali non provati nello sviluppo dalla 0.13.** È una scelta del progetto:
  le prove usano il gateway di prova e le fixture locali.
- **Cache delle copertine: limite non rigido.** Dalla 0.32.0 la cache sta entro 60 MB, ma il
  controllo gira solo in momenti tranquilli: una volta per sessione di KOReader, due minuti dopo il
  primo FileManager, e alla fine di un giro di «Ultimi aggiornamenti». Fra un controllo e l'altro
  può superare il limite. Le copertine delle serie in Libreria e in «Continua a leggere» non si
  tolgono mai, quindi con una Libreria molto grande la cache può restare sopra i 60 MB.
- **Read Comics Online solo tramite Network Gateway.** Senza gateway la fonte chiede una verifica
  Cloudflare a ogni pagina, che Tascabile non aggira.
- **Serie locali legate al percorso.** La chiave di una serie importata da una cartella contiene il
  percorso. Se la cartella si sposta, la serie va ricontrollata (pulsante «Ricontrolla»): numeri e
  progressi tornano.
- **Nomi dei CBZ già scaricati.** Contengono l'etichetta della fonte («Issue 005»). Dalla 0.26.0 il
  titolo nel ComicInfo dei nuovi download è in italiano; i file vecchi restano come sono.
- **Ripristino dopo un aggiornamento interrotto.** L'aggiornamento cambia cartella con due
  rinomine consecutive. Se KOReader si spegne proprio tra le due resta solo
  `tascabile.koplugin.old`: KOReader carica soltanto le cartelle che finiscono in `.koplugin`,
  quindi Tascabile non parte e nessun suo codice può ripararsi. Rimedio per l'utente: chiudere
  KOReader e rinominare la copia in `tascabile.koplugin`. Sul FAT del Kindle non esiste uno scambio
  atomico di cartelle. Se invece si spegne dopo il cambio, mentre cancella la copia vecchia, la
  pulizia avviene da sola all'avvio successivo (dalla 0.27.0).
- **Updater fino alla v0.11.1** accetta solo tag `vX.Y.Z`: da quelle versioni si arriva alle stabili,
  mai alle `-alpha`.
- **Campo del token** come `InputDialog` di KOReader anche dentro LibriMela: l'API di LibriMela non
  ha campi password.
- **Leggere mentre scarica** (0.49.0): il lettore di KOReader apre documenti completi, quindi quando si
  arriva a una pagina che mancava il documento si ricarica (un refresh). Sfogliando più veloce della
  rete si aspetta. Con poco spazio libero si aspetta il capitolo intero (ADR-003).
- **Navigazione per vignette**: solo lo zoom di KOReader (*Panel zoom*) o plugin di terzi.
- **MyAnimeList, ComicVine, sincronizzazione tra dispositivi**: non previsti. **AniList** c'è dalla
  0.29.0, solo per i manga (vedi sopra).
- **Interfaccia solo in italiano.**
- **Comportamenti di LibriMela e KOReader che sembrano difetti** (non lo sono): la griglia di
  LibriMela è ordinata per lettura recente e si riordina dopo una lettura, quindi «Riprendi» sulla
  stessa cella può aprire un'altra serie (FIN-001); le statistiche di KOReader non contano la prima
  pagina finché non si gira e scartano le pagine sotto i 5 s, quindi «0 min oggi» nella Home di
  LibriMela può essere corretto.

## Limiti di sicurezza

Elenco e motivazioni in `SECURITY.md`, sezione «Limiti noti» (hash senza firma, nome host legato al
LuaSec di KOReader, nessuna richiesta HTTPS senza bundle, DNS rebinding, intestazioni delle
copertine, percorsi confrontati come testo, token in chiaro).

## Limiti delle prove

- I test dell'interfaccia usano stub di KOReader: provano struttura e testi, non aspetto, font o
  tempi reali. Come KOReader, gli stub misurano un FrameContainer dal contenuto (ignorano
  `width`/`height`). Il colore dipinto si prova con `S.render_painted` (0.40.3): un buffer finto
  registra ogni `colorblitFromRGB32` con posizione, misura e colore; non è un confronto di pixel,
  che si fa nell'emulatore. Lo stub risponde «schermo a colori»; con `S.COLOR = false` risponde «bianco e nero»
  (usato dai test del riconoscimento del bianco e nero).
- Su Windows con `lupa` alcuni test di `test_storage` e `test_downloads` falliscono (rinomine e
  percorsi). In CI (Linux, LuaJIT) e in WSL passano tutti.
- Paperwhite in bianco e nero è simulato con «Colori: bianco e nero» di Tascabile alla
  risoluzione del Paperwhite: l'emulatore disegna sempre a colori.
- Mai provati nell'emulatore, solo con i test automatici o nel codice: «Raccolte…» dal menu di
  LibriMela e la riga «… · Riprova» dopo un errore della fonte.
- **Atsumaru, capitoli solo in AVIF:** KOReader non legge AVIF (la proposta koreader-base 2383 è
  chiusa senza essere accettata, la richiesta koreader 10973 è aperta) e di questi il sito non ha la
  copia WebP: 404 in tutti i capitoli AVIF provati il 26/12/2026. Su 16 serie controllate, 8 hanno
  l'ultimo capitolo in AVIF. Dalla 0.51.0 Tascabile cerca un'altra versione, poi propone le fonti
  collegate; se nessuna ha il capitolo resta il messaggio. La lista salvata di una fonte collegata
  si aggiorna solo aprendo quella fonte.
