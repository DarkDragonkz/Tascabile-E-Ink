# Changelog

Formato: [Keep a Changelog](https://keepachangelog.com/it/1.1.0/), versionamento semantico.

## [0.51.0] — 2026-12-26
Capitoli di Atsumaru che KOReader non legge.

### Aggiunto

- **«Leggi da un'altra fonte»**: su Atsumaru molti capitoli recenti sono solo in AVIF, un formato di immagini che KOReader non legge. Ora un messaggio lo dice, e se una fonte collegata ha lo stesso capitolo un pulsante lo apre da lì, per esempio «Leggi da MangaWorld · IT».
- Se su Atsumaru un altro gruppo ha pubblicato lo stesso capitolo in un formato leggibile, Tascabile usa quello da solo.

## [0.50.2] — 2026-12-26
Pagine bianche leggendo un capitolo appena aperto.

### Corretto

- **Pagine bianche sul Kindle**: aprendo un capitolo mentre si scaricava, le pagine diventavano bianche appena il download finiva. Ora il capitolo completo si riapre da solo, nello stesso punto.
- Annullando un download mentre leggi quel capitolo, le pagine già arrivate restano leggibili finché chiudi il libro. Lo stesso se KOReader si riavvia su un capitolo a metà.
- Mettendo in pausa i download nell'istante in cui finisce il capitolo che stai leggendo, il capitolo non si perde più.

## [0.50.1] — 2026-12-24
Correzioni dopo una rilettura di tutto il codice.

### Corretto

- **Cambiare fonte mentre la scheda si aggiorna** non mette più i capitoli di una fonte nell'elenco dell'altra.
- **Backup**: riesce anche dopo aver segnato non letto un capitolo finito.
- **AniList**: un capitolo segnato per sbaglio senza rete, e poi tolto, non parte più quando la rete torna. Se lo si toglie mentre l'invio è in corso, Tascabile chiede che cosa fare.
- **Prologhi, extra e capitoli speciali** non prendono più il posto del capitolo con lo stesso numero: restano dove li mette il sito.
- **Novità**: dopo una lettura il controllo non resta «in corso» per sempre, non ne partono due insieme, e la data dell'ultimo controllo cambia solo se almeno una serie è stata controllata.
- Un altro libro aperto dal capitolo, una volta chiuso, non riporta più alla scheda del manga.
- Se la fonte toglie o rinomina il capitolo che stai leggendo, il successivo si trova lo stesso e il file scaricato conta ancora.
- Annullata la lettura di un capitolo in coda, senza rete il download aspetta invece di fallire; «Riprova» e poi «Annulla» lo ferma davvero.
- Leggere online mentre Tascabile si aggiorna: lo dice, invece di aspettare senza fine.
- Le copertine non arrivate dal gateway per un errore passeggero si riprovano.
- Scollegata la fonte che si sta guardando, la scheda torna all'opera.
- «Vai al capitolo» cerca prima le parole scritte, poi il numero.
- Importando una cartella, i file nascosti non diventano capitoli; dopo aver rinominato un file, «Ricontrolla la cartella» non lascia un errore.
- L'anteprima di una fonte riparte dopo una lettura; i filtri di una ricerca non cambiano più quelli del catalogo; due importazioni da AniList non partono insieme.

### Più veloce

- Eliminare, importare o segnare molti capitoli: conteggi e salvataggio una volta sola, invece che a ogni capitolo.
- Con il Wi-Fi collegato ma senza Internet, la prova della connessione non si ripete a ogni schermata.

## [0.50.0] — 2026-12-24
Schermate più pronte: prima si vede la pagina, poi si salva.

- Uscendo da Tascabile, aprendo un capitolo e passando al successivo, la schermata compare prima: Libreria e progressi si salvano subito dopo, una volta sola. Quando si chiude il libro, si mette il Kindle in pausa o si esce da KOReader si salva subito, come prima.
- Copertine di Esplora e delle serie: dopo la prima volta restano pronte alla misura giusta, senza decodificarle di nuovo a ogni apertura. Occupano al massimo 30 MB.
- Elenchi, schede e capitoli dei siti si scaricano compressi, quando il sito lo permette: meno dati da aspettare. Le immagini restano quelle del sito.
- Le copertine mancanti dello stesso sito si scaricano a gruppi, senza ricollegarsi ogni volta, e LibriMela si ridisegna al massimo una volta ogni due secondi mentre arrivano. Un sito lento non trattiene quelle della schermata dopo.
- Meno letture dalla memoria del Kindle alla chiusura dei download e in Download: gli elenchi dei capitoli si aprono solo per le serie cambiate.
- Quando il Wi-Fi cambia stato, la schermata si ridisegna solo se c'è qualcosa di diverso da mostrare.

### Corretto

- KOReader chiuso di colpo durante le prime pagine di un capitolo online: alla ripartenza Cronologia e Statistiche trovano ancora il file.
- Dopo quella ripartenza, «Annulla» toglie davvero il capitolo invece di lasciarlo tra i download.
- Se il sito aggiunge pagine mentre il capitolo si scarica, si continua a leggere fino in fondo.
- Un capitolo conservato nei download mentre lo si legge non lascia più una seconda copia, anche se KOReader si chiude di colpo.
- Le copertine che un sito non ha più non lasciano file inutili sul Kindle; quelli già presenti si tolgono da soli.
- **MangaWorld**: due pulsanti per la stessa pagina non fanno più credere che ne manchi una.

## [0.49.5] — 2026-12-24

### Corretto

- **MangaWorld**: un capitolo completo con le pagine numerate in modo insolito (che parte da 5, o che
  salta un numero) non viene più rifiutato.
- **MangaWorld**: se la pagina del capitolo arriva interrotta, si richiede. Prima un capitolo
  incompleto poteva risultare scaricato.
- **Capitolo toccato dopo una caduta della rete**: parte subito, anche se era rimasto in attesa.
- Se un'immagine arriva sempre incompleta dal sito, il messaggio lo dice invece di dare la colpa al Wi-Fi.
- Se un invio ad AniList non riesce, il titolo della serie non finisce più nel registro di KOReader.

## [0.49.4] — 2026-12-24

### Corretto

- **Pagine tagliate a metà**: se la connessione cade mentre arriva un'immagine, la pagina si richiede.
  Prima, con i siti che non dichiarano la lunghezza, poteva restare tagliata in un capitolo che
  risultava scaricato.
- **Capitolo toccato mentre se ne scaricano altri**: parte subito, senza aspettare la fine di quello
  in corso, che riprende dopo con le pagine già arrivate.
- **MangaWorld**: un capitolo che il sito dà senza qualche pagina non risulta più scaricato, e un
  messaggio lo dice.
- **MangaWorld**: compaiono anche le copertine oltre 2 MB, con la miniatura del sito.
- **MangaWorld**: i titoli alternativi con una virgola restano interi, e gli stati hanno le stesse
  parole delle altre fonti («Conclusa», «Interrotta»).
- Chiudendo un capitolo su una pagina ancora in arrivo, KOReader non lo segna più al 100%.
- Se il Kindle va in pausa tra una pagina e l'altra di un download, al risveglio si apre una
  connessione nuova invece di aspettare quella vecchia.

## [0.49.3] — 2026-12-24

### Migliorato

- **Download più veloci**: le pagine di un capitolo arrivano sulla stessa connessione, invece di
  aprirne una nuova per ognuna. Con le fonti lette direttamente; tramite il Network Gateway non
  cambia nulla. Se il sito chiude la connessione, si continua come prima.
- **Capitolo da scaricare**: si apre fino a 0,7 secondi prima, appena arrivano le prime pagine.
- **Esplora e schede delle serie** si aprono con meno lavoro: la schermata si costruisce una volta
  sola, copertine comprese. L'aspetto non cambia.
- Senza LibriMela, la prima pagina di un capitolo si disegna una volta sola.

## [0.49.2] — 2026-12-23

### Corretto

- **Ultima pagina ancora in arrivo**: il capitolo si ricaricava di continuo finché la pagina non
  c'era, anche senza rete. Ora aspetta e si ricarica una volta sola.
- **Un altro capitolo aperto** mentre il precedente, lasciato a metà, si sta ancora scaricando:
  parte subito. Le pagine del primo restano e il download riprende dopo.
- **«Prepara il capitolo successivo» spento** ferma anche il capitolo in preparazione. Se nel
  frattempo manca la rete, non ci prova.
- **«Annulla»** su un capitolo che si stava preparando da solo non lo lascia più tra i download.
- Chiudendo su una pagina in arrivo, KOReader ricorda l'ultima pagina arrivata davvero.
- Leggere mentre scarica resiste meglio agli errori di scrittura, e un capitolo incompleto non può
  risultare scaricato.

## [0.49.1] — 2026-12-23

### Corretto

- **KOReader che riparte dentro un capitolo online** (l'ultimo file aperto, dopo una chiusura
  improvvisa): il pannello di LibriMela mostra subito serie, capitolo e copertina. Prima c'era il
  codice del file finché non si passava dalla Home.

## [0.49.0] — 2026-12-23

Dall'intervista sull'interfaccia: i capitoli online si aprono subito.

### Aggiunto

- **Leggere mentre scarica**: un capitolo online si apre appena ci sono le prime tre pagine (o la
  pagina dove eri rimasto) e le altre arrivano mentre leggi. Il documento si ricarica solo quando
  arrivi a una pagina che mancava. Se corri più della rete, «Pagina in arrivo» dice a che punto è
  e il capitolo prosegue da solo; «Torna indietro» riporta all'ultima pagina pronta.
  - Finché non è completo il capitolo non risulta né scaricato né letto, e ad AniList non va niente.
  - Senza rete il download aspetta e riprende da solo. Se esci a metà finisce per conto suo; se
    KOReader si chiude, riparte dalle pagine già scaricate.
  - Con poco spazio libero si aspetta il capitolo intero, come prima.
- **Il capitolo successivo si prepara da solo** mentre leggi, quando quello aperto è completo: uno
  solo, nella cache della lettura online, dopo tutti i download chiesti da te. Mai con la coda in
  pausa, e solo con il Wi-Fi già acceso (non lo accende). Se non riesce non dice niente. Si spegne in
  Impostazioni › Download e archiviazione › «Prepara il capitolo successivo».

## [0.48.0] — 2026-12-22

Dall'intervista sull'interfaccia (con LibriMela 4.17.0), sui modelli approvati.

### Cambiato

- **Capitoli in righe da giornale** (al posto dei riquadri della 0.45): numero grande, titolo,
  data e lo **stato a parole** a destra (SCARICATO, ONLINE, IN CODA, ERRORE, NUOVO,
  «IN LETTURA · 34%»). «⋯» apre le azioni del capitolo, come il tocco lungo. Sopra l'elenco il
  riepilogo dei download («9 scaricati · 3 in coda · 1 errore ›») e «Vai al n. …»; il tocco su
  «CAPITOLI ⌄» sceglie ordine e filtro.
- **La lista si apre al capitolo in lettura**; dalle altre pagine si va avanti e indietro.
- **Parte alta da rivista** nella pagina d'apertura: copertina più grande, titolo accanto,
  autore · stato · genere, tre numeri (capitoli, letto, nuovi), «Continua» e tre righe di
  trama. In alto da dove si è arrivati e la fonte: un tocco sul nome della fonte apre le fonti
  collegate e il Tracking. Nelle altre pagine c'è solo il titolo, con più righe.
- **Copertina = serie** (con LibriMela 4.17.0): nella Home, nella Libreria e in Cerca il tocco sulla
  copertina apre la scheda della serie; titolo, riga e «Riprendi» aprono il capitolo.
- **«⋯» accanto a ogni titolo** nei cataloghi, nelle pagine delle fonti, nella ricerca e in «Sul
  dispositivo»: apre le stesse azioni del tocco lungo.
- **Le pagine si girano col dito ovunque**, anche in AniList e Tracking; la barra lo ricorda
  («Pagina 1 di 8 · scorri col dito»). Le frecce restano.
- **Attese di rete**: cataloghi, serie, ricerca, Novità e capitoli online dicono che cosa si carica
  e quanto manca («MangaWorld · pagina 2», «Cerco · 2 di 5 fonti», una barra per le pagine del
  capitolo) o da quanto si aspetta, e hanno sempre **«Annulla»**. Quello già arrivato resta.
- **Arancio più carico** sullo schermo a colori, verso il mattone, con quadratini e barre più
  grandi. In bianco e nero non cambia niente.
- **Nomi degli stati** uguali nei due plugin e in AniList: «Completata» e «Abbandonata» (prima
  «Finito» e «Abbandonato»); «In pausa» resta uno stato a parte. I valori salvati non cambiano.

## [0.47.0] — 2026-12-18

Dall'intervista sull'interfaccia (con LibriMela 4.16.0) e dalla revisione del codice della 0.46.1.

### Cambiato

- **Testata più bassa** dentro LibriMela 4.16: le pagine di Tascabile con il titolo grande
  (Esplora, scheda della serie, Impostazioni, Download, pagina della fonte) usano la testata
  bassa di LibriMela, con i pulsanti tondi più piccoli e il nome accanto. Con un LibriMela più
  vecchio resta tutto come prima.

### Aggiunto

- **Altre impostazioni:** in fondo a Impostazioni Tascabile, dentro LibriMela 4.16,
  «Altre impostazioni: LibriMela › · KOReader ›» porta alle altre due impostazioni.

### Corretto

- **Aggiornamento:** se un file di Tascabile non si carica, l'aggiornamento si ferma prima del
  download e lo scrive nel registro.
- **Pagina della fonte:** «Riprova» dopo un errore si comporta come all'apertura della pagina.

## [0.46.1] — 2026-12-17

Dalla revisione del codice della 0.46.0.

### Corretto

- **«Riavvia» dopo un aggiornamento:** prima di sostituire la cartella Tascabile carica tutti i
  suoi moduli, come LibriMela. Il codice di chiusura che gira prima del riavvio (libro aperto,
  file manager) usa così la versione di partenza e non file della nuova. Se Tascabile non riesce
  a leggere i propri file, l'aggiornamento si ferma prima del download.
- **«Annulla» dopo «Segna tutto come letto»:** i capitoli segnati come nuovi negli 8 secondi
  dell'avviso (controllo di Novità in corso) restano nuovi.
- **Due «Segna tutto» di fila:** «Annulla» del secondo invia subito ad AniList il primo, se
  non era ancora partito (prima aspettava la prossima occasione).
- **Pagina della fonte offline:** il tocco su «Riprova» del primo catalogo chiede di accendere
  il Wi-Fi; l'apertura della pagina resta senza domanda.
- **«Riprova» su un capitolo online di una serie tolta nel frattempo:** dice che il file non è
  più sul dispositivo (prima non succedeva niente).

### Test

- AniList riceve quando l'avviso con «Annulla» si chiude da solo; «Annulla» toglie il
  collegamento nato con quella lettura; trattenere dalla fonte secondaria trattiene l'opera;
  `minor_api` confronta la MINOR; rinominare una raccolta avvisa LibriMela.

## [0.46.0] — 2026-12-17

Dall'analisi dell'interfaccia della 0.45.1 e dalla revisione del codice della 0.45.1.

### Aggiunto

- **Capitolo online che non si apre (A-2):** al posto del messaggio un foglio con «Riprova» e
  «Scheda della serie», come per un file che non si apre.
- **Wi-Fi spento (A-3):** se alla domanda di KOReader sul Wi-Fi si risponde «No», l'attesa
  «Avvio del download…» si chiude e un avviso dice che senza rete il capitolo non si scarica
  (con «Riprova»). Con il Wi-Fi che si accende da solo l'attesa dice «In attesa della rete…».
- **AniList aprendo un capitolo da fuori (A-7):** anche aprendo un capitolo dalla Home di
  LibriMela Tascabile legge AniList (stesso limite di frequenza di prima), in sola lettura:
  da lì non invia niente di nuovo.
- **«Annulla» dopo le azioni in blocco (A-8):** «Segna tutto come letto/non letto», «Segna letti
  fino a qui», «Letti»/«Non letti» sulla selezione e le stesse azioni dalla Libreria di
  LibriMela restano immediate (nessuna conferma, S-03) e poi mostrano per 8 secondi un avviso
  con «Annulla», che rimette letture, avanzamento, novità e ultimo capitolo come prima. Finché
  l'avviso è aperto l'invio ad AniList di quella serie resta in coda: con «Annulla» AniList non
  riceve niente; chiuso l'avviso, l'invio parte come sempre. Se KOReader si chiude in quegli
  8 secondi la modifica resta e viene inviata al prossimo avvio.
- **Barra della selezione (A-9):** i nomi sotto i pulsanti (Scarica, Elimina, Letti, Non
  letti, Fine) e il nuovo «Non letti».
- **Legenda della scheda (A-10, B-7):** dice anche «tocco lungo: scarica, segna…» e le icone
  d'angolo presenti nella serie (errore, in coda, in pausa, in cache, solo online,
  scaricato), sempre su una riga: nessuna fila di riquadri in meno. Dalla 0.45.0 un singolo
  capitolo si scarica con il **tocco lungo** sul suo riquadro (o con «Scarica…» in alto),
  non più con un tocco su ⬇.
- **Volume del capitolo:** di nuovo visibile, nel titolo del foglio del tocco lungo
  («Capitolo 1200 · Vol. 98 · 30/11/2026»).
- **Pagina di una fonte piena come Esplora (G-1):** «Le tue serie qui» in copertina, i
  cataloghi come capsule, poi il primo catalogo («Ultimi capitoli») in una fila di copertine
  grandi come quelle delle tue serie, con «Tutti ›». Offline la pagina non chiede il Wi-Fi: il primo catalogo dice perché manca.
- **Novità:** «Segna tutte come viste» (con «Annulla») e l'ora dell'ultimo controllo
  («Ultimo controllo: oggi alle 14:32»).
- **Tocco lungo su una copertina** nei cataloghi e nei risultati di ricerca: «Aggiungi alla
  Libreria come…» con gli stati di lettura, senza aprire la scheda.
- **Per LibriMela 4.15 (Content API MINOR 5):** ogni voce della Libreria ha `collections`, la
  lista ordinata dei nomi delle raccolte di Tascabile (vuota se nessuna); LibriMela è avvisato
  (`changed()`) quando cambiano. Un LibriMela più vecchio (MINOR 4) ignora il campo.
- **Evento `TascabileOpenSeries`:** gestito dal plugin nel lettore (`Tascabile:onTascabileOpenSeries()`,
  anche come gesto «Tascabile: scheda della serie»): chiude il capitolo e apre la scheda della
  sua serie; fuori da un capitolo di Tascabile non fa niente. Nuovo metodo
  `ui.tascabile:current_chapter()` → `{ series, chapter = "Cap. 181", key, chapter_id }` oppure nil.
- **Esplora dentro LibriMela 4.15 (UI API MINOR 11, G-5):** la testata di LibriMela con
  `grow`, la riga nera sotto titolo, Download e Impostazioni insieme; con un LibriMela più
  vecchio o un errore, la testata di prima.

### Cambiato

- **Testata della scheda della serie (G-2):** dentro LibriMela come le altre sue pagine
  («‹» attaccato al titolo a 42); un titolo lungo scende fino a 30 e poi finisce con «…», mai
  fuori dallo schermo; l'altezza resta la stessa (anche in selezione). Fuori da LibriMela il
  titolo scende da 30 a 24, poi «…».
- **Etichette (G-3):** «TRAMA», «DETTAGLI» e «CATALOGHI» hanno il quadratino e la riga come le
  altre etichette di sezione.
- **Frecce delle pagine (G-4):** finiscono sul margine del contenuto, non sul bordo dello schermo.
- **Trama e dettagli (G-9):** se un dato lungo non entra nello spazio che resta, i dati brevi
  che seguono prendono il suo posto e lui va alla pagina dopo (prima pagina 1 restava con
  Autore e Stato e poi spazio vuoto).
- **Nomi degli stati** come LibriMela: «Finito», «In pausa», «Abbandonato».
- **Download:** il cestino in alto si chiama «Libera spazio»; i pulsanti della scheda di
  stato sono alti 44 (S-11).
- **Riavvio dopo un aggiornamento:** dove il dispositivo sa riavviarsi Tascabile manda
  l'evento «Restart» di KOReader, che chiude il libro aperto salvandone posizione e
  statistiche; il riavvio diretto resta come ripiego dopo 3 secondi.

### Corretto

- **Scheda della serie:** se una sua parte (numeri, riquadri, legenda, fila delle fonti) va in
  errore, solo quella parte ricade su una forma semplice; prima cadeva tutta la schermata.
  Ripieghi anche per i filtri del Catalogo, i numeri di Novità e le coppie di Trama e dettagli.
- **Righe doppie:** dentro LibriMela la scheda della serie non aggiunge una seconda riga nera
  sotto quella della testata; in Trama e dettagli l'etichetta «DETTAGLI» non ha più la sua
  riga sopra quella del riquadro.

## [0.45.1] — 2026-12-16

### Corretto

- **Scheda della serie:** niente più spazio bianco in alto. Il titolo sta nella riga di «‹» e
  «…» (prima quella riga restava vuota sopra un titolo a parte); sotto resta il filo nero.
  La prima pagina mostra una riga di capitoli in più.

## [0.45.0] — 2026-12-16

### Cambiato

- **Scheda della serie, nuovo aspetto:** titolo grande con un filo nero, sotto la copertina i
  numeri dei capitoli letti, nuovi e scaricati, il pulsante «Riprendi» e tre pulsanti a contorno
  (In Libreria, Scarica…, Trama e dettagli). I capitoli sono riquadri col numero: neri i nuovi,
  bordo arancione quelli iniziati, grigi i letti; una piccola legenda spiega i colori. Il tocco
  apre il capitolo, la pressione lunga le sue azioni (Scarica, Segna come letto…). Le righe di
  riquadri riempiono la pagina: molti più capitoli per pagina di prima.
- **Esplora:** le schede di MangaWorld, Atsumaru e WeebCentral mostrano il logo del sito. Il logo
  si scarica una volta dal sito della fonte e resta in memoria; finché non c'è (o senza rete)
  resta l'iniziale. BatCave e Read Comics Online non lo permettono: per loro l'iniziale.
- **Ricerca in tutte le fonti:** per ogni fonte una fila di copertine col numero dei risultati
  e «Mostra tutti ›»; su uno schermo basso resta l'elenco di prima.
- **Catalogo di una fonte:** in alto «Fonte · N titoli» e una capsula per filtro (il tocco
  sceglie il valore); nera quella in uso, e «Azzera» per toglierli tutti.
- **Novità:** in alto i capitoli nuovi e le serie in numeri grandi; su ogni riga «+3 nuovi».
- **Trama e dettagli:** etichette in maiuscoletto e valori con le grazie; i dati brevi
  (Autore e Disegni, Stato e Tipo…) stanno a due a due sulla stessa riga.
- **Download:** nella scheda in alto lo stato in piccolo, il capitolo con le grazie e la
  percentuale grande; «Gestisci coda» è un pulsante a contorno.
- **Fonti della serie:** la fonte principale ha un bollino nero «PRINCIPALE».

## [0.44.5] — 2026-12-16

### Corretto

- **Dentro LibriMela, pagine con «‹ titolo» e pulsanti:** torna il testo grigio accanto ai
  pulsanti. In Download si legge di nuovo «3 elementi», nella ricerca dentro una fonte il nome
  della fonte.
- **Esplora in orizzontale:** nelle schede strette delle fonti il nome ha tutta la riga (senza
  l'iniziale) e un nome lungo come «Read Comics Online» si stringe un po' invece di essere tagliato.
  Il numero dei capitoli nuovi va accanto alla riga sotto.
- **Fonti attraverso il Network Gateway:** quando «Inglese · via gateway» non ci sta, la scheda
  scrive solo «via gateway», intero.

## [0.44.4] — 2026-12-16

### Corretto

- **LibriMela › Altro › Aggiornamenti:** dopo aver installato un aggiornamento di Tascabile, finché
  KOReader non riparte la riga non propone più «Aggiorna» (che lo avrebbe scaricato di nuovo).
  Con LibriMela 4.14.7 dice «Riavvia» e riavvia KOReader.

## [0.44.3] — 2026-12-16

### Corretto

- **Esplora in orizzontale con 4 o 5 fonti:** le schede delle fonti non sono più così strette da
  ridurre il nome a «…» o a una lettera. Quando non c'è spazio, vanno su più righe.
- **Esplora senza fonti attive:** c'è di nuovo «Novità ›», per le serie che segui. Con
  pochissima altezza l'etichetta «Le tue serie qui» e il suo «Novità ›» restano.
- **Fonti attraverso il Network Gateway:** la scheda dice di nuovo «via gateway».
- **Esplora non diventa più una schermata d'errore** se una sua parte non si costruisce: restano
  i cataloghi, o almeno l'elenco delle fonti.
- **Copertine in Home e Libreria di LibriMela:** se Tascabile non era pronto al primo avvio, la
  cartella delle copertine viene dichiarata appena c'è, invece di mancare fino al riavvio.

## [0.44.2] — 2026-12-16

### Cambiato

- **Dentro LibriMela, le schermate di Tascabile come le sue:** le impostazioni, Aspetto,
  Download e archiviazione, Backup, AniList e Tracking hanno elenchi piatti (riga nera sopra,
  filo grigio tra le righe, etichette di sezione maiuscole con il quadratino arancione) al
  posto dei riquadri arrotondati. Le pagine con «‹ titolo» usano l'intestazione di LibriMela,
  con il titolo intero e i pulsanti tondi a destra.
- **Stesso margine di LibriMela:** la pagina della serie (capitoli, capsule, fonti), le griglie
  dei cataloghi, la pagina della fonte, Trama e dettagli, i download, le note e i pulsanti di
  Tracking partono dal margine della pagina di LibriMela, allineati al titolo. Fuori da
  LibriMela non cambia niente.

## [0.44.1] — 2026-12-15

### Corretto

- **Copertine dei manga nella Home e nella Libreria di LibriMela sul Kindle:** si vedeva solo
  il riquadro grigio con il titolo. Sul Kindle KOReader dà la cartella delle impostazioni come
  percorso relativo («./settings») e LibriMela usa solo copertine con un percorso completo
  dentro la cartella del fornitore. Ora Tascabile usa il percorso completo della sua cartella
  dati e la dichiara a LibriMela. Le copertine già scaricate si vedono subito, senza
  riscaricarle.

## [0.44.0] — 2026-12-15

### Cambiato

- **Esplora nuova:** le fonti in cima come schede: quella scelta è nera e il numero dice i
  capitoli nuovi che arrivano da lì. Sotto: la ricerca in tutte le fonti, «Le tue serie qui»
  con le copertine delle serie che segui in quella fonte (prima quelle con capitoli nuovi;
  «Novità ›» apre tutte le novità) e i cataloghi della fonte a riquadri con un'icona. Lo
  spazio sotto le schede va alle copertine e ai riquadri: niente bianco in fondo, sul
  Colorsoft e sul Paperwhite, dentro e fuori LibriMela. Toccare la scheda già scelta apre la
  pagina della fonte, con i suoi avvisi e la ricerca solo lì. La scelta «Cerca in» è andata:
  dalla pagina di una fonte si cerca solo in quella.

## [0.43.5] — 2026-12-15

### Corretto

- **Esplora dentro LibriMela:** la riga nera sotto «Esplora» non tocca più il nome «Download»:
  tra il titolo e i pulsanti c'è spazio. Vale per ogni intestazione grande con pulsanti.

## [0.43.4] — 2026-12-15

### Corretto

- **S-12 con LibriMela 4.11.1:** l'opzione `new_badge` di LibriMela arriva davvero alla
  didascalia. Nella 0.43.3 l'elenco registrato la scartava, e la scheda «Continua a leggere»
  mostrava «2 nuovi» tre volte (badge, barra e «Riprendi»); ora solo il badge di LibriMela.

## [0.43.3] — 2026-12-15

Correzioni dalla revisione di Tascabile 0.43.2 con LibriMela 4.10.37.

### Corretto

- **Copertine di Atsumaru:** compaiono nella Libreria e nella Home di LibriMela senza aprire le
  schede. Anche le serie salvate col poster originale (fino a 7,5 MB, oltre il limite) chiedono
  la copertina media dello stesso poster, con l'originale come ripiego se il sito non l'ha. Una
  copertina già scaricata si usa com'è. La Libreria non viene riscritta.
- **Copertine nella Libreria e nella Home di LibriMela:** quelle che mancano si scaricano quando
  LibriMela le mostra, e la schermata si aggiorna appena arrivano (mai per una fonte tolta).
- **S-12:** con capitoli nuovi la percentuale del capitolo resta visibile. Con LibriMela fino
  alla 4.10 le novità vanno in fondo alla didascalia («Cap. 182 · 5% · 1 nuovo»); con la 4.11.0
  restano in testa, perché lì LibriMela legge la percentuale dall'ultima parte; dalla 4.11.1
  LibriMela mostra da sé i capitoli nuovi e la didascalia non li ripete.
- **«Togli i non riusciti»:** l'avviso dice quando sono state tolte anche le pagine parziali.

### Cambiato

- **S-05:** dentro LibriMela il controllo automatico degli aggiornamenti di Tascabile segue
  l'interruttore di LibriMela (Altro › Aggiornamenti), da LibriMela 4.11.1. Con LibriMela più
  vecchio resta com'è.

## [0.43.2] — 2026-12-14

### Cambiato

- **S-13:** chiudendo un capitolo con la casetta di LibriMela (menu in alto, «Home», gesto) si
  arriva alla Home, senza la scheda della serie sopra. Gli altri modi di chiudere il capitolo,
  come «Torna a Esplora» a fine capitolo, riportano alla scheda come prima. Serve LibriMela
  4.10.36 o successiva; con una versione più vecchia o senza LibriMela non cambia niente.

## [0.43.1] — 2026-12-14

### Corretto

- **Copertine di Atsumaru:** la scheda di una serie ora chiama la copertina media «-w360.avif»
  e Tascabile ne chiedeva la versione WebP, che il sito non ha (404): la copertina mancava nella
  Libreria e nella Home di LibriMela. Si usa la media «-medium.webp» dello stesso poster
  (360×540). Le serie già aperte dopo il cambio del sito si leggono allo stesso modo, senza
  riaprirle una per una e senza riscrivere la Libreria.

## [0.43.0] — 2026-12-14

Il terzo e ultimo gruppo di scelte dell'utente sull'analisi dell'interfaccia: le ricerche non si
impilano più, le impostazioni aperte dall'Altro di LibriMela tornano all'Altro, niente riquadri
vuoti, l'attesa di un capitolo dice a che punto è e si annulla solo con un pulsante, aree di tocco
di almeno 44 e una pagina Download che ridisegna solo quello che cambia.

### Cambiato (scelte dell'utente sull'analisi dell'interfaccia, gruppo 3)

- **S-06 (parte di Tascabile):** una nuova ricerca dalla lente di una pagina di risultati prende
  il posto della precedente invece di impilarsi: dopo tre ricerche «indietro» torna dove si era
  partiti con un tocco. Vale per la ricerca in tutte le fonti e in una fonte sola; da un
  catalogo la ricerca si apre ancora sopra. Nella pagina di una fonte resta solo la lente in
  alto (tolta la riga «Cerca in …», che faceva la stessa cosa).
- **S-11 (parte di Tascabile):**
  - le impostazioni di Tascabile aperte dall'Altro di LibriMela tornano all'Altro, con la sua
    scheda accesa (prima tornavano a Esplora);
  - «Fonti» nelle impostazioni apre subito l'elenco delle fonti (prima una pagina con la sola
    riga «Gestione delle fonti»);
  - la pagina Download senza niente da mostrare è un riquadro solo: niente «Coda» vuota e niente
    «Sul dispositivo» vuoto; con la sola cache resta il collegamento alla cache;
  - nell'archivio «Elimina capitoli già letti» diventa «Libera spazio…», con lo spazio occupato:
    apre le tre scelte di sempre (già letti, tutti gli scaricati, cache);
  - l'attesa di un capitolo da leggere online dice a che punto è («Pagina 3 di 24», «In attesa
    della rete…») e si annulla solo con il pulsante «Annulla»: prima bastava un tocco qualsiasi
    sullo schermo;
  - le capsule della scheda di una serie («In Libreria», «Scarica…», le fonti, «Tutti»,
    «Recenti», «In lettura», «Vai al numero») e i pulsanti di «Gestisci fonti» sono alti almeno
    44, come le altre aree di tocco;
  - nella pagina Download un cambio in coda ridisegna solo la riga che cambia e la scheda di
    stato; si ricostruisce tutto solo quando la lista cambia. Anche dentro LibriMela la scheda
    di stato si aggiorna da sola senza ridisegnare lo schermo intero.
- **S-12 (parte di Tascabile):** le serie date alla Libreria di LibriMela dicono che la barra misura
  la serie (`progress_label`, Content API MINOR 3, LibriMela 4.10.37): nella scheda di Continua a
  leggere la percentuale della serie ha il suo nome e non si confonde con quella del numero nella
  didascalia («Numero 1 · 12%»).

### Corretto

- **S-07:** eliminare i download di una serie a fumetti chiede «Eliminare 2 numeri scaricati?» e
  conferma «2 numeri eliminati» (diceva ancora «capitoli»).

## [0.42.0] — 2026-12-14

Il secondo gruppo di scelte dell'utente sull'analisi dell'interfaccia: dentro LibriMela le
impostazioni che LibriMela già governa non si vedono più due volte, si conferma solo quando si
cancellano file, i fumetti dicono «Numero» dappertutto e «Aggiorna» di LibriMela installa senza un
secondo controllo.

### Cambiato (scelte dell'utente sull'analisi dell'interfaccia, gruppo 2)

- **S-05:** dentro LibriMela le Impostazioni Tascabile non mostrano più «Barra di stato nei
  capitoli», «Colori» (bianco e nero), «Refresh completo» e la pagina Aggiornamenti (è in Altro ›
  Aggiornamenti di LibriMela), e il menu del lettore non ha più «Inverti la direzione di
  lettura» (c'è nel pannello del lettore). I valori già salvati restano nel file ma dentro
  LibriMela non agiscono: colori, lampi e barra di stato sono quelli di LibriMela. Da soli, in
  Esplora ridotta, tutto resta com'era. Il controllo automatico degli aggiornamenti di
  Tascabile resta acceso come prima.
- **S-03:** conferme solo per cancellare file. «Scarica tutti», «Togli i non riusciti»,
  «Dimentica il file», «Scollega» di una fonte, il cambio di collegamento AniList, «Scollega da
  AniList», «Esci da AniList», «Elimina» di una raccolta e «Rimuovi indirizzo e token del
  Gateway» agiscono subito, con un avviso; se non riescono lo dicono, senza avviso di riuscita.
  «Togli dalla cache» di un capitolo ora chiede conferma, perché cancella il file.
- **S-07:** parole uniche. Nei fumetti «Numero» anche dove arrivava «Issue» dalla fonte: nella
  tendina e nella Cronologia di LibriMela (`describe`), nel foglio di fine capitolo («Numero
  finito», «Numero successivo: …»), in tutte le voci e gli avvisi della scheda di un fumetto
  («Scarica numeri», «Seleziona numeri…», «Mostra numeri», «1 numero in coda»…), nelle azioni
  della Libreria di LibriMela, nei messaggi del lettore e nel suo menu («Numero successivo»).
  Download, Novità e le operazioni su più serie, dove manga e fumetti si mescolano, restano
  «capitoli». A fine capitolo «Torna a Esplora» (prima
  «Torna a Tascabile»), e così l'impostazione «Torna a Esplora dopo la lettura». Più i testi di
  U-17: «Aggiunta alla Libreria», «Togli dalla Libreria» (senza puntini: è immediato), gli stati
  di una serie al singolare («Completata», «Abbandonata»), «Mostra tutti ›» anche nella ricerca
  compatta, «Novità» anche da sola (prima «Aggiornamenti»), e i messaggi citano la pagina giusta
  delle impostazioni («Impostazioni Tascabile» dentro LibriMela, «Altro» da sola).
- **S-09 (parte di Tascabile):** quando la riga «Tascabile» del centro aggiornamenti di LibriMela
  dice già «Aggiorna», il tocco apre subito la conferma di installazione con le novità salvate,
  senza un secondo controllo su GitHub (le URL della release sono fisse e lo SHA-256 si verifica al
  download come sempre). «Controlla» da LibriMela con niente di nuovo non apre più l'avviso «Hai già
  l'ultima versione» da chiudere: lo dice la riga. Da Tascabile l'avviso resta.

## [0.41.0] — 2026-12-14

Le prime scelte dell'utente sull'analisi dell'interfaccia (S-01, S-08, S-14…S-19): un fumetto
si riprende con un tocco dalla Home di LibriMela, un capitolo si scarica dalla sua riga, la scheda
della serie è più compatta. In più T-08 di LibriMela: un lampo solo chiudendo un capitolo.

### Cambiato (scelte dell'utente sull'analisi dell'interfaccia, 14/12/2026)
- **S-01:** nella Home («Continua a leggere») e nella Libreria di LibriMela, un tocco su una
  serie già aperta apre subito il capitolo da riprendere, come per un libro. Chiuso il
  capitolo si torna lì, non alla scheda. Una serie mai aperta, o già in pari, apre ancora la
  scheda, che resta nel tocco lungo («Apri la scheda della serie») e a fine capitolo.
- **S-08:** nella scheda della serie, un capitolo da scaricare ha il suo pulsante ⬇ a destra della
  riga: un tocco lo mette in coda. Prima servivano il tocco lungo o 4 tocchi.
- **S-14:** in Esplora, dentro LibriMela, i pulsanti ⬇ e ⚙ hanno il nome sotto: «Download» e
  «Impostazioni».
- **S-15:** «Scaricato» e «Importato» hanno la spunta, non la freccia di download, che sembrava
  un pulsante.
- **S-16:** le frecce di pagina stanno sempre a destra e sempre nello stesso posto; il numero
  della pagina è a sinistra.
- **S-17:** la scheda della serie non dice più «6 disponibili», che ripeteva «6 numeri».
- **S-18:** la scheda della serie è più compatta: copertina al 13% della larghezza (era 18%),
  titolo 24 (era 28), righe dei capitoli alte 46 (erano 56). Nel Colorsoft verticale stanno 5
  numeri per pagina invece di 4.
- **S-19:** le intestazioni delle pagine di Esplora restano come sono («‹» e titolo sulla stessa
  riga).

### Corretto
- «1 capitolo in coda» invece di «1 capitoli in coda».
- Se LibriMela ha la versione giusta ma non accetta Tascabile, Esplora e Altro dicono
  «LibriMela non ha accettato Tascabile: riavvia KOReader» (non più «Aggiorna LibriMela»), e
  l'errore va nel registro.
- Nei nomi delle raccolte un byte che non fa parte di un carattere UTF-8 valido conta come un
  carattere: il limite di 60 non si aggira più.
- Chiudendo un capitolo, la pagina della serie torna con un lampo solo invece di due: si apre
  mentre compare il FileManager, nello stesso disegno (T-08 di LibriMela).

### Interno
- Lo stile «Kindle» è scartato (scelta dell'utente del 14/12/2026): resta solo Mela
  (NEXT_TASKS §2).
- Tolti gli avanzi del segno offline nella griglia (`Grid.offline_label`, i campi offline di
  `Grid.from_entry`) e un commento rimasto senza funzione in `components.lua`.
- TEST.md conta 440 `T.test`; NEXT_TASKS §7 (AniList) segnato come fatto.
- Skill condivise con LibriMela aggiornate al 14/12/2026.
- `scripts/emu-iso.sh`: `librimela` riceve una cartella già estratta da Windows (niente `git`
  dentro WSL su `/mnt/d`); `KODEV` e `DISP` vanno passati e `~/koreader-dev` è rifiutato.
- AGENTS, CONTRIBUTING e TEST: la prova di aggiornamento è la E-3 sulla copia del Kindle; gli
  esempi dell'emulatore passano cartelle e display propri; le sessioni non scrivono mai sul Kindle
  (tolta la copia via MTP). K12 senza «apertura di Libreria», che non c'è più dalla 0.40.0.

## [0.40.4] — 2026-12-13

Ultima pulizia: due difetti minori, codice che non serviva più e documenti aggiornati.

### Corretto
- Con LibriMela acceso ma di una versione che non accetta Tascabile, Esplora e Altro dicono
  «Aggiorna LibriMela (serve la 4.x con UI API 1)» invece di «Per Libreria e Cronologia attiva
  LibriMela».
- Il nome di una raccolta può avere fino a 60 caratteri, contati come lettere e non come byte:
  50 lettere accentate passano. Un nome più lungo dà «nome troppo lungo (max 60 caratteri)»;
  «nome non valido» resta per il nome vuoto.

### Interno
- Tolti il segno «scaricato» delle copertine (`C.offline_badge`), che dalla 0.40.0 nessuna
  schermata mostrava, e i rami per un tema scuro o notturno proprio (`theme.dark`,
  `theme.night`, `light_ink`), che nessun tema imposta più. La notte resta l'inversione di
  KOReader, identica a prima.
- CHECKPOINT e KNOWN_LIMITATIONS aggiornati: un solo stile e un solo tema, pulizia delle
  copertine già attiva, prove del Paperwhite sulle schermate di oggi, `S.render_painted`.

## [0.40.3] — 2026-12-13

Correzioni della revisione della 0.40.2.

### Corretto
- Fogli e avvisi senza LibriMela: le righe di separazione non escono più di 2 pixel dal bordo
  destro della scheda, e «Annulla» ha l'altezza giusta.
- Il segno «scaricato» delle copertine ha la misura con cui si disegna (prima risultava 6 pixel
  più grande). Correzione del repository: la nota della Release diceva «sulle copertine dei
  cataloghi», ma dalla 0.40.0 nessuna schermata lo mostra; lo disegnava solo la griglia della
  Libreria di Tascabile.

### Interno
- Il test dei loghi controlla il widget disegnato (tinta e colore delle iniziali), non solo i
  colori calcolati; la rinomina verso un nome già usato ha il suo test.
- Gli stub dei test possono disegnare con un buffer (`S.render_painted`): `Tint` fa la sua
  strada vera e registra ogni tinta con colore e misura. 440 test.

## [0.40.2] — 2026-12-13

### Corretto
- In modalità notte i loghi delle fonti e di AniList sono di nuovo colorati, con le iniziali
  bianche. Nella 0.40.1 apparivano come quadratini bianchi senza lettere.

### Interno
- Il test dei loghi controlla anche la dimensione del quadratino colorato. 439 test.

## [0.40.1] — 2026-12-13

Correzioni della revisione della 0.40.0.

### Corretto
- In modalità notte i loghi scuri (AniList, BatCave, WeebCentral, ReadComicsOnline e il grigio
  delle fonti senza logo) si leggono di nuovo: le iniziali appaiono bianche sopra il colore del
  logo. Nella 0.40.0 apparivano nere su un quadratino scuro.
- Senza LibriMela, Novità si apre sopra Esplora con la freccia indietro. Nella 0.40.0 diventava
  la pagina di partenza e la X chiudeva Tascabile.
- Le raccolte di Tascabile si possono di nuovo rinominare ed eliminare, da Altro › Raccolte
  (dentro LibriMela: Impostazioni Tascabile). Eliminare una raccolta non toglie le serie dalla
  Libreria.
- Il numero di colonne dei cataloghi si sceglie di nuovo, in Altro › Aspetto. Prima si sceglieva
  nella Libreria di Tascabile, tolta nella 0.40.0.
- Testi: in Altro › Download il sottotitolo della coda non cita più la Libreria; in Aspetto non
  si dice più che in modalità notte i colori sono attenuati.

### Documenti
- README: il paragrafo su LibriMela dice cosa offre Tascabile da sola.

### Interno
- Nuovi test: contrasto dei loghi di giorno e di notte; Novità senza LibriMela; rinomina ed
  eliminazione delle raccolte; colonne dei cataloghi; «Continua a leggere» con una fonte non
  caricata (resta quella letta per ultima). 439 test.

## [0.40.0] — 2026-12-13

Gruppo 4 della pulizia: Tascabile si usa dentro LibriMela, con il solo stile Mela. Più i
ritocchi della revisione della 0.39.4.

### Cambiato
- Tascabile si usa dentro LibriMela 4, con il solo stile Mela (decisione dell'utente del
  13/12/2026). Sono state tolte la Home, la Libreria e la Cronologia di Tascabile: le serie, le
  letture e la cronologia si vedono nella Home, nella Libreria e in Altro › Cronologia di
  LibriMela. I dati della libreria restano tutti, raccolte comprese.
- Tolti gli stili Scaffale e Indice e i temi Paper, Bianco, Alto contrasto e Scuro. In Aspetto
  restano i colori (a colori o bianco e nero) e il refresh. Una scelta salvata prima resta nelle
  impostazioni e si legge come Mela; tornando a una versione precedente si ritrova.
- In modalità notte, anche senza LibriMela, lo schermo inverte i colori di Mela, come nelle
  schermate di LibriMela; i loghi colorati si vedono con il loro colore.
- Senza LibriMela attivo Tascabile si apre su Esplora, con Novità, la ricerca e le fonti, e
  Altro; la riga «Per Libreria e Cronologia attiva LibriMela» dice dove sono le altre parti.
  Dentro LibriMela, in Esplora il gruppo «Tascabile» ha solo Novità.
- Senza rete, l'errore offre «Capitoli scaricati» (la pagina Download) invece di «Apri la
  Libreria».
- I manga non aggiunti dall'ultima importazione da AniList si aprono da Altro › AniList › Non
  aggiunti (prima dal riepilogo nella Libreria di Tascabile).

### Corretto
- Una fonte che non si è caricata per un errore non si confonde più con una fonte tolta: la
  scheda dice «WeebCentral · non caricata», con il suo nome, e il pulsante «Fonte non
  caricata» spiega di riavviare KOReader, senza invitare a scollegarla. «Continua a leggere»
  non la sostituisce con un'altra fonte dell'opera.
- I download di una fonte che non si è caricata ripartono da soli al riavvio con la fonte di
  nuovo a posto, senza «Riprova»; quelli MangaDot restano fermi.
- Le opere con MangaDot si sistemano una per una: un dato strano in una non la lascia a metà
  (torna com'era e va nel log) e non ferma le altre.
- Un file dei capitoli danneggiato viene riparato una volta sola: l'avviso non torna a ogni
  apertura e il file guasto è davvero messo da parte, come dice l'avviso.

### Interno
- Tolto il codice degli stili Scaffale e Indice: i rami che non erano Mela nelle schermate, nei
  componenti e nei fogli, e i campi di stile che non cambiavano più. `ui/style.lua` tiene solo le
  due varianti di Mela, da sola e dentro LibriMela (carattere dei titoli e barra delle pagine).
- 435 test.

## [0.39.4] — 2026-12-13

Ritocchi della revisione della 0.39.3.

### Corretto
- Se il file di una fonte è rotto, Tascabile si apre lo stesso: quella fonte si salta e lo
  scrive nel log una volta, le altre funzionano. Nella 0.39.3 un errore del genere impediva di
  aprire Tascabile per tutta la sessione. Le serie di quella fonte restano dove sono, con la
  loro fonte principale.
- La sistemazione delle serie MangaDot all'apertura non apre più i file dei capitoli quando
  non c'è niente da copiare, e alla riapertura non salva niente.
- Una libreria scritta da una versione più recente di Tascabile non viene toccata da quella
  sistemazione.

## [0.39.3] — 2026-12-13

Ritocchi della revisione della 0.39.2: la ripresa delle serie MangaDot collegate.

### Da provare sul Kindle
- Una serie MangaDot collegata ad Atsumaru nella 0.39.0 o nella 0.39.1: all'apertura di
  Tascabile la scheda mostra Atsumaru come principale, e «Continua a leggere» la riprende.

### Corretto
- Collegando una serie MangaDot, la lettura della nuova fonte non torna più indietro: se lì eri
  già più avanti, o l'avevi letta più di recente, resta dov'era.
- Se il capitolo in corso su MangaDot non c'è ancora nella nuova fonte, la ripresa parte dal
  capitolo più vicino prima di quello.
- «Continua a leggere» non mostra più una voce MangaDot quando la serie ha una fonte che c'è:
  anche dopo l'unione automatica per id AniList e dopo «Rendi principale».
- Le serie collegate nella 0.39.0 e nella 0.39.1, con MangaDot ancora principale, passano
  da sole alla fonte che c'è all'apertura di Tascabile, con stato e capitolo in corso.
- In «Gestisci fonti» MangaDot non ha più «Rendi principale»; scollegando la principale, il
  posto va a una fonte che c'è, non a MangaDot.
- «Scollega da AniList» passa alla nuova principale, così la serie non si ricollega da sola.
- Nella Libreria di LibriMela una serie MangaDot con capitoli scaricati non compare più accanto
  alla sua nuova fonte.
- Una fonte che una volta non si carica per un errore non risulta più «non più disponibile»
  per il resto della sessione.

## [0.39.2] — 2026-12-13

Ritocchi della revisione della 0.39.0 e della 0.39.1.

### Da provare sul Kindle
- Una serie MangaDot in lettura: dalla scheda tocca «Collega una fonte», collega Atsumaru e
  torna indietro. La scheda mostra Atsumaru, e «Continua a leggere» riprende dal capitolo in
  corso, alla stessa pagina.

### Corretto
- Collegare un'altra fonte a una serie MangaDot (o di un'altra fonte tolta) ora basta per
  continuarla: la fonte nuova diventa la principale, con stato, Libreria, preferito e
  collegamento ad AniList, e prende il capitolo in corso con la pagina. Prima MangaDot restava
  principale e «Riprendi» chiedeva di collegare una serie già collegata.
- «Continua a leggere» riprende da una fonte che c'è, non dalla voce MangaDot della stessa
  serie.
- Anche l'unione automatica per id AniList toglie MangaDot dal ruolo di principale di una serie
  con più fonti.
- Le copertine delle serie MangaDot non ancora salvate non vengono più chieste al sito MangaDot:
  resta il segnaposto.
- Nel menu ⋯ di LibriMela le serie MangaDot non hanno più «Scarica capitoli…».
- Le novità nel dialogo di aggiornamento: un titolo di sezione citato dentro una riga
  tagliava l'elenco (successo con la 0.39.1, che mostrava un punto solo).

## [0.39.1] — 2026-12-13

Ritocchi della revisione della 0.38.3.

### Documenti
- README: per le schermate di Tascabile basta LibriMela 4.10.28; la 4.10.29 è consigliata per
  leggere i capitoli, perché il suo lettore decide il lampo a colori pagina per pagina.

### Interno
- Il controllo prima del tag torna a confrontare righe intere: una sezione «### [X.Y.Z]» o una
  versione scritta solo in un commento non bastano più.
- Test del catalogo che carica la pagina successiva del sito oltre gli elementi già caricati.

## [0.39.0] — 2026-12-13

Pulizia, gruppo 3: tolti gli avanzi di MangaDot.

### Da provare sul Kindle
- Apri Tascabile: non compare più la domanda sullo spostamento delle serie MangaDot.
- Apri una serie MangaDot dalla Libreria: si apre senza errori, dice «MangaDot · non più
  disponibile», i capitoli letti restano letti e quelli scaricati si aprono.

### Tolto
- Tolto lo spostamento automatico delle serie MangaDot su Atsumaru, con la domanda all'apertura.
  Le serie MangaDot che hai ancora restano in Libreria come fonte non più disponibile, con
  tutto: letture, avanzamento, capitoli scaricati, stato in Libreria e collegamento ad AniList.
  Non si cancella niente. Per continuarne una, collegala ad Atsumaru o a un'altra fonte da
  «Gestisci fonti»; se non ti serve più, toglila dalla Libreria a mano.

## [0.38.3] — 2026-12-13

Ritocchi della revisione della 0.38.1 e della 0.38.2.

### Da provare sul Kindle
- Kindle Colorsoft, Correzione colori Forte: in fondo a un catalogo o a una ricerca finiti, uno
  scorrimento in avanti non ridisegna lo schermo; «Vai alla pagina» con la pagina in cui sei non
  fa niente.

### Corretto
- Scorrere oltre l'ultima pagina di un catalogo finito, o chiedere con «Vai alla pagina» la pagina
  già mostrata, ridisegnava lo schermo (a Forte con un lampo a colori): ora non succede niente.
- Un capitolo online scaricato con l'orologio del Kindle avanti nel tempo non resta più per sempre
  in cima alla mappa dei nomi: la sua data vale «adesso».

### Documenti
- README: con LibriMela le serie compaiono dalla 4.0 e le azioni dalla 4.3; la Correzione colori
  c'è dalla 4.10.28, consigliata la 4.10.29.

## [0.38.2] — 2026-12-13

Ritocchi della revisione della 0.38.0.

### Da provare sul Kindle
- Kindle Colorsoft, Correzione colori Forte: lo schermo lampeggia a colori solo quando giri
  pagina in una griglia di copertine. Aprire una schermata, tornare indietro, cambiare scheda,
  filtro, ordine o colonne non lampeggia.
- Con il tema in bianco e nero nessun lampo a colori, nemmeno a Forte.

### Corretto
- A Forte il lampo a colori arrivava anche aprendo una schermata, tornando indietro, cambiando
  scheda o cambiando filtro, ordine o colonne della Libreria: ora solo al vero cambio pagina,
  come vuole LibriMela 4.10.29.
- Con il tema in bianco e nero a Forte non c'è più un lampo a colori sulle copertine grigie.

### Tolto
- Tolto un ramo del codice delle copertine che nessuna schermata usava (copertine già in
  memoria).

## [0.38.1] — 2026-12-13

Ritocchi della revisione della 0.37.6.

### Da provare sul Kindle
- Apri Statistiche o Cronologia di LibriMela e spegni o chiudi KOReader subito dopo: alla
  riapertura i nomi dei capitoli online sono già noti e le schermate si aprono subito.

### Corretto
- I nomi dei capitoli online imparati da Cronologia e Statistiche di LibriMela si salvano anche
  se KOReader si chiude o va in sospensione entro pochi secondi.
- Anche i capitoli online ancora nella cache prendono il nome da Tascabile senza aprire
  l'archivio della serie, dal secondo avvio in poi (prova con 60 serie: da 1,38 s a 8 ms).
- Con 500 letture online più recenti, una lettura vecchia non fa più riscrivere ogni volta il file
  dei nomi.

### Documenti
- README: LibriMela 4.3 o più nuova per comparire nella sua Libreria, 4.10.29 o più nuova per la
  Correzione colori.

## [0.38.0] — 2026-12-13

Correzione colori di LibriMela anche nelle schermate di Tascabile, e ritocchi della revisione
della 0.37.5.

### Da provare sul Kindle
- Kindle Colorsoft con LibriMela 4.10.29: nelle impostazioni di LibriMela, Schermo e refresh ›
  Correzione colori, scegli fra Spenta, Leggera, Media e Forte e riapri Esplora › Libreria di
  Tascabile. Le copertine diventano più vive a ogni
  livello. A Forte, girando pagina in una griglia di copertine lo schermo lampeggia una volta.
- Kindle in bianco e nero: niente cambia.

### Aggiunto
- Le copertine delle schermate di Tascabile seguono la Correzione colori di LibriMela 4.10.29:
  più sature a Leggera, Media e Forte, come quelle di LibriMela. A Forte, il cambio pagina di una
  schermata con copertine usa il refresh a colori. Le regole sono di LibriMela, che decide anche
  pagina per pagina nei capitoli aperti; Tascabile non ne aggiunge. Con LibriMela 4.10.27 o
  precedenti non cambia niente.

### Corretto
- Atsumaru: se le ultime pagine non mostrano niente, il messaggio dice che il sito aveva solo
  titoli già mostrati o segnati per adulti, che Tascabile non mostra.

### Tolto
- Tolti gli ultimi resti dell'accesso ad AniList con codice QR: l'id del client AniList non si
  legge più da anilist.txt (la riga si ignora) e il gateway di prova non ha più quelle rotte.

## [0.37.6] — 2026-12-13

Ritocchi della revisione della 0.37.3.

### Da provare sul Kindle
- Apri due volte LibriMela › Altro › Statistiche dopo un riavvio: la seconda volta, dopo il
  riavvio, si apre subito anche con molte letture online vecchie.

### Corretto
- I nomi dei capitoli online letti prima della 0.37.5 si cercano nell'archivio della serie una
  volta sola, poi Tascabile li ricorda: dal riavvio successivo Cronologia e Statistiche di
  LibriMela non aprono più gli archivi (prova con 60 serie: da 1,35 s a 6 ms).
- Una voce non valida nella mappa della cache online si scarta da sola, senza toccare le altre.

## [0.37.5] — 2026-12-13

Pulizia del codice vecchio (gruppo 2) e ritocchi della revisione della 0.37.1 e 0.37.2. (Il tag
v0.37.4 è rimasto senza release: il suo commit aveva solo una parte dei file e la CI l'ha
fermato.)

### Da provare sul Kindle
- In LibriMela › Altro › Cronologia e Statistiche i capitoli online hanno il loro nome. Quelli
  letti online da questa versione in poi non fanno aprire l'archivio dei capitoli della serie;
  quelli letti prima lo fanno aprire ancora (dalla 0.37.6 una volta sola).
- Altro › AniList senza account collegato mostra solo «Collega con il file anilist.txt».

### Corretto
- LibriMela trova il nome dei capitoli letti online da questa versione in poi senza caricare
  l'archivio dei capitoli della serie, quindi Cronologia e Statistiche si aprono più in fretta.
- Ritrovati anche i nomi dei capitoli letti online con la 0.8.0 o prima.
- Una voce rovinata della cronologia di lettura non toglie più il nome agli altri capitoli online.
- Atsumaru: se il primo campo della copertina non è un'immagine valida si usa il successivo.
- Il messaggio «Nessun titolo in queste pagine» non parla più di un filtro per adulti che non c'è.

### Tolto
- Tolto l'accesso ad AniList con codice QR: chiedeva al Network Gateway strade che nessun gateway
  ha. Per collegarsi resta il file anilist.txt.
- Tolte le righe del menu per la Content API 1.0, che leggevano LibriMela 4.2 e precedenti: con
  quelle versioni le azioni di Tascabile non compaiono più nel menu della Libreria.

## [0.37.3] — 2026-12-13

I nomi dei capitoli letti online restano anche dopo la pulizia della cache, e qualche rifinitura.

### Da provare sul Kindle
- Leggi qualche pagina di un capitolo online, poi svuota «Letture online in cache» in Download: in
  LibriMela › Statistiche › Più letti la serie resta col suo nome, mai «Senza titolo». (La
  Cronologia di LibriMela non mostra i file che non ci sono più.)

### Corretto
- Un capitolo letto online e poi tolto dalla cache conserva il suo nome per LibriMela, se è fra le
  ultime 500 letture online (Tascabile ricorda serie e capitolo in un file a parte) oppure fra le
  ultime 200 voci della cronologia di lettura di Tascabile. Più vecchio di così resta senza nome.
- Le immagini non chiedono più ai siti il formato AVIF, che Tascabile non sa aprire.

### Tolto
- Tolta l'icona per la barra di SimpleUI, rimasta nel plugin senza uso.
- Tolta la domanda su SimpleUI dai modelli per segnalare un problema.

## [0.37.2] — 2026-12-13

I capitoli letti online hanno il loro nome anche nella Cronologia e nelle Statistiche di LibriMela.

### Da provare sul Kindle
- LibriMela › Cronologia: un capitolo letto online da Tascabile compare come «Serie» con il
  capitolo e la copertina della serie, non più come un codice tipo «22a498a6e414f874».
- LibriMela › Statistiche › Più letti: niente più «Senza titolo» per quei capitoli.

### Corretto
- Un capitolo letto online, una volta tolto dalla cache, non aveva più nome per LibriMela. Ora
  Tascabile lo ritrova dalla sua cronologia di lettura (le ultime 200 letture), anche per le
  letture fatte prima di questa versione. Più vecchie di così restano senza nome.

## [0.37.1] — 2026-12-13

MangaWorld mostra tutto il suo sito principale, e le copertine di Atsumaru sono più leggere.

### Da provare sul Kindle
- MangaWorld: «Ultimi capitoli» si apre subito, anche la seconda volta, senza attese.
- MangaWorld: «Più letti» e la ricerca mostrano anche manga maturi come Gantz o Elfen Lied. Nei
  filtri, i Generi sono quelli del sito, compreso «Adulti».
- Atsumaru: apri una serie, poi torna alla Libreria: la copertina è verticale e intera.

### Cambiato
- MangaWorld non ha più un filtro 18+ nostro: mostra quello che mostra il suo sito principale,
  come Atsumaru con «Safe». Il genere «Adulti» di quel sito sono manga maturi; i contenuti per
  adulti di MangaWorld sono su un sito a parte, che Tascabile non usa (decisione dell'utente).
- MangaWorld: «Ultimi capitoli» è di nuovo una richiesta sola. Prima leggeva ogni volta circa 8
  pagine di elenco 18+, perché la memoria di 6 ore non funzionava.
- Atsumaru: la scheda della serie usa la copertina media (360×540), come gli elenchi. Libreria e
  «Continua a leggere» la prendono da lì: circa un decimo dei byte della grande.

### Corretto
- Atsumaru: un campo copertina vuoto nella risposta del sito non fa più sparire la copertina:
  si passa al campo successivo.
- MangaWorld: una pagina di «Ultimi capitoli» vuota non chiude più l'elenco prima del tempo.

## [0.37.0] — 2026-12-13

Plugin più leggero, primo passo: tolta l'integrazione con SimpleUI (decisione dell'utente, che non
la usa più). Dentro LibriMela non cambia nulla.

### Da provare sul Kindle
- Aggiorna dalla 0.36.x: KOReader si riavvia senza errori; la Home e la Libreria di LibriMela
  mostrano le serie di Tascabile come prima, con copertina e «Cap. N · %».
- Da una serie nella Libreria di LibriMela: «Riprendi», poi indietro dal lettore torna alla scheda
  della serie.

### Tolto
- Tolta l'integrazione con SimpleUI: barre di SimpleUI attorno a Tascabile, moduli per la sua Home
  («Continua a leggere» con libri e serie), serie nella sua Library, icona per la sua barra, stile e
  tema «SimpleUI». Tascabile non controlla più se SimpleUI è installato o acceso. Circa 870 righe
  di codice in meno.
- Il fornitore delle serie per LibriMela resta, con un nome nuovo (`ui/librimela_library.lua`).
  Libreria, letture e download non cambiano.

## [0.36.3] — 2026-12-13

Copertine di Atsumaru non più schiacciate, e gli ultimi due elenchi senza filtro 18+ (revisione
della 0.36.2).

### Da provare sul Kindle
- Atsumaru: in «Più letti» e nella ricerca le copertine sono verticali e intere, non più basse e
  tagliate sopra e sotto.
- MangaWorld: «Ultimi capitoli» si apre (la prima volta qualche secondo in più).
- WeebCentral: «Ultimi aggiornamenti» si apre e scorre alla pagina successiva.

### Corretto
- Atsumaru: negli elenchi e nella ricerca la copertina era la miniatura quadrata del sito (180×180,
  ritagliata al centro): nel riquadro verticale sembrava schiacciata e perdeva titolo e piede. Ora
  è la copertina verticale (360×540); la quadrata resta solo se il sito non dà altro.
- WeebCentral: «Ultimi aggiornamenti» mostrava anche le serie 18+, perché quella pagina non le
  segna. Ora l'elenco viene dalla ricerca del sito ordinata per aggiornamento, con `adult=False`
  come gli altri elenchi; non mostra più il numero dell'ultimo capitolo sotto il titolo.
- MangaWorld: negli «Ultimi capitoli» della Home il filtro 18+ non faceva nulla (le schede della
  Home non hanno i generi). Ora i titoli dei generi adulti si leggono dall'archivio del sito filtrato
  su quei generi (circa 7 pagine, una volta per sessione) e restano fuori. Se quell'elenco non
  arriva, gli «Ultimi capitoli» non si mostrano e lo dice, con «Riprova».
- Documenti: non dicono più che nessun titolo 18+ può comparire. Atsumaru segue il suo «Safe» alla
  lettera, quindi un titolo Hentai o Smut che il sito non segna 18+ può comparire, anche negli
  elenchi. Le serie 18+ già in Libreria (aggiunte con l'interruttore acceso) restano dove sono.

## [0.36.2] — 2026-12-13

Opzione «Contenuti per adulti» tolta da tutte le fonti, su decisione dell'utente: il «18+» di atsu.moe mostra
solo titoli per adulti, e MangaWorld ha un sito a parte per quei contenuti.

### Da provare sul Kindle
- Atsumaru: «Più letti» e una ricerca (per esempio «Berserk») mostrano titoli normali, senza
  hentai in cima.
- «Gestione delle fonti»: nessun interruttore «Contenuti per adulti» in Atsumaru, MangaWorld e
  WeebCentral.

### Cambiato
- Contenuti per adulti: opzione tolta (decisione dell'utente). I titoli che le fonti segnano 18+ non
  si mostrano più e in «Gestione delle fonti» non ci sono più interruttori né la conferma. Chi li aveva accesi torna
  a spento: le impostazioni vecchie si tolgono da sole all'avvio, senza domande.
- Atsumaru è sempre come «Safe» sul sito: elenchi senza `adult` e ricerca con `isAdult:=false`, come
  fa il sito. Tolto il filtro in più su Hentai e Smut, con la sua richiesta di verifica e
  l'avviso «Elenco non mostrato».

### Corretto
- Atsumaru: con l'interruttore acceso «Più letti» e gli altri elenchi mostravano solo hentai,
  perché per il sito `adult=1` vuol dire «solo adulti».
- Atsumaru: le serie con `-` o `_` nell'id (molte sul sito) non si aprivano («ID Atsumaru non
  valido»), e un elenco che ne conteneva una non si mostrava.

## [0.36.1] — 2026-12-13

Correttiva della revisione della 0.36.0: 1 problema medio (una regressione della 0.36.0) e 2 bassi,
più i test che mancavano per 10 mutazioni.

### Da provare sul Kindle
- AniList: metti una serie «In rilettura» sul sito, poi apri due volte la schermata AniList di
  Tascabile (o aspetta due sincronizzazioni): sul sito deve restare «In rilettura».

### Corretto
- AniList: uno stato «In rilettura» (e così «In pausa», «Abbandonato») messo sul sito non torna
  più «In lettura» al secondo pull. Lo stato rimesso in coda dalla 0.36.0 riparte solo se la
  Libreria dice davvero un'altra cosa (regressione della 0.36.0).
- Tracking e «Fonti della serie»: una ricerca vecchia che finisce dopo una nuova non ne sostituisce
  più i risultati e non toglie il suo «Cerco…» (TS-UI-07, revisione della 0.36.0).
- Se il Kindle non dà `boot_id`, un download rimasto da prima di un riavvio continua a non essere
  fermato, ma ora il registro lo dice (T-11).

## [0.36.0] — 2026-12-13

Ritocchi della revisione della 0.35.0 (1 problema medio, 3 bassi, test più stretti) e blocco C
della revisione della 0.34.0 (gruppo 5): memoria e refresh delle schermate, integrazioni, pulizia.

### Da provare sul Kindle
- AniList con la rete che va e viene: uno stato o un capitolo non inviati per un errore di AniList
  devono arrivare più tardi, da soli, senza avvisi; solo un manga tolto da AniList dà «Stato di «X»
  non inviato ad AniList».
- Senza Wi-Fi: tocca «Verifica» di una fonte, accetta il Wi-Fi quando KOReader lo chiede, e la
  verifica deve partire una volta; rifiuta il Wi-Fi, e nulla deve restare «in corso».
- Download in corso e riavvio del Kindle: dopo il riavvio Tascabile non deve fermare nessun
  processo, e il download riprende da dove era.
- Libreria con molte copertine, cambi di pagina e di filtro per qualche minuto: KOReader non deve
  rallentare né chiudersi. Il picco di memoria prima e dopo questa versione non è misurato.
- Colorsoft: le griglie di copertine devono avere meno bande nei grigi (dithering hardware). Sul
  Paperwhite nulla deve cambiare in peggio.

### Corretto
- AniList: un invio non riuscito per un errore di AniList (`api`, `invalid`) non si toglie più
  dalla coda dopo 3 tentativi: può venire da un guasto passeggero. Resta in coda e si riprova più
  tardi (1, 5, 15 minuti, poi ogni ora). Si toglie solo un manga che AniList non trova più, dopo 3
  risposte uguali, e l'utente lo sa: «Stato di «X» non inviato ad AniList». Al pull uno stato della
  Libreria che non è arrivato su AniList torna in coda, come già il capitolo letto (T-17).
- Senza rete, verifica di una fonte, codice QR, ricerca e collegamento di una fonte mostrano
  l'avviso offline e, se poi il Wi-Fi si accende, tornano «in corso» e partono una volta sola
  (due tocchi senza rete non fanno più due collegamenti). In «Fonti della serie» non compare più
  «Collegamento non riuscito» prima della risposta sul Wi-Fi (TS-UI-03).
- Dopo una lettura, Tracking non resta su «Cerco…», l'accesso con il codice QR non resta «in
  corso» e la verifica di una fonte non resta in attesa (TS-UI-07/08).

### Cambiato
- Memoria delle schermate: a ogni ridisegno l'albero di prima viene liberato subito
  (copertine e testi in memoria C), non più al passaggio del GC (TS-UI-01).
- Copertine: ognuna si decodifica e si scala una volta sola finché resta a schermo; i ridisegni
  (una copertina che arriva, un filtro) la riusano, e il cambio di pagina libera quelle non più
  visibili. In «bianco e nero» si converte in grigio la miniatura, non l'immagine intera (TS-UI-10).
- Con copertine a schermo o con i colori Tascabile chiede a KOReader il dithering hardware, anche
  quando si chiude un pannello sopra la finestra (TS-UI-02).
- Dentro SimpleUI, un errore nel leggere l'altezza del contenuto non lascia l'integrazione a metà:
  si usa l'altezza di ripiego (TS-UI-11).
- Dentro LibriMela, i colori che LibriMela smette di mandare tornano a quelli predefiniti di
  Tascabile, non a quelli letti la volta prima (TS-UI-12).
- Il messaggio di KOReader «No reader engine…», doppione di quello di Tascabile, si chiude con
  l'API pubblica `UIManager:getTopmostVisibleWidget` invece che con la pila privata delle finestre
  (T-23).
- Tolti `Base:allowed_hosts` e `Spread.is_jpeg`, che nessuno usava; il commento di `Base.unique`
  è tornato al suo posto (T-24).
- Download rimasto da prima di un riavvio: la nota del processo ricorda anche l'avvio del Kindle
  (`boot_id`). Dopo un riavvio del Kindle non si ferma nessun processo, e mai KOReader o il suo
  gruppo (T-11, rafforzamento).
- Test più stretti sui punti in cui la revisione della 0.35.0 ha visto passare le mutazioni:
  numero di errori prima di togliere una voce AniList, 429 durante il salvataggio, risposta dopo
  un cambio di fonte principale, importazione a finestra chiusa, nome del processo con spazi e
  parentesi, nota tolta a fine download, ripresa dell'attesa del codice QR.

## [0.35.1] — 2026-12-13

Ritocchi della revisione della 0.34.0 (gruppo 5, blocco A): 2 problemi medi e 4 bassi.

### Da provare sul Kindle
- «Aggiorna» su tutta la Libreria (molte serie): alla fine lo schermo non deve restare fermo per
  secondi. Il costo di un `fsync` sul Kindle non è ancora misurato.
- Lo spazio libero: con il margine a 100 MB e poco spazio, un download si ferma con «Spazio
  insufficiente» prima di riempire il disco, e le pagine scaricate restano per la ripresa.

### Corretto
- Un ripristino interrotto il cui annullamento non riesce non si riprova più a ogni avvio:
  riprovarlo più tardi rimetteva la Libreria di prima del ripristino sopra le letture e le serie
  aggiunte nel frattempo. Ora si tenta una volta sola; se non riesce, l'avviso dice dove sono le
  copie di prima e i dati scritti dopo non si toccano (T-08).
- Il salvataggio dopo «Aggiorna» non blocca più lo schermo. Una serie senza capitoli nuovi non
  si riscrive. Per le altre resta un `fsync` per file, prima della rinomina, e uno per cartella
  alla fine, non uno per ogni scrittura. Il backup giornaliero si copia senza `fsync`. Su PC,
  con 50 serie da 300 capitoli: senza novità, da 204 `fsync` e circa 1 s a 2 `fsync` e 20 ms;
  con tutte le serie nuove, da 204 `fsync` e 1,0–1,9 s a 53 `fsync` e 0,5–0,7 s (T-05).
- Un file ripreso dalla copia di backup si riscrive al salvataggio successivo: prima restava
  solo il `.bak` e l'avviso tornava a ogni apertura. L'avviso ora dice «Il file delle
  impostazioni era danneggiato…», con il soggetto giusto (T-06).
- Un file dei capitoli guasto si dice, con il nome della serie, all'apertura di Tascabile o
  della serie. Prima la serie compariva senza letture né download, senza spiegazione (T-06).
- Con la Libreria in sola lettura, chi legge partendo da LibriMela, da SimpleUI o dalla
  cronologia riceve un avviso, una volta per sessione: i progressi non vengono salvati (T-06).
- Il margine di spazio libero si controlla prima di ogni pagina, non solo all'inizio e prima
  del CBZ: un capitolo più grande del margine non riempie più il disco (T-14).
- Una pausa nell'ultimo istante di un download non butta più il CBZ già finito, con le pagine
  già cancellate: il capitolo si registra e poi la coda si ferma (T-12).

## [0.35.0] — 2026-12-13

Gruppo 5 del controllo di qualità, blocco B: AniList e rete.

### Da provare sul Kindle
- AniList dopo una lettura offline: con il Wi-Fi spento leggi fino in fondo uno o due capitoli
  di una serie collegata, poi riaccendi il Wi-Fi e apri Tascabile. AniList va avanti da solo,
  senza la domanda «… è tornato indietro su AniList», e i capitoli restano letti.
- Ritorno della rete: con il Wi-Fi spento apri Altro › Fonti › Gestione delle fonti, tocca
  «Verifica connessione» su una fonte e rispondi «No» alla richiesta del Wi-Fi: la fonte mostra
  subito l'errore, non «Verifica in corso…». Poi accendi il Wi-Fi e riprova: la verifica riesce.
- Memoria durante la lettura della lista AniList: con molte serie collegate, Altro › AniList ›
  «Sincronizza ora». Tascabile resta fluido e, dopo, aprire una serie e leggere funziona come
  prima. Se puoi, guarda la memoria libera prima e dopo: non deve scendere a ogni
  sincronizzazione.
- Riavvio di KOReader durante un download: alla riapertura il capitolo riparte dalla coda e
  nella cartella non compare un secondo CBZ con «(2)».

### Corretto
- Una lista AniList letta prima di un invio non fa più chiedere «tornato indietro su AniList»
  (T-04).
- Dopo un invio del solo stato (per esempio «In pausa») il Kindle va avanti con AniList se lì
  si è letto di più (T-15).
- Dopo un «429» di AniList l'invio si ferma e riprende alla volta successiva; un errore
  permanente su un manga (unito o tolto da AniList) lo toglie dalla coda dopo 3 tentativi,
  con il motivo nella schermata AniList e nel registro (T-17).
- La lettura della lista AniList non tiene più in memoria i capitoli di tutte le serie
  collegate (T-19).
- «Importa dalla lista» toccato subito dopo l'apertura di Tascabile aspetta la lettura in corso
  invece di dire «Lista AniList non letta.»; un errore su un manga si vede nel riepilogo e nel
  registro; chiudendo la finestra la ricerca si ferma (T-20).
- Dopo il cambio della fonte principale di una serie, coda e domande AniList seguono la serie
  (T-21).
- Il limite di tempo totale (90 s) vale anche per pagine, elenchi, AniList e Network Gateway, non
  solo per le immagini (T-07).
- Un download rimasto da prima di un riavvio di KOReader si ferma prima che il capitolo riparta:
  niente due processi sullo stesso file (T-11).
- Offline, rispondendo «No» alla richiesta del Wi-Fi, verifica di una fonte, codice QR di AniList
  e collegamento di una fonte non restano «in corso» (TS-UI-03).
- Uscendo da una schermata (o chiudendo Tascabile) mentre si accende il Wi-Fi, il suo lavoro di
  rete non parte più (TS-UI-07).
- Dopo la lettura le schermate AniList e Tracking tornano ad aggiornarsi con la sincronizzazione
  (TS-UI-08).
- La finestra «Aggiornamento disponibile» non mostra più come novità le istruzioni di prova.

## [0.34.0] — 2026-12-12

Gruppo 5 del controllo di qualità, blocco A: file, salvataggi ed errori. Più i ritocchi della
revisione della 0.33.0.

### Da provare sul Kindle
- Spegnimento brusco (tieni premuto il tasto di accensione fino allo spegnimento) mentre un
  capitolo si scarica: alla riaccensione Libreria, letture e capitoli già scaricati ci sono
  tutti, e il capitolo interrotto riparte dalla coda. Guarda anche se nella sua cartella resta
  un file `.cbz.part` o un secondo CBZ con «(2)» nel nome.
- Annulla, «Svuota la coda» o pausa durante un download: nella cartella dei download non resta
  nessun file `.cbz.part`.
- Dentro la Libreria di LibriMela, «Togli dalla Libreria» avviene subito, senza domanda; per
  una serie tra i preferiti l'avviso dice «Tolta dalla Libreria e dai Preferiti».
- Atsumaru con il filtro per adulti attivo: il catalogo non resta fermo su «Caricamento…».
- Filtri di un catalogo MangaWorld in orizzontale: i generi sono un solo elenco che scorre.
- «Togli i non riusciti» in Download: lo spazio occupato dalle pagine scaricate torna libero.

### Cambiato
- I salvataggi arrivano sul disco prima della rinomina (`fsync` del file e della cartella, come
  KOReader): dopo uno spegnimento brusco un file non resta vuoto o troncato. Anche il CBZ
  finito. Costo misurato su PC: circa 8 ms per file. *Correzione:* non «per salvataggio»: dopo
  «Aggiorna» la Libreria scriveva un file per serie, con 204 `fsync` per 50 serie (1–2 s su PC);
  ridotto nella versione successiva.
- La coda di AniList si scrive una volta per evento, non per ogni serie durante la lettura
  della lista (T-18).
- «Altre azioni (n)…» solo nei menu di azioni (menu «…», capitolo, pressione lunga): gli
  elenchi di scelte, come i 31 generi, restano un elenco solo.

### Corretto
- Libreria, impostazioni o code recuperate dal backup, ripartite vuote o aperte in sola
  lettura: un avviso all'apertura e una riga nel registro, non più in silenzio. Un secondo
  file guasto non cancella il primo `.corrupt` (T-06).
- Un salvataggio con dati non salvabili restituisce un errore invece di fermare Tascabile
  (T-09).
- Un ripristino interrotto (KOReader chiuso a metà) si annulla alla riapertura: la Libreria
  torna com'era prima, con un avviso, e i ripristini successivi non sono più bloccati (T-08).
- Annullare, svuotare o mettere in pausa un download non lascia `.cbz.part` né CBZ non
  registrati; nemmeno una promozione non riuscita (T-12).
- «Togli i non riusciti» cancella anche le pagine già scaricate di quei capitoli (T-13).
- Prima di scrivere il CBZ lo spazio libero si controlla di nuovo: deve restare il margine
  anche dopo il capitolo; altrimenti «Spazio insufficiente» e le pagine restano per la ripresa
  (T-14).
- Il salvataggio della coda AniList non riuscito si vede (registro e schermata AniList) e
  arriva a `Context:save` (T-18).
- Una copertina con un errore passeggero (tempo scaduto, server, 429, Cloudflare) si riprova
  dopo 5 minuti invece che al riavvio; una copertina non salvata non passa un percorso
  inesistente (T-22).
- Dentro LibriMela «Togli dalla Libreria» chiedeva ancora una conferma generica: l'azione ora
  si dichiara non distruttiva.
- Atsumaru: una pagina tolta tutta dal filtro per adulti lasciava il catalogo su
  «Caricamento…»; ora si passa da soli alla pagina dopo, fino a 3, poi «Carica altri».

## [0.33.0] — 2026-12-12

Gruppo 4 del controllo di qualità e ritocchi del gruppo 2: conferme solo dove si cancellano
file, menu e Home che non nascondono nulla in orizzontale, un solo nome per i capitoli.

### Da provare sul Kindle
- Scheda di una serie, in orizzontale: il menu «…» mostra tutte le voci; le ultime sono in
  «Altre azioni (n)…», dove c'è anche «Togli dalla Libreria».
- Home in orizzontale con una lettura in corso: «Esplora» a destra con i cataloghi delle fonti.
- Una serie con solo l'ultimo capitolo segnato come letto: il pulsante è «Primo non letto».
- Ricerca: «In Libreria» sulle serie che hai già, anche in «Mostra tutti».
- Di notte sul Colorsoft con il tema Alto contrasto: niente verde su barre e numeri.
- Stile Scaffale: copertine più grandi e titoli interi in Libreria; cambiando stile si resta
  in Aspetto.
- «Togli dalla Libreria» senza domanda, con l'avviso «Tolta dalla Libreria»; «Scarica tutti»
  chiede conferma solo se c'è qualcosa da scaricare.

### Aggiunto
- Pressione lunga in Libreria: «Segna tutto come letto», «Segna tutto come non letto» ed
  «Elimina capitoli scaricati (n)…», le stesse azioni della scheda (TS-UI-06).
- Ricerca: «In Libreria» sui risultati già nella Libreria, anche nel catalogo di «Mostra tutti».

### Cambiato
- Conferme solo per le azioni che cancellano file dal Kindle. «Togli dalla Libreria» avviene
  subito, con un avviso (letture e capitoli scaricati restano); «Scarica tutti» chiede conferma
  solo se resta qualcosa da scaricare. Ogni conferma ha un titolo e una spiegazione (TS-UI-09).
- Menu più lunghi dello schermo (in ogni stile): le ultime voci passano a un secondo foglio,
  «Altre azioni (n)…». Il menu «…» della serie mostra solo le voci che valgono per quella serie.
- Un solo nome per i capitoli: «Issue 1» e «#1» diventano «Numero 1» ovunque (Home, Download,
  fine capitolo), come nella scheda della serie.
- Home in orizzontale su due colonne: «Continua a leggere» a sinistra, «Esplora» a destra.
- Griglia: righe con copertine almeno al 90% della colonna (Scaffale non ha più una terza riga
  di copertine piccole con i titoli tagliati).

### Corretto
- Segnato letto solo l'ultimo capitolo, con i precedenti non letti: «Sei in pari» spento
  diventa «Primo non letto · Cap. 1». Chi ha letto davvero l'ultimo capitolo resta in pari.
- In Download la riga della coda non mostra più un contatore di pagine vecchio rispetto alla
  scheda in alto («5 di 8» contro «3 di 8»).
- Di notte Alto contrasto e SimpleUI prendevano l'accento verde di Scuro (TS-UI-04).
- Cambiare stile in Altro › Aspetto riportava alla radice di Altro.
- La pulizia delle copertine tiene anche le serie lette o scaricate fuori dalla Libreria.
- La scheda di una serie con un elenco capitoli vuoto dalla fonte non azzera più il conteggio
  (T-10 dalla scheda).
- «Ultimi aggiornamenti»: un errore nel salvare una serie non blocca le altre né lascia il
  giro «in corso».
- Gli avvisi di riuscita compaiono solo se il salvataggio è riuscito (TS-UI-05).
- Atsumaru: se la verifica dei contenuti per adulti non riesce, l'elenco dice perché manca.
- «Apri Tascabile» dal lettore usa i fogli nello stile della finestra aperta.

## [0.32.0] — 2026-12-12

Contenuti per adulti scelti fonte per fonte, con hentai e smut nascosti su Atsumaru; foglio
«Capitolo finito» nello stile di LibriMela; correzioni del gruppo 2 del controllo di qualità.

### Da provare sul Kindle
- «Gestione delle fonti»: l'interruttore «Contenuti per adulti» di ogni fonte, spento di
  partenza; acceso su Atsumaru mostra i titoli 18+, spento li toglie da ricerca ed elenchi
  (Berserk resta visibile).
- Dentro il libro, a fine capitolo con LibriMela 4.10.14 o più nuovo: il foglio «Capitolo
  finito» è quello di LibriMela.
- Cache delle copertine entro 60 MB: le copertine della Libreria restano dopo la pulizia.
- «Ultimi aggiornamenti» con una fonte che restituisce un elenco vuoto: errore segnalato,
  capitoli salvati intatti.

### Aggiunto
- «Contenuti per adulti» per ogni fonte che ne ha (Atsumaru, MangaWorld, WeebCentral), in
  «Gestione delle fonti», spento di partenza e acceso solo dopo una conferma. Tolta la scelta
  unica in Altro › Fonti: chi l'aveva su «Mostra» la tiene finché non cambia la fonte. Lingua,
  tipo e indirizzo stanno sotto «Attiva», così le pagine delle fonti restano tre.
- Atsumaru considera per adulti anche i titoli con tag o genere «Hentai» o «Smut», che il sito
  spesso non segna. Non il tag «Adult» da solo né la classificazione «Erotica», che toccano anche
  manga maturi come Berserk, Vagabond e GANTZ: quelli restano visibili. Ricerca ed elenchi li
  tolgono (gli elenchi con una richiesta di verifica in più; senza risposta l'elenco non si
  mostra).
- Cache delle copertine entro 60 MB, senza mai togliere quelle delle serie in Libreria e in
  «Continua a leggere»: una volta per sessione, due minuti dopo l'avvio, e a fine «Ultimi
  aggiornamenti».
- Con LibriMela 4.10.14 o più nuovo (UI API MINOR 6) i fogli dentro il libro, come «Capitolo
  finito», sono quelli di LibriMela.

### Corretto
- Una pagina dei capitoli cambiata su WeebCentral, MangaWorld o Read Comics Online è un errore,
  non «0 capitoli»; un elenco vuoto non cancella più quello salvato (T-10).
- «Segna tutto come non letto» riporta all'inizio i capitoli letti fino in fondo: riaprirli non
  li segna di nuovo letti né manda l'avanzamento ad AniList (T-16).
- Un errore in una risposta di rete non chiude più KOReader: resta nel registro (T-02).
- Quando torna la rete parte anche la coda AniList, non solo quella dei download (T-03).
- Un salvataggio non riuscito si vede ovunque («Salvataggio non riuscito: …») e va nel registro;
  in SimpleUI e LibriMela un'azione non annuncia più la riuscita se non è stata salvata
  (TS-UI-05).

## [0.31.0] — 2026-12-12

Atsumaru al posto di MangaDot, con lo spostamento delle serie MangaDot; Esplora a pagine dentro
la Home di LibriMela.

### Da provare sul Kindle
- Spostamento delle serie MangaDot su Atsumaru: la domanda all'apertura, i capitoli letti e
  quello in corso (con la pagina) sulla serie nuova.
- Scheda di una serie lunga su Atsumaru (per esempio One Piece): tempo di apertura e memoria.
- Download di un capitolo Atsumaru e lettura.
- Esplora dentro la Home di LibriMela: le fonti su due pagine, BatCave nella seconda.
- I CBZ MangaDot già scaricati si aprono ancora da Download.

### Aggiunto
- **Fonte Atsumaru** (`atsu.moe`, inglese), al posto di MangaDot e prima di WeebCentral tra le
  fonti inglesi: ricerca, Ultimi aggiornamenti, Più letti, Più votati, Aggiunti di recente,
  scheda con l'id AniList, capitoli e pagine dalla sua API JSON, senza Network Gateway. Solo
  fumetti (il sito ha anche romanzi); i titoli per adulti seguono l'impostazione 18+; copertine
  in JPG o WebP, mai AVIF. **L'id di un capitolo è il suo numero** («7», «7.1»): il gruppo di
  traduttori da cui scaricarlo si sceglie solo al download, così un cambio di gruppo sul sito
  non fa tornare «non letti» i capitoli letti né «non scaricati» quelli scaricati (il difetto
  T-01 di MangaDot). La versione scelta si salva con il capitolo, così ogni download chiede
  solo le sue pagine (la lista si rilegge solo se quella versione sparisce dal sito). I capitoli
  ancora bloccati sul sito non compaiono.
- **Spostamento delle serie MangaDot su Atsumaru**, offerto una volta sola all'apertura dopo
  l'aggiornamento: ogni serie si cerca su Atsumaru per id AniList, si collega, diventa la
  principale (stato, preferito, raccolte, tracciamento) e MangaDot si scollega. I capitoli letti
  e quello in corso (con la pagina) passano per numero; i capitoli già scaricati restano dove
  sono e si aprono da Download; «Continua a leggere» mostra solo la serie nuova. Le serie non trovate restano come prima e si collegano a mano da
  «Gestisci fonti»; un riepilogo dice quali. Durante lo spostamento si vede «Sposto: i di N…»;
  ogni serie spostata si salva subito. Se lo spostamento non finisce (Tascabile chiuso a metà,
  rete persa, salvataggio non riuscito, Kindle spento) la domanda torna all'apertura dopo, solo
  per le serie rimaste; «Annulla» la chiude per sempre.

### Corretto
- Unione automatica per id AniList: una fonte tolta non diventa mai la principale, anche se
  letta più di recente.
- **Esplora dentro la Home di LibriMela** usciva dall'area di circa 70 px: l'ultima fonte
  (BatCave) finiva sotto la barra di LibriMela e non si poteva toccare. Ora le fonti vanno a
  pagine quando non ci stanno (anche in orizzontale e negli stili Scaffale e Indice), e titolo,
  ricerca e gruppi usano il margine di LibriMela (28, dal suo token). Anche «Gestione delle
  fonti» negli stili Scaffale e Indice va a pagine. Un test apre ogni schermata in tutti gli
  stili, sul Colorsoft, sul Paperwhite, in orizzontale e dentro LibriMela, e controlla che stia
  nell'altezza ricevuta.

### Rimosso
- **Fonte MangaDot**, su richiesta dell'utente (più lingue nella stessa serie e capitoli con
  un'identità che cambiava con il gruppo di traduttori). Le serie MangaDot restano in Libreria
  con letture, progressi e capitoli scaricati (che si aprono ancora): la scheda dice «MangaDot ·
  non più disponibile» (anche in Gestisci fonti e nella Libreria di LibriMela), i capitoli non
  scaricati «Non scaricato», «Scarica…» non c'è e, quando il capitolo da leggere non è sul
  dispositivo, il pulsante principale «Collega una fonte» porta a «Gestisci fonti»; Aggiornamenti le segnala invece di saltarle in silenzio; un download in coda spiega
  cosa fare.

## [0.30.0] — 2026-12-08

### Aggiunto
- **Fonte MangaDot** (`mangadot.net`, inglese), accanto a WeebCentral e prima di lei tra le
  fonti inglesi: ricerca, Ultimi aggiornamenti, Più seguiti, Più votati, Aggiunti di recente,
  scheda, capitoli e pagine dalla sua API JSON. Ogni scheda ha l'id AniList: l'importazione
  da AniList e l'unione delle fonti trovano più serie (su 15 titoli provati l'08/12/2026: 15
  con l'id contro 13 di WeebCentral). Dei capitoli caricati da più gruppi si tiene uno per
  numero, dal gruppo che ne ha di più. WeebCentral resta: si può spegnere da *Fonti*, e le
  serie salvate lì non si perdono.

### Migliorato
- Importazione da AniList: con MangaDot ogni candidato si controlla con la scheda leggera; la
  lista dei capitoli si scarica solo per la serie con lo stesso id.
- Ricerca globale (stile Mela): con cinque fonti le righe per fonte si calcolano misurando lo
  schermo; se non basta, «Tutti ›» passa nella didascalia e gli errori stanno su una riga.
- Ricerca in MangaDot: il titolo uguale a quello cercato va in cima alla pagina (il sito mette
  «Berserk of Gluttony» prima di «Berserk»). 18+ secondo il segno del sito: «erotica» da solo
  non nasconde una serie (Berserk).

## [0.29.2] — 2026-12-08

### Migliorato
- Importazione da AniList: i manga non aggiunti non si perdono più. Toccando il riepilogo in
  Libreria si apre «Non aggiunti da AniList», con i non trovati e quelli da riprovare; un tocco
  su un titolo lo cerca nelle fonti (anche con un altro nome). Chi viene aggiunto e collegato
  dopo esce dalla lista e dal conteggio.

## [0.29.1] — 2026-12-08

### Migliorato
- Gestisci fonti: ogni fonte, collegata o trovata, mostra la copertina della serie con il logo
  della fonte, così si sceglie quella giusta prima di collegarla.

### Corretto
- `anilist.txt` si legge anche se Tascabile era già aperto quando è stato copiato (aprendo
  Altro → AniList o il Tracking di una serie, e al risveglio), e anche con i nomi che Windows
  crea nascondendo l'estensione (`anilist.txt.txt`).

## [0.29.0] — 2026-12-08

### Aggiunto
- **Più fonti per una serie** (come Paperback): nella scheda le fonti sono capsule con il logo
  (quella mostrata ha il bordo, un tocco passa all'altra) e «+ Gestisci» apre *Fonti di «…»*:
  collegate (principale, «Rendi principale», «Scollega»), la stessa serie trovata nelle altre
  fonti (italiano prima) e la ricerca libera. Le letture valgono per **numero di capitolo** su
  tutte le fonti; la stessa serie con lo stesso id AniList si unisce da sola.
- **Tracking AniList** (solo manga): capsula «AniList · Cap. N» nella scheda e sezione
  *Tracking AniList* (Kindle, AniList, stato, «Sincronizza ora», «Scollega»). Avanti in
  automatico a fine capitolo (offline in coda); indietro **sempre con conferma**, dai due lati;
  in caso di conflitto vince il più avanti; rileggere un capitolo vecchio non cambia nulla;
  stati nei due sensi; AniList si legge all'apertura di Tascabile.
- **Altro → AniList**: accesso con il QR del Network Gateway (rotte proposte in
  `docs/GATEWAY.md`: il gateway attuale non le ha ancora) oppure con il file `anilist.txt`;
  «Importa dalla lista» aggiunge da sole le liste In lettura, Da leggere e In pausa, cercandole
  prima in italiano (MangaWorld) poi in inglese (WeebCentral), con il riepilogo in Libreria.
- Stato «In pausa» nella Libreria.

### Corretto
- Una serie segnata come letta senza averla mai aperta non dice più «Da leggere» nella Libreria
  e nella Home di LibriMela: la didascalia diventa «N di M letti» (per esempio «12 di 12 letti»,
  con «2 nuovi · » davanti se ci sono novità) e non è più tra i non letti. «Da leggere» resta
  solo per le serie mai aperte e senza capitoli letti, la stessa regola dello stato di lettura.
- Un capitolo letto fino in fondo e poi segnato come non letto (tutta la serie o il solo
  capitolo) non mostra più «Cap. N · letto»: riparte dall'inizio. Un capitolo letto a metà tiene
  il segno.

## [0.28.1] — 2026-12-08

### Corretto
- Un errore dentro l'UI API di LibriMela non rompe più la schermata di Tascabile: ogni chiamata ai
  mattoni di LibriMela (`switch`, `progressBar`, gruppi, titoli, stati, fogli…) passa da un unico
  involucro protetto (`ui/librimela.lua`, `M.safe`) e, se fallisce, Tascabile usa il proprio
  componente.
- «Segna tutto come letto» e «Segna tutto come non letto» nel menu di una serie della Libreria di
  LibriMela non chiedono più conferma, come nella scheda della serie: sono reversibili (decisione
  dell'utente). «Elimina capitoli scaricati» la tiene.
- Se una fonte cambia pagina, Tascabile lo dice: un elenco vuoto senza la struttura che la fonte
  mostra sempre (MangaWorld: griglia della Home o filtri dell'archivio; WeebCentral: frammento dei
  risultati, ultimi aggiornamenti; Read Comics Online: messaggio «No comics match»; BatCave:
  `#dle-content`) è un errore «Pagina della fonte cambiata», non più «nessun risultato».
- Il bianco e nero si riconosce in un solo punto (`Theme.screen_color`/`Theme.use_color` in
  `ui/theme.lua`) al posto di quattro copie: app, fogli, Altro › Aspetto e moduli della Home di
  SimpleUI danno la stessa risposta, e l'impostazione «Colori: bianco e nero» vale ovunque.
- Release più sicura (stesso schema di LibriMela): test e pacchetto girano con un token in sola
  lettura e senza credenziali nel checkout; il job che pubblica non esegue codice del progetto,
  scarica il pacchetto già costruito e lo verifica con `sha256sum -c` prima di pubblicarlo.

### Documentazione
- Riconciliazione finale con LibriMela 4.10.10: le due direzioni di richieste chiuse o verificate
  (`LIBRIMELA_API_REQUESTS.md`, `FINALIZATION_MATRIX.md` RC-01…RC-06). Segnalazione 14 corretta da
  LibriMela 4.10.10; OTA della 0.28.0 nei due ordini con LibriMela 4.10.10, dati identici
  (`Tascabile_Final/final28`).

## [0.28.0] — 2026-12-07

Riconciliazione finale con LibriMela 4.10.9: le voci T-01…T-06 che LibriMela attribuiva a Tascabile
(`KNOWN_LIMITATIONS.md` di LibriMela, §5). Nessuna funzione nuova fuori dalla Libreria unificata.

### Libreria di LibriMela
- **Segna tutto come letto / non letto** nel menu di una serie, con una conferma, come nella scheda
  della serie (T-04). «Non letto» toglie i segni di lettura e lascia il punto in cui si è arrivati.
- **Elimina capitoli scaricati (N)…** in fondo al menu, con la conferma che dice quanti capitoli e
  quanto spazio si libera (T-04). I file importati non vengono mai toccati; letture e progressi
  restano.
- **Nome della fonte per le cartelle importate:** «File locali» nel filtro «Fonte» invece di
  «Tascabile» (T-06).
- **Data dell'ultimo capitolo** (`updated_time`) per ogni serie, per un ordine «Aggiornati» (T-05).
- **Capitoli delle serie scaricate fuori dalla Libreria:** la tendina del lettore e le statistiche di
  LibriMela li riconoscono come i capitoli delle altre serie (`describe` come `owns`, T-02).

### Interfaccia
- **Titoli lunghi interi nei fogli d'azioni di LibriMela** (T-01, LM-020): non più accorciati con
  «…»; il foglio di LibriMela li manda a capo nella sua scheda.

### Verificato
- Con LibriMela 4.10.9 nell'emulatore (`Tascabile_Final/final28`): azioni e conferme, filtro «File
  locali», «Da leggere» (T-03, già esportato come `unread`), titolo lungo, ritorno dalla lettura di
  Alfa avviata con «Riprendi» dalla Libreria (T-07, INV-061), due copie di Tascabile caricate senza
  doppia «Esplora» (INV-060 non riprodotta).

### Documentazione
- Prove della 0.27.0 nell'emulatore: OTA dall'app nei due ordini con LibriMela 4.10.8, pulizia dei
  resti di un aggiornamento, «capitolo N di M» (`RELEASE_STATUS.md`, `FINAL_TEST_REPORT.md`).
- Matrice di finalizzazione con il test nominato per ogni voce e le verifiche finali FV-01…FV-10;
  `NEXT_TASKS.md` ridotto a ciò che resta aperto.

## [0.27.0] — 2026-12-07

Chiusura delle ultime verifiche dopo la revisione esterna della 0.26.0. Nessuna funzione nuova.

### Sicurezza
- **Mai HTTPS senza verifica:** se KOReader non ha né `data/ca-bundle.crt` né i certificati di
  sistema, nessuna richiesta HTTPS parte, nemmeno verso le fonti (prima solo Network Gateway e
  aggiornamenti si fermavano). L'errore dice cosa manca. I pacchetti di KOReader includono quel file.
- **Nomi che puntano alla rete locale:** prima di ogni richiesta a una fonte, alle sue immagini o a
  GitHub il nome viene risolto; se un indirizzo è della rete locale la richiesta è bloccata. Il
  Network Gateway dell'utente non passa da questo controllo; gli indirizzi di Tailscale
  (100.64.0.0/10) restano ammessi. Resta scoperto il DNS che cambia risposta tra il controllo e la
  connessione (rebinding).
- **Copertine limitate anche in pixel:** al massimo 10000 pixel per lato e 16 milioni di pixel,
  letti dall'intestazione prima che KOReader le decodifichi.

### Corretto
- **Resti di un aggiornamento interrotto:** se KOReader si spegne mentre cancella la copia vecchia,
  all'avvio successivo `tascabile.koplugin.old` (e `.update`) vengono tolte: prima bloccavano il
  prossimo aggiornamento.

### Interfaccia
- **Avanzamento complessivo della coda:** la scheda Download mostra «capitolo 2 di 5» accanto alle
  pagine del capitolo in corso. Si azzera quando la coda si svuota; i non riusciti non contano.

### Verificato
- «Trama e dettagli» in orizzontale: trama lunga e dettagli divisi su più pagine senza righe perse o
  tagliate (`Tascabile_Final/final27`).

## [0.26.0] — 2026-12-07

Ultima release della finalizzazione: correzioni trovate nelle prove di compatibilità e nella revisione
indipendente, documentazione e report finali. Nessuna funzione nuova.

### Corretto
- **Backup sul Kindle (regressione della 0.24.0):** sul Kindle la cartella dati di KOReader è «.»,
  quindi i percorsi delle copie online sono relativi; la 0.24.0 rifiutava il backup della Libreria
  che li conteneva. Ora sono ammessi i percorsi relativi; resta vietato `..`.
- **Errori di una fonte dal Network Gateway:** i codici `UPSTREAM_*` (fonte lenta, irraggiungibile,
  pagina troppo grande) sospendono solo quella fonte, non tutto il gateway. `UPSTREAM_TOO_LARGE`,
  `TLS_INVALID` e `TLS_CA_MISSING` non mettono più il download in attesa della rete: non si
  risolverebbero da soli.
- **Certificati delle fonti:** un certificato HTTPS non valido (o i certificati di sistema mancanti)
  dà un errore chiaro subito, senza tentativi ripetuti e senza attesa della rete.
- **Gateway cambiato:** salvare un nuovo indirizzo o token del Network Gateway azzera la pausa dovuta
  agli errori del gateway precedente e riprende i download in attesa.
- **Stato del gateway:** una risposta arrivata per il gateway precedente (copertine, fonti, verifica)
  non sovrascrive più lo stato di quello nuovo.
- **Indirizzi:** gli host scritti con il punto finale (`localhost.`, `127.0.0.1.`) sono riconosciuti
  come locali. La rete `100.64.0.0/10`, bloccata dalla 0.24.0, è di nuovo ammessa: è quella di
  Tailscale, usata per raggiungere il Network Gateway.
- **Token nel file danneggiato:** quando il Network Gateway viene tolto, anche il file
  `settings.lua.corrupt` che contiene un token viene rimosso (prima solo alla sostituzione del token).
- **Titolo nel ComicInfo:** per un capitolo senza titolo vero il CBZ porta «Numero 3» invece di
  «Issue 3» (lo mostravano la Home di SimpleUI e la cronologia di KOReader). Vale per i download
  nuovi; i titoli veri non si traducono.
- **Orologio che torna indietro:** un passo indietro di meno di 60 s (sincronizzazione dell'ora) non
  fa più rileggere lo stato del Network Gateway.
- **Download:** un errore nella verifica dei file all'apertura va nel registro di KOReader invece di
  sparire.

### Verificato
- Emulatore con la 0.25.0: Paperwhite in bianco e nero, notte, orizzontale, SimpleUI 3.1.1,
  LibriMela 4.1.2 e 4.10.6 (`Tascabile_Final/compat`).
- Segnalata a LibriMela la Libreria in orizzontale (segnalazione 14).
- Revisione indipendente del codice della 0.25.0: 8 problemi trovati, tutti corretti qui sopra
  (`docs/archivio/FINAL_AUDIT.md`). 259 test, luacheck 0 avvisi.

### Documentazione
- Nuovi: `CONTRIBUTING.md`, `SECURITY.md`, modelli di issue e PR.
- Report in `docs/development/`: `FINALIZATION_MATRIX.md`, `FINAL_AUDIT.md`, `ARCHITECTURE.md`,
  `PERFORMANCE_REPORT.md`, `SECURITY_REVIEW.md`, `FINAL_TEST_REPORT.md`, `KNOWN_LIMITATIONS.md`.
- README, AGENTS, STATO, TEST, ARCHITETTURA e i documenti di stato allineati alla 0.25.0.

### Sviluppo
- Due test della coda resi deterministici (orologio fisso): fallivano di rado quando l'orologio di WSL
  tornava indietro.

## [0.25.0] — 2026-12-07

Verifica dei certificati HTTPS, diagnostica del Network Gateway e pulizia del codice. Nessuna
funzione nuova.

### Sicurezza
- **Certificati HTTPS sempre verificati:** ogni richiesta HTTPS chiede `verify = "peer"` con il
  bundle di KOReader (`data/ca-bundle.crt`) o quello di sistema. Le build di KOReader fino alla
  v2026.07 non lo facevano da sole. Senza nessun bundle, Network Gateway e aggiornamenti non
  partono (il token non viene inviato); le fonti restano come in KOReader. Provato nel runtime
  di KOReader: GitHub risponde, certificati autofirmati, scaduti o di un altro host sono rifiutati.
- Messaggi distinti per certificato non valido e certificati mancanti, per gateway e aggiornamenti.

### Corretto
- **Risposte di una configurazione superata:** una verifica del gateway o un controllo della fonte
  partiti prima di cambiare indirizzo o token non aggiornano più lo stato delle immagini.

### Migliorato
- **Verifica il Network Gateway:** se non riesce dice quale passo (server o token), cosa ha
  risposto e il codice (`UNAUTHORIZED`, `HTTP 502`…), mai il token. Mostra la versione del
  protocollo se il server la dichiara (campo facoltativo proposto in `docs/GATEWAY.md`).
- `docs/GATEWAY.md`: immagini di Read Comics Online descritte come funzionano davvero; sezione su
  verifica, capacità e risposte malformate.

### Sviluppo
- Tolte 8 funzioni mai chiamate (verificate con grep su codice, test e script).
- 4 test nuovi: 254 in tutto; luacheck senza avvisi.

## [0.24.0] — 2026-12-07

Release di sicurezza della finalizzazione, dopo una revisione dei punti in cui Tascabile legge dati
esterni (fonti, CBZ, backup, impostazioni). Nessuna funzione nuova; i rischi trovati erano bassi.

### Sicurezza
- **Indirizzi locali scritti in forme insolite:** il controllo che impedisce alle fonti di far
  scaricare indirizzi della rete locale ora rifiuta anche le forme numeriche abbreviate (`127.1`),
  intere, esadecimali e ottali, gli indirizzi multicast e la rete CGNAT `100.64.0.0/10`.
- **Backup importati:** i percorsi dei download devono essere assoluti e senza `..`; una promozione
  da lettura online a download cancella la copia di partenza solo se sta nella cache online, mai un
  file altrove indicato da un backup vecchio o estraneo.
- **CBZ con una directory centrale enorme:** oltre 8 MB l'archivio viene rifiutato prima di
  leggerla, invece di caricarla tutta in memoria.
- **«Rimuovi indirizzo e token»:** toglie il token anche dalla copia `settings.lua.corrupt` che
  resta dopo un file di impostazioni danneggiato (solo se contiene quel token).

### Sviluppo
- 4 test nuovi (indirizzi, CBZ, backup, copia danneggiata): 250 in tutto; luacheck senza avvisi.

## [0.23.0] — 2026-12-07

Prima release della finalizzazione: correzioni funzionali, affidabilità della coda, interfaccia,
prestazioni e controlli automatici. Nessuna funzione nuova.

### Corretto
- **Coda con una fonte o un gateway irraggiungibili:** le attese hanno ora un *ambito*. Senza rete si
  ferma tutto; un Network Gateway che non risponde ferma solo le fonti che lo usano; una fonte giù
  ferma solo i suoi capitoli, mentre le altre continuano a scaricare. Tentativi dopo 1, 2, 5,
  10 minuti e poi uno ogni 30, mai a raffica, anche con centinaia di capitoli in coda.
- **Tentativi contati per capitolo:** prima il contatore era della coda, e un altro download o una
  lettura lo azzeravano o lo facevano crescere. Ora ogni capitolo conta i propri; dopo 4 attese con
  il Kindle in rete il capitolo non riesce, come nella 0.22.1.
- **Cambio di gateway durante un download:** lo stato letto da un download partito con il gateway
  precedente non sovrascrive più quello del gateway appena configurato.
- **Libreria:** una serie con soltanto copie della lettura online mostra «1 in cache», come la
  schermata Download, invece di «1 scaricato».
- **Errore del gateway che non raggiunge la fonte:** il titolo è «Fonte non raggiungibile».

### Migliorato
- **Avvisi lunghi** (note di versione, orizzontale): il testo scorre dentro la scheda e «Annulla» /
  «Installa» restano sempre sullo schermo.
- **In italiano** lo stato della serie dichiarato dalla fonte (Ongoing → In corso, Completed →
  Conclusa, Hiatus → In pausa, Canceled → Interrotta) e le parole dei comics («Numeri», «6 numeri»,
  «Vai al numero», «Numero 6» al posto di «Issue 6»). Titoli e nomi restano come sono; i nomi dei
  file non cambiano.
- **Schermata Download:** «In attesa della fonte» con il nome della fonte; mentre una fonte scarica,
  le altre ferme sono indicate con l'ora del prossimo tentativo.
- **Prestazioni:** elenchi della Libreria con molte serie circa 30 volte più rapidi (chiave di
  ordinamento calcolata una volta), salvataggio della libreria più leggero.

### Verificato
- **«Riprendi» dalla Libreria di LibriMela** apre il file e il contenuto della serie premuta, anche
  con serie della stessa fonte o di fonti diverse con gli stessi id di capitolo (nuovo test). Lo
  screenshot `p46` della 0.22.0 mostrava Beta e non Alfa perché la griglia di LibriMela, ordinata per
  lettura recente, si era riordinata: non era un difetto, era sbagliata la descrizione.
- **Senza LibriMela e senza SimpleUI** Tascabile funziona da solo dal menu di KOReader: Home,
  Libreria, scheda, lettura, ritorno, Download.

### Sviluppo
- Luacheck nella CI (0 avvisi), misure del modello in `tests/bench.lua`.

## [0.22.1] — 2026-12-07

### Corretto
- **Attesa della rete con il Wi-Fi acceso:** l'attesa introdotta nella 0.22.0 vale sempre quando il
  Kindle è senza rete; con il Kindle in rete, una fonte o un gateway che restano irraggiungibili per
  4 tentativi di fila (circa 18 minuti) fanno fallire il capitolo come prima, così il resto della coda
  (anche di altre fonti) prosegue invece di restare fermo.

## [0.22.0] — 2026-12-07

Collaudo reale nell'emulatore con un Network Gateway di prova (`scripts/fake_gateway.py`: sei serie
generate, nessun contenuto reale). Le correzioni vengono dai difetti trovati durante le prove.

### Corretto
- **Coda senza rete o senza gateway:** se la rete cade, il Kindle va a riposo o il Network Gateway
  non risponde (rete, timeout, 502/503/504), i capitoli in coda non diventano più «non riusciti».
  La scheda Download mostra «In attesa della rete» o «In attesa del Network Gateway», le pagine già
  scaricate restano e la coda riparte da sola al risveglio, al ritorno della rete o dopo 1, 2, 5,
  10 minuti; «Riprova ora» la fa ripartire subito.
- **Backup con riferimenti orfani:** se il dispositivo si spegne tra il salvataggio dell'indice dei
  file e quello dei capitoli, «Crea un backup» falliva con «indice dei download del backup non
  valido». Ora il backup tralascia quei riferimenti (per la libreria sono già file mancanti) e
  riesce; anche la copia `before-restore.lua` del ripristino.
- **Server del gateway aggiornato:** se il gateway aveva detto «immagini no» per una fonte e poi
  sul server le immagini vengono attivate, alla verifica anti-bot del CDN Tascabile rilegge
  `/v1/status` una volta e scarica le tavole dal gateway, senza dover rifare «Verifica il Network
  Gateway». Lo stesso per le copertine (stato mai letto o vecchio, al più ogni 5 minuti se il
  gateway non risponde).
- **Gateway temporaneamente non disponibile:** 502, 503 e 504 senza un codice noto danno «Il Network
  Gateway è temporaneamente non disponibile (HTTP 503): riprova tra qualche minuto.»;
  `UPSTREAM_UNAVAILABLE` dice che il gateway non raggiunge la fonte. Prima: «non ha risposto
  correttamente».
- **Fonte con stato del gateway non ancora letto:** l'avviso dice «Pagine e immagini tramite il tuo
  Network Gateway, se lo permette.» invece di «immagini scaricate direttamente».

### Cambiato
- **Orientamento orizzontale:** Esplora su due colonne (ricerca e Tascabile a sinistra, fonti a
  destra), scheda della serie con copertina e pulsanti a sinistra e capitoli a destra, griglie con
  una colonna in più (cataloghi, Libreria, Home), scheda Download senza sovrapposizioni.
- **Libreria autonoma come quella unificata:** la pressione lunga su una serie ha «Riprendi», «Apri
  scheda», «Mostra le novità», «Scarica capitoli…», preferiti, raccolte, stati di lettura e
  «Rimuovi dalla libreria».

### Strumenti di sviluppo
- `scripts/fake_gateway.py` e `scripts/provagw.c`: Network Gateway di prova raggiungibile come
  `gateway.prova.test` nell'emulatore (`FAKEGW=1` in `scripts/emu-iso.sh`), con file di controllo
  per ritardo, `images: false`, 503 e pagine rovinate; con `FAKEGW_BLOCK` nessuna fonte reale è
  raggiungibile, con `FAKEGW_SLOW` le letture da Internet sono rallentate (avanzamento dell'OTA).

## [0.21.0] — 2026-12-07

### Cambiato
- **Immagini dal Network Gateway per ogni fonte che lo permette:** Tascabile usa la rotta immagini
  del gateway (`POST /v1/sources/<fonte>/image`) per ogni fonte che in `/v1/status` ha
  `images: true`, non più solo BatCave. Read Comics Online scarica così tavole e copertine (anche
  quelle su `readcomicsonline.ru/uploads/manga/…/cover/`) senza che il Kindle riceva la verifica
  anti-bot del CDN.
- **Stato del gateway sempre aggiornato:** lo stato delle immagini si rilegge a ogni «Verifica il
  Network Gateway» e «Verifica connessione» di una fonte, e prima di scaricare o aprire un capitolo
  quando ha più di 6 ore. Resta salvato tra un avvio e l'altro, legato all'indirizzo del gateway.
- **Errore chiaro solo quando serve:** «il gateway non scarica le immagini» compare solo se il
  gateway risponde `images: false` per quella fonte; se lo stato non si può leggere, il messaggio
  suggerisce di verificare il gateway. In «Fonti» la verifica dice da dove arrivano le immagini.

## [0.20.1] — 2026-12-07

### Cambiato
- **Icona download di LibriMela (4.10.1):** dentro LibriMela il pulsante Download di Esplora e della
  Libreria è il pulsante tondo di LibriMela, con la sua icona e il contatore fuori dall'icona; le
  righe e il pulsante «Scarica» usano lo stesso disegno. Con LibriMela 4.10.0 o precedente resta
  l'icona di Tascabile.

## [0.20.0] — 2026-12-07

Integrazione con LibriMela 4.10.0 (UI API 1.5): le richieste 7–12 di Tascabile ora sono usate.

### Cambiato
- **Altro › Tascabile E-Ink (richiesta 8):** con LibriMela 4.10 la riga apre direttamente le
  Impostazioni Tascabile.
- **Controlla (richiesta 7):** in Altro › Aggiornamenti la riga di Tascabile si aggiorna appena il
  controllo finisce, con l'ora del controllo e l'ultima versione.
- **Scelta attuale nei fogli di LibriMela (richiesta 12):** il segno di spunta è quello di
  LibriMela, a sinistra, invece di «✓» nel testo.
- **Arancio di LibriMela (richiesta 10):** il colore di richiamo viene dai token di LibriMela e
  compare solo quando LibriMela usa i colori.
- **Contatori (richiesta 11):** sui pulsanti tondi con un'icona di LibriMela il numero sta nel disco
  di LibriMela fuori dall'icona; il pulsante Download resta di Tascabile (LibriMela non ha quell'icona).

### Compatibilità
- Con LibriMela 4.9 o precedente, con SimpleUI o da solo, Tascabile si comporta come la 0.19.0.

## [0.19.0] — 2026-12-07

Sesta release del programma di correzioni: finestre secondarie, cataloghi e ricerca uniformi,
revisione tecnica e prove di prestazioni.

### Cambiato
- **Finestre di Tascabile al posto di quelle di KOReader (§30):** la scelta di una cartella
  (cartella dei download, importazione) e del file di backup è una pagina di Tascabile con gruppi,
  icone, pager e «Usa questa cartella». Mostra solo cartelle e i file adatti, senza i nomi nascosti.
  Licenza e componenti di terze parti si leggono a pagine con il pager comune. Il codice QR della
  serie si apre in una finestra di Tascabile o di LibriMela con l'indirizzo e «Chiudi».
- **Fogli di scelta (V-03, V-04):** il foglio ha il titolo della riga e le stesse parole del valore
  mostrato («Capitolo successivo», «Come KOReader», «Dividi in due»…). I titoli stanno su una riga:
  quelli lunghi finiscono con «…» invece di andare a capo sotto «Fine».
- **Ricerca raggruppata per fonte (§23):** lo spazio libero va alle fonti con più risultati invece di
  restare vuoto; gli errori si leggono su due righe. La ricerca in una fonte mostra il nome della
  fonte accanto al titolo.
- **Icone al posto dei simboli di testo (§23):** «↓», «✓» e «→» nei pulsanti diventano icone del
  design system o spariscono; i messaggi citano il percorso vero delle impostazioni («Altro › …» o
  «Impostazioni Tascabile › …» dentro LibriMela).
- **Copertine mancanti (V-10):** il titolo nel riquadro usa il font dei titoli dello stile (serif
  nello stile Mela e dentro LibriMela).
- **Libreria a elenco (V-11):** «105 scaricati» al posto di «Offline».
- **Testi lunghi (V-05):** la descrizione dello stile e dei colori va su due righe.
- **Aggiornamento di Tascabile (A32):** durante l'installazione la pagina Aggiornamenti mostra
  «Scaricamento di 0.19.0 · 1,2 MB di 3,4 MB · 35%», poi «Verifica e installazione».
- **Gruppi (task 8):** dentro LibriMela gli angoli dei gruppi usano il raggio di LibriMela.

### Verificato
- Prestazioni con una serie di 3000 capitoli (test automatico, senza disegno: 0–2 ms per apertura,
  cambio pagina, filtri, Vai a e ritorno dalla lettura) e con One Piece (1203 capitoli)
  nell'emulatore: circa 0,45 s fino allo schermo fermo per ogni operazione.

## [0.18.0] — 2026-12-07

Quinta release del programma di correzioni: Download Manager, Impostazioni Tascabile, Cronologia ed
Esplora secondo il mockup approvato.

### Cambiato
- **Download (§27, V-07):** in cima una scheda di stato. Dice lo stato della coda (In download, Coda
  in pausa, In attesa, Download non riusciti) e mostra il capitolo in corso o interrotto. Percentuale,
  barra e «102 di 115 pagine» compaiono solo quando le pagine sono state contate davvero: durante il
  download, oppure al momento della pausa o di un errore (le pagine già scaricate si riusano alla
  ripresa). Poi «N in attesa · N non riusciti» e i pulsanti «Riprendi coda»/«Metti in pausa» e
  «Gestisci coda» (riprova o togli i non riusciti, svuota la coda, con conferma). Durante il download
  si aggiorna solo la scheda, ogni pochi secondi, senza ridisegnare la schermata. Ogni riga della coda
  ha un'icona di stato, le pagine contate o «Non avviato», e «In pausa» o «In coda». Il numero di
  righe segue lo spazio libero. «Sul dispositivo» mostra lo spazio occupato e le serie con capitoli
  scaricati; con la sola cache «Letture online in cache (34 MB)». Accanto al titolo «297 elementi».
- **Contatore sui pulsanti tondi (V-08):** un badge piccolo nell'angolo, fuori dall'icona, al più
  «99+». Prima «294» copriva la freccia di download.
- **Impostazioni Tascabile (§28):** la prima pagina elenca le categorie. Sotto Preferenze: Lettura,
  Aspetto, Fonti, Download e archiviazione. Sotto Servizi e dati: Network Gateway, Backup e dati,
  Aggiornamenti, Informazioni. Ogni categoria ha icona e riassunto e apre una pagina con le sue
  impostazioni. Fuori da LibriMela, in cima, ci sono anche Cronologia e Download. Informazioni dice
  la versione, l'integrazione in uso (LibriMela con la UI API, SimpleUI o nessuna) e la licenza. Il
  testo di licenza e note di terze parti si apre quando è nel pacchetto installato.
- **Scelte (N-12, V-02):** «Barra di stato nei capitoli», «Colori», «Doppie pagine», «Refresh
  completo», «Spazio libero minimo», «Cache online» e «Contenuti per adulti» aprono un elenco con la
  scelta attuale spuntata, invece di cambiare al primo tocco. La spunta compare ora anche in «Cerca
  in», nei filtri del catalogo e in «File locali».
- **Gruppi divisi tra due pagine (V-09):** la pagina successiva ripete il titolo del gruppo.
- **Cronologia (§29, N-11):** due viste. «Serie»: una riga per serie, con l'ultimo capitolo letto,
  l'avanzamento e il momento; il tocco apre la scheda. «Capitoli»: ogni capitolo una volta sola, con
  «aperto 3 volte» se serve, raggruppati per giorno (Oggi, Ieri, 5 dicembre); il tocco riapre il
  capitolo, il tocco lungo apre la serie. Le sessioni salvate restano tutte.
- **Esplora (§22):** icone per Novità, Libreria di Tascabile e Cronologia. Ogni fonte dice il tipo e
  la lingua («Comics · Inglese»), con un'icona per lo stato: diretta, via Network Gateway, accesso
  limitato. Senza rete il gruppo si intitola «Fonti · sei offline».
- **Chip e pulsanti di scelta (V-01):** un'icona a freccia al posto di «▾» scritto nel testo
  (Libreria, scheda della serie negli stili Scaffale e Indice). «Recenti»/«Dal primo» senza freccia:
  il tocco inverte l'ordine.

### Corretto
- Etichette brevi dei file importati senza l'estensione («Cap. 003», non «Cap. 003.cbz»).

## [0.17.0] — 2026-12-07

Quarta release del programma di correzioni: scheda della serie, capitoli e trama secondo il mockup
approvato.

### Cambiato
- **Scheda della serie (§24):** copertina a sinistra; accanto titolo, autore, fonte e stato, il
  numero dei capitoli e dei nuovi («1.203 capitoli · 1 nuovo») e il pulsante nero «Riprendi».
  Sotto, a tutta larghezza, «In Libreria», «Scarica…» e «Trama e dettagli». La trama non occupa più
  la scheda: lo spazio va ai capitoli. Per le cartelle importate «Scarica…» diventa «Ricontrolla».
- **Elenco dei capitoli (§25, V-12):** su ogni pagina il titolo «Capitoli» con «1.203 disponibili»
  (con un filtro «1 di 1.203»; durante l'aggiornamento o dopo un errore lo dice, con «Riprova») e
  quattro capsule: il filtro attivo in nero (tocco: Tutti, Non letti, Scaricati, Nuovi), Recenti o
  Dal primo, In lettura, Vai al capitolo. Dalla seconda pagina resta in alto il titolo della serie.
- **Stati dei capitoli (§25, V-13):** «Nuovo» e il pallino del capitolo nuovo nel colore di
  richiamo; lo stato del file ha sempre icona e parola (Scaricato, In coda, In pausa, In cache,
  Non riuscito, File mancante o danneggiato, Solo online).
- **Trama e dettagli (§26, V-06):** pagine composte sulle altezze misurate. Con una trama breve i
  dati partono subito sotto; con molti dati continuano riga per riga, anche un valore più lungo di
  una pagina («Altri titoli (segue)»). In alto il titolo della serie. Numeri con il punto delle
  migliaia.
- **Colore di richiamo:** con i colori attivi (Colorsoft) l'arancione di LibriMela per i capitoli
  nuovi e le barre di avanzamento dello stile Mela; in modalità notte resta arancione. In bianco e
  nero (Paperwhite, «Colori: bianco e nero») inchiostro in grassetto.
- **Barra delle pagine** nello stile Mela: «Pagina 1 di 151».
- «Riprendi · Cap. 002» anche per i file importati con il nome della serie nell'etichetta.

### Corretto
- Cerchi degli stati dei capitoli un po' sotto il centro della riga; separatori e barre che non
  contavano nell'altezza delle pagine misurate.

Il nuovo aspetto è quello dello stile Mela, senza LibriMela e dentro LibriMela (qualsiasi versione).
Gli stili Scaffale e Indice e l'integrazione con SimpleUI tengono la loro scheda, con le nuove icone
degli stati.

## [0.16.0] — 2026-12-07

Terza release del programma di correzioni: integrazione con LibriMela 4.2–4.4.

### Aggiunto
- **Menu della serie nella Libreria di LibriMela (I-03/I-04, LibriMela 4.3+):** oltre a «Riprendi»
  e «Apri la scheda della serie», ora ci sono Mostra le novità, Scarica capitoli…, Aggiungi ai o
  Togli dai preferiti, Stato di lettura… (Da leggere, In lettura, Completati, Abbandonati),
  Raccolte… (se ne hai create) e Togli dalla Libreria (con conferma: progressi e capitoli restano).
  Non serve più aprire la Libreria di Tascabile per queste azioni.
- **Stato, avanzamento e provenienza delle serie in LibriMela:** Terminato, In lettura, In pausa
  e Da leggere; barra dell'avanzamento calcolata dai capitoli completati; Scaricato, Importato, In
  libreria, In cache o Solo online. Le serie con capitoli scaricati ma non salvate compaiono anche
  nella Libreria di LibriMela (come nel Download Manager), senza essere aggiunte alla Libreria di
  Tascabile. I fumetti delle fonti di comics finiscono nel filtro Comics.
- **Centro aggiornamenti di LibriMela (I-02, LibriMela 4.2+):** la riga «Tascabile E-Ink» dice la
  versione installata, l'esito e la data dell'ultimo controllo (Aggiornato, Aggiornamento
  disponibile, errore, senza connessione), senza fare richieste di rete.
- **Tendina dall'alto (I-01, LibriMela 4.2+)** anche sui selettori di cartelle di Tascabile
  (cartella dei download, ripristino di un backup).

### Cambiato
- **«Impostazioni Tascabile» (I-05):** dentro LibriMela la sezione «Altro» di Tascabile si chiama
  così, per non confonderla con «Altro» di LibriMela. Da solo e in SimpleUI resta «Altro».
- **Cerca di LibriMela:** «Cerca nelle fonti di Tascabile» tiene accesa la scheda Cerca (LibriMela
  4.2+).

Con LibriMela 4.1 e precedenti, con SimpleUI e senza LibriMela tutto resta come nella 0.15.0.

## [0.15.0] — 2026-12-07

Seconda release del programma di correzioni: file sul dispositivo, errori, azioni massive, offline.

### Corretto
- **Stati dei capitoli distinti (N-04/N-05):** online, in cache, scaricato, importato, in coda, in
  download, in pausa, non riuscito, file mancante, file danneggiato. Una copia temporanea della
  lettura online non è più presentata come «scaricata», e un capitolo risulta leggibile offline solo
  se il file c'è davvero (un CBZ troncato viene riconosciuto). I conteggi delle serie contano i file
  per tipo e solo quelli presenti; vengono ricontrollati sul disco a ogni apertura di Tascabile e
  della schermata Download.
- **File mancanti, danneggiati o rifiutati dal lettore (N-06):** invece di un errore generico (o di
  un nuovo download silenzioso) compare un avviso che dice cosa è successo, con le strade possibili:
  Riprova, Scarica di nuovo, Ricontrolla la cartella (serie importate), Apri comunque, Dimentica il
  file. Se il lettore non riesce ad aprire un file, Tascabile torna alla stessa pagina della serie
  con il messaggio, invece di lasciare il gestore dei file. Nessun file importato o dato di lettura
  viene cancellato da solo.
- **Azioni massive con conferme chiare (N-08):** eliminare download, svuotare la cache, svuotare la
  coda, togliere i non riusciti: la conferma dice quanti capitoli, quanto spazio si libera e cosa
  resta (letture e progressi restano sempre). «Riprova» su un capitolo della coda non riprende più
  tutta la coda in pausa.
- **Serie scaricate fuori dalla Libreria raggiungibili (N-09):** nuova schermata «Sul dispositivo»
  (da Download) con tutte le serie che hanno file: in Libreria, non in Libreria, importate, solo in
  cache. Un download non aggiunge la serie alla Libreria né ai preferiti.
- **«+ Libreria» (N-10)** apre la scelta dello stato di lettura e conferma con un avviso.
- **Avanzamento della serie (N-13)** dai capitoli completati («12 di 1.203 letti»), non dal numero
  dell'ultimo capitolo aperto.
- **Offline in tutta l'app (N-14):** senza rete i capitoli solo online sono in grigio con «Solo
  online», quelli sul dispositivo restano normali; aprire una serie salvata non chiede più di
  attivare il Wi-Fi; nessuna copertina viene richiesta senza rete (e una copertina non arrivata per
  mancanza di rete si riprova quando la rete torna). Wi-Fi acceso o spento e ripresa dalla
  sospensione aggiornano lo stato.
- **«Vai al capitolo» (N-15)** dice intervallo e numero dei capitoli («Numero da 1 a 358 · 359
  capitoli»), così un numero ripetuto o un extra non sembrano un capitolo mancante.
- Il pulsante principale di una serie senza capitoli non è più un «Nessun capitolo» che non fa
  nulla: «Ricontrolla la cartella» (serie importate) o «Carica i capitoli».

### Aggiunto
- **Download:** scheda di stato con «Riprendi coda»/«Metti in pausa» e «Gestisci coda» (riprova o
  togli i non riusciti, svuota la coda), avanzamento in pagine, spazio occupato dai file di
  Tascabile, «Mostra tutte le serie sul dispositivo»; il cestino apre «Libera spazio» (già letti,
  tutti i download, cache) con numero e spazio di ciascuna voce.
- **Menu del capitolo per stato:** Conserva sul dispositivo e Togli dalla cache (copia in cache),
  Riprova il download e Togli dalla coda (non riuscito), Scarica di nuovo e Dimentica il file (file
  mancante o danneggiato), Elimina il file importato (conferma specifica con nome e cartella del
  file originale).
- **Ricontrolla la cartella** (menu ⋯ di una serie importata): ricollega i file spostati, rinominati
  o dimenticati senza toccarli e senza perdere letture e progressi.
- Trama e dettagli: capitoli letti, scaricati, importati, in cache e file mancanti.

## [0.14.0] — 2026-12-07

Prima release del programma di correzioni dopo la revisione visiva della 0.13.0.

### Corretto
- **Capitolo sbagliato dopo «Vai a…» (N-01):** la barra del titolo della scheda era più bassa sulla
  pagina 1, e un nuovo disegno (per esempio un aggiornamento della coda) cambiava le righe per pagina
  sotto il dito: il tocco su «Capitolo 182» poteva aprire il 185. Ora ogni pagina ha lo stesso spazio,
  il titolo segue la pagina raggiunta e il tocco apre il capitolo della riga (per identificativo).
- **Totale delle pagine dei capitoli stabile (N-02):** prima «1 di 41» e poi «2 di 46» (One Piece
  «1 di 135» e «129 di 151»). Nessun capitolo saltato o ripetuto, anche cambiando filtro o ordine.
- **Ritorno dalla lettura nello stesso punto (N-03):** chiudendo un capitolo la scheda torna alla
  pagina, al filtro e al capitolo evidenziato di prima, e «indietro» porta alla schermata da cui la
  serie era stata aperta (catalogo, ricerca, Download…), invece di ripartire dalla pagina 1.
- **La coda dei download in pausa non riparte più da sola (N-07):** leggere un capitolo online la
  riprendeva tutta. Ora il capitolo da leggere si scarica da solo, anche con la coda in pausa, e la
  coda resta in pausa (anche dopo il ritorno dalla lettura e dopo un riavvio). Mettere in pausa non
  interrompe più un capitolo in preparazione per il lettore.

### Aggiunto
- **Con LibriMela 4.1.1** la riga «Tascabile» di Altro › Aggiornamenti controlla gli aggiornamenti
  di Tascabile anche con Tascabile chiuso (stessi passi di Altro › Controlla aggiornamenti, SHA-256
  verificato); anche come evento `TascabileCheckUpdates`.

### Cambiato
- Altro: «Controllo automatico» degli aggiornamenti ha un interruttore come le altre opzioni sì/no.

## [0.13.0] — 2026-12-07

### Aggiunto
- **Fogli Mela** per menu, conferme e avvisi: la scelta attuale ha una spunta, «Annulla» è a parte,
  le conferme hanno un titolo e il verbo dell'azione. A fine capitolo un foglio «Capitolo finito»
  con «Capitolo successivo», «Torna a Tascabile» e «Resta qui».
- **Trama e dettagli** in una pagina propria: trama a pagine, poi autore, stato, fonte, lingua,
  capitoli, spazio sul dispositivo, generi e altri titoli.
- **Ricerca raggruppata per fonte**, con il numero di risultati, «Mostra tutti» e «Riprova» sulla
  fonte che non ha risposto.
- **Pagina «Sei offline»** con «Riprova» e «Apri la Libreria» (i capitoli scaricati restano leggibili);
  vale anche con il Wi-Fi acceso ma senza Internet. Gli errori hanno un titolo per tipo (fonte che non
  risponde, verifica anti-bot, troppe richieste, contenuto non trovato…).
- **Download**: scheda di stato in cima con avanzamento, coda con segni per stato, pausa e ripresa,
  serie scaricate anche se non sono in libreria; la schermata si aggiorna da sola.
- **Impostazioni**: interruttori per le opzioni sì/no; Fonti in gruppi con «Attiva», lingua, dominio
  e «Verifica connessione».
- **Cronologia** sempre raggiungibile da Altro (e da Esplora dentro LibriMela).
- **Con LibriMela 4.1.0** (UI Integration API 1.3) interruttori, barre di avanzamento, stati vuoti
  ed errori, «indietro» a chevron, contatore dei download, conferme, avvisi e campi di testo sono
  quelli di LibriMela. Con LibriMela 4.0.x, alpha o senza LibriMela restano quelli di Tascabile.

### Cambiato
- **Dentro LibriMela** niente più schede Libreria · Novità · Esplora · Altro che doppiavano la barra
  di LibriMela: Esplora è la radice e le altre sezioni si aprono come pagine dal gruppo «Tascabile».
- Barra delle pagine con icone tonde (pressione lunga: prima e ultima pagina).
- Stati dei capitoli disegnati (letto, iniziato, nuovo, corrente, errore, in download, in pausa) e
  caselle di selezione disegnate, più leggibili sull'E-Ink.
- Novità: le serie non controllate hanno una riga sola con «Riprova» che ricontrolla solo quelle.
- Gli avvisi nel lettore e i dialoghi dell'aggiornamento hanno un titolo.

### Corretto
- Una schermata che va in errore mostra «Errore interno» con «Riprova» invece del messaggio Lua;
  il dettaglio resta nel registro di KOReader.
- Offline il catalogo poteva restare su «Caricamento…» se il Wi-Fi era acceso senza Internet.
- La schermata Download non si aggiornava se un'altra schermata aveva chiesto un ridisegno.
- «Annulla» nelle conferme Mela non avvisava chi aveva aperto la conferma.

## [0.12.1] — 2026-12-07

### Aggiunto
- **Con LibriMela 4.0.0-alpha.13** (UI Integration API 1.2) Tascabile costruisce titolo grande,
  sezioni, campo di ricerca, pulsanti tondi e l'Esplora (didascalia «Fonti» e gruppi) con gli
  elementi di LibriMela stesso: stesso aspetto delle schermate Altro e Cerca di LibriMela.
  Con LibriMela alpha.11–12, senza LibriMela o se un elemento manca, restano quelli di
  Tascabile (stesso aspetto).

### Corretto
- Scheda della serie: i titoli lunghi vanno su due righe invece di essere tagliati.
- Esplora: tolta la lente in alto, doppia rispetto al campo di ricerca.
- Pulsanti tondi con il fondo grigio chiaro, come quelli di LibriMela.

## [0.12.0] — 2026-12-07

Prima versione stabile della serie 0.12: comprende tutto ciò che c'era nelle 0.12.0-alpha.1–4
(integrazione con LibriMela 4 e con la sua libreria, fonte BatCave) e il nuovo **design «Mela»**.
La v0.11.1 la propone con l'aggiornamento automatico (accetta solo versioni `vX.Y.Z`).
Funziona con LibriMela 4.0.0-alpha.11 e alpha.12, con SimpleUI e da solo.

### Cambiato
- **Design «Mela»**, in stile LibriMela 4 / Apple Books, per lo stile Libreria (il predefinito)
  e dentro LibriMela, uguale con e senza LibriMela:
  - intestazione grande con titolo serif e pulsanti tondi; le sezioni Libreria · Novità ·
    Esplora · Altro in un controllo segmentato;
  - Esplora con ricerca a capsula e fonti in un gruppo arrotondato; così anche la pagina della
    fonte, Altro, Download, Novità e i collegamenti della Home;
  - scheda della serie: copertina e titolo con l'azione principale nera e Libreria · Scarica… ·
    Dettagli a fianco, trama in due righe (un tocco la apre), filtri a capsula, più capitoli in
    prima pagina.
- **Tema Mela** (i colori di LibriMela 4) predefinito. Chi usava lo stile Libreria con il tema
  Paper passa a Mela una volta sola; chi poi sceglie di nuovo Paper, o usava altri temi o stili,
  tiene la sua scelta. Libreria, progressi, download e impostazioni non cambiano.
- Download: niente più «Pagina 1 di 1» con una sola pagina.

Scaffale (B), Indice (C) e l'aspetto dentro SimpleUI non cambiano.

## [0.12.0-alpha.4] — 2026-12-06 (prova, non stabile)

Versione di prova da usare con **LibriMela 4.0.0-alpha.12**. Pubblicata come prerelease,
poi resa release normale e «latest» su GitHub (06/12) e unita a `main` (07/12).
L'aggiornamento automatico la propone a chi ha una 0.12 alpha; la v0.11.1 e le precedenti
accettano solo versioni `vX.Y.Z` e **non** la propongono: va installata a mano.

### Aggiunto
- Fornitore di LibriMela: ogni serie dice da quale fonte viene (`source`, il nome della
  fonte) e quanti capitoli nuovi ha (`new_count`, lo stesso numero della didascalia).
  LibriMela 4.0.0-alpha.12 li usa per il filtro per fonte, per «Con capitoli nuovi» e per
  distinguere serie con lo stesso titolo da fonti diverse (mai unite).

Senza LibriMela, con LibriMela spento o con SimpleUI non cambia nulla (SimpleUI ignora i
campi nuovi).

## [0.12.0-alpha.3] — 2026-12-06 (prova, non stabile)

Versione di prova da usare con **LibriMela 4.0.0-alpha.11**. Pubblicata come prerelease:
l'aggiornamento automatico delle versioni stabili non la propone.

### Aggiunto
- **Aspetto di LibriMela dentro LibriMela** (`ui/librimela.lua`, UI Integration API 1 di
  LibriMela, separata dalla Content API). Con LibriMela 4 attivo, la finestra di Tascabile:
  - ha la barra di stato di LibriMela in alto (un tocco apre il suo pannello rapido);
  - ha la barra Home · Libreria · Esplora · Cerca · Altro in basso, con accesa la scheda
    da cui si arriva;
  - ha le sezioni come schede nel titolo;
  - usa lo stile e il tema interni `librimela` (titoli serif, pulsanti a pillola, niente
    ombre; di notte l'inversione di KOReader);
  - mostra i menu come fogli d'azioni di LibriMela.
- Il fornitore passa `host_origin` (Home o Libreria di LibriMela) a `Tascabile:open`.

### Modificato
- Stili interni con `integrated = true` (SimpleUI e LibriMela): stessa scheda della serie
  compatta; in Altro «Stile senza LibriMela» / «Tema senza LibriMela».

### Corretto (revisione visiva D4.6 di LibriMela)
- Dopo un capitolo letto dentro LibriMela, la scheda della serie torna con accesa la
  scheda giusta di LibriMela (`host_origin` passa dal lettore in `Bridge.state.origin`).
- Di notte dentro LibriMela le icone non hanno più un quadrato chiaro attorno
  (`theme.screen_inverted`). Con «Notte» dal pannello rapido di LibriMela, Tascabile aperto
  si ridisegna subito (`on_refresh`, UI Integration API MINOR 1).

Senza LibriMela, con LibriMela spento o con SimpleUI non cambia nulla.

## [0.12.0-alpha.2] — 2026-12-06 (prova, non stabile)

Versione di prova da usare con **LibriMela 4.0.0-alpha.10**. Pubblicata come prerelease:
l'aggiornamento automatico delle versioni stabili non la propone.

### Aggiunto
- `describe(path)` nel fornitore per LibriMela 4.0.0-alpha.10: la tendina del lettore
  mostra serie, capitolo, fonte e copertina della serie invece del nome del file (anche per
  i capitoli letti online: il lettore annota il capitolo aperto in `Bridge.state.reading`).
  Nessuna percentuale della serie.

## [0.12.0-alpha.1] — 2026-12-06 (prova, non stabile)

Versione di prova da usare con **LibriMela 4.0.0-alpha.9**. Pubblicata come prerelease:
l'aggiornamento automatico delle versioni stabili non la propone.

### Aggiunto
- Le serie salvate compaiono anche nella Home e nella Libreria di **LibriMela 4**, che
  offre lo stesso contratto dei contenuti esterni (API 1, modulo
  `librimela/content/registry`): una voce per serie, capitoli scaricati nascosti come
  file singoli (`owns` per percorso registrato), ricerca online su richiesta. Con
  SimpleUI e LibriMela insieme il fornitore è lo stesso in entrambi.
- I capitoli letti online (cache temporanea) non compaiono più in LibriMela come file con
  nomi a codice.

### Corretto
- Aggiornamenti: le versioni di prova (`0.12.0-alpha.1`) sono riconosciute; chi usa una
  versione di prova riceverà la finale (`0.12.0`) quando sarà pubblicata.

## [0.11.1] — 2026-12-05

Correzioni di testo trovate controllando il Kindle.

### Corretto
- Dopo l'importazione di `gateway.txt` il messaggio indicava «Altro → Network Gateway →
  Verifica connessione», un percorso che non esiste: ora dice «Altro → Verifica il
  Network Gateway», come la voce reale.
- La ricerca senza fonti attive rimandava a «Altro → Fonti»: ora indica «Altro →
  Gestione delle fonti».
- `docs/GATEWAY.md`: nomi delle voci di *Altro* allineati a quelli mostrati sul Kindle.

## [0.11.0] — 2026-12-05

Home e Library di SimpleUI come unico ambiente per libri, manga e comics. Per la
Library serve una piccola estensione di SimpleUI (patch `feat/external-content`, non
inclusa in questa release); senza l'estensione tutto resta come nella v0.10.1 e il
nuovo modulo «Continua a leggere» della Home funziona comunque. Dettagli in `docs/SIMPLEUI.md`.

### Aggiunto
- **Serie di Tascabile nella Library di SimpleUI** (`ui/simpleui_library.lua`): una voce
  per serie, anche senza download, con didascalia «Cap. 181 · 30%» o «3 nuovi · …»;
  filtri Tutti · Libri · Manga · Comics e «Disponibili offline»; ricerca di libri e serie
  insieme, con la ricerca nelle fonti come riga separata; Esplora fonti, Novità,
  Download e Impostazioni dal foglio della Library. I CBZ dei capitoli registrati non
  compaiono come libri doppi (solo per percorso registrato, mai per nome).
- **Modulo «Continua a leggere: libri, manga e comics»** per la Home di SimpleUI
  (`ui/simpleui_continue.lua`, spento finché non lo aggiungi): libri e serie insieme, una
  voce per serie, stessa regola di «Continua» della scheda.
- **Ritorno alla provenienza:** una serie aperta dalla Library (o dalla Home) accende
  quella scheda nella barra; «indietro» e l'uscita dal lettore riportano lì, nella stessa
  cartella e pagina della Library.
- **Scheda della serie:** filtro dei capitoli Tutti / Non letti / Scaricati / Nuovi,
  «Dettagli» con trama e metadati, azioni secondarie compatte («In libreria ▾»,
  «Scarica ▾», «Dettagli ›»), «Vai a…».

### Cambiato
- **Novità in elenco** (copertina piccola, titolo, fonte, «N nuovi»); il tocco apre la
  scheda già filtrata sui capitoli nuovi.
- «Altri titoli» nei dettagli limitati ai primi cinque.

### Corretto
- **Lettere accentate rovinate nelle trame** («capacit�»): `html.squish` toglieva i byte
  A0/C2 da qualsiasi carattere UTF-8. Le trame già salvate si correggono quando la serie
  viene riletta dalla fonte.

### Verifiche
- 170 test automatici superati (con l'estensione reale di SimpleUI), luacheck senza
  errori; emulatore Colorsoft e Paperwhite con SimpleUI 3.1.1 + patch. Non provata sul
  Kindle vero.

## [0.10.1] — 2026-12-05

### Cambiato
- **Nuova icona di Tascabile** per la barra di SimpleUI (`icons/tascabile.svg`): un libro
  con un fumetto in copertina, ridisegnato dal riferimento scelto dall'utente, 48×48 con
  tratto 2,8 come le altre icone della barra. Al primo avvio Tascabile aggiorna la copia
  in `settings/simpleui/sui_icons/` (la sostituisce solo se è diversa).
- Provata nell'emulatore Colorsoft con SimpleUI; non ancora sul Kindle vero.

## [0.10.0] — 2026-12-05

Revisione dell'interfaccia e della logica, con e senza SimpleUI.

### Cambiato
- **«Continua» con una sola regola** in Home, scheda della serie e modulo di SimpleUI:
  «Riprendi · Cap. 181 · 10%» per un capitolo iniziato, «Leggi il successivo · Cap. 182»
  quando l'ultimo aperto è finito (nell'ordine della fonte, per ID, non numero + 1),
  «Inizia · Cap. 1» senza letture, «Sei in pari» o «Serie completata» quando non resta
  nulla. Non torna mai al capitolo 1 e non segna come letti i capitoli precedenti;
  rileggere dall'inizio è un comando a parte nel menu «…».
- **Capitoli nuovi per capitolo** (non più un contatore per serie): leggere un capitolo
  vecchio non toglie le novità, aggiornamenti ripetuti non le contano due volte, un
  capitolo tolto dalla fonte non è più «nuovo». Nuovo comando «Segna le novità come
  viste». I dati della v0.9 si convertono da soli (migrazione dei file dei capitoli).
- **Libreria:** le colonne scelte valgono anche dentro SimpleUI (la v0.9.0 ne imponeva
  3), ridotte solo se lo spazio non basta; la scelta salvata non cambia. Didascalie
  esplicite «Cap. 181 · 10%» (percentuale del capitolo, non barra della serie); sulle
  copertine solo il segno delle novità e quello «disponibile offline». Icona ↓ con il
  numero dei capitoli da scaricare per aprire la coda.
- **Barra delle pagine** nascosta quando c'è una pagina sola (Libreria, Novità,
  Cronologia, Esplora, Home B, Altro, scheda): lo spazio va al contenuto.
- **Scheda della serie:** un'azione principale evidente, accanto Scarica e Libreria; nella
  barra in alto solo «…» (eliminazione dei file e operazioni secondarie, con conferma).
  Riga «Vai al capitolo… · In lettura · Recenti/Dal primo» su ogni pagina. Stati dei
  capitoli con segno e parola, non solo col colore: ✓ letto, ◐ iniziato con %, ● nuovo,
  ○ non letto; «Scaricato», «In coda», «↓ in download», «Errore». Trama in due righe con
  «Mostra trama» (testo completo e generi).
- **Altro** in cinque gruppi: Libreria e download, Lettura, Aspetto, Modalità autonoma
  (solo dentro SimpleUI: stile e tema senza SimpleUI, senza avviso lungo), Fonti e
  manutenzione. «Colori» dice cosa fa la scelta attuale.
- **Moduli per la Home di SimpleUI:** numero e misura delle copertine dalla larghezza
  assegnata (tutta la riga, metà o meno), azioni rapide su più righe se serve, altezza
  coerente; seguono la scelta «Bianco e nero» di Tascabile e la modalità notte.
- Home: «Continua a leggere» esclude le serie segnate come completate o abbandonate
  (restano nella cronologia).

### Corretto
- Chiusura: ogni schermata si chiude una volta sola in ogni caso (indietro, X, cambio
  di scheda di SimpleUI, apertura del lettore, chiusura da fuori), con un solo
  salvataggio; i listener della coda si tolgono, i lavori di rete si annullano e nessun
  ridisegno arriva a schermate chiuse. I download in coda continuano.
- «Elimina capitoli già letti» da Altro lasciava un listener attivo.
- Altro: un titolo di sezione poteva restare da solo in fondo alla pagina; ora le pagine
  si misurano sui widget veri.
- Scheda: con l'arrivo dei dati, il cambio di ordine o un'altra altezza le pagine dei
  capitoli potevano saltarne o ripeterne qualcuno; ora restano coerenti e «Vai al
  capitolo» porta sempre alla pagina giusta.

### Verificato
- 161 test automatici con LuaJIT su Linux (nuovi: `tests/test_resume.lua` e i casi
  v0.10.0 di `test_ui_smoke.lua`); luacheck senza errori.
- Emulatore: Colorsoft con SimpleUI 3.1.1 e senza; Paperwhite senza SimpleUI (grigi) e
  con SimpleUI. Non ancora sul Kindle vero.

## [0.9.0] — 2026-12-05

### Aggiunto
- **Integrazione con SimpleUI** (automatica quando SimpleUI è attivo, con le sue API
  pubbliche):
  - Tascabile si apre **dentro le barre di SimpleUI**, con la sua scheda evidenziata,
    le sezioni come schede nella barra del titolo (Libreria · Novità · Esplora · Altro)
    e l'aspetto delle schermate di SimpleUI (copertine con ombra, badge, pulsanti,
    «Pagina 1 di N»). Niente Home: la cronologia è in Altro;
  - due **moduli per la Home di SimpleUI**: «Fumetti e manga» (serie in lettura, tocco
    per riprendere) e «Tascabile» (Cerca, Libreria, Novità, Download).
  Senza SimpleUI Tascabile resta quello di prima. Dettagli in `docs/SIMPLEUI.md`.
- Nuova icona: un volume manga con un personaggio in copertina.

### Corretto
- Libreria e Novità: con pochi titoli la griglia stava a metà schermo, ora parte
  dall'alto.

### Verificato
- 148 test offline con LuaJIT su Linux, tra cui l'integrazione con un SimpleUI simulato.
- Emulatore con SimpleUI 3.1.1 su Colorsoft e Paperwhite, e senza SimpleUI. Non ancora
  sul Kindle vero.

## [0.8.2] — 2026-12-04

### Cambiato
- **Niente più tinta seppia nell'interfaccia**: tolto il tema Sepia e resi grigi
  neutri gli altri temi, che avevano un fondo leggermente caldo, color carta (Paper
  ora ha sfondo `#EDEDED`, Bianco `#FAFAFA`, Scuro `#1E1E1E`). Resta colorato solo
  l'accento verde di Paper e Scuro. Chi aveva scelto Sepia passa a Paper. Le tavole
  non sono mai state toccate dai temi.

### Verificato
- 146 test offline con LuaJIT su Linux (come la CI); nell'emulatore Colorsoft la Home
  di Paper è grigia neutra. Non ancora sul Kindle.

## [0.8.1] — 2026-12-03

### Corretto
- I nuovi CBZ distinguono serie e capitoli omonimi. La ripresa verifica le pagine già scaricate e la cache conserva i file in apertura o in lettura.
- La libreria convalida i backup prima del ripristino. Gli errori di scrittura e di backup giornaliero vengono segnalati.
- Gli intervalli HTTP valgono anche tra sottoprocessi. Un'importazione fallita conserva la configurazione precedente del Network Gateway.
- L'aggiornamento verifica i file prima della sostituzione e conserva una copia recuperabile se il ripristino fallisce.

### Verificato
- 145 test offline, inclusi i tre stili sulle dimensioni simulate di Colorsoft e Paperwhite. Le correzioni restano da provare sul Kindle.

## [0.8.0] — 2026-11-30

### Aggiunto
- **Tre stili dell'interfaccia**, da *Altro → Aspetto → Stile*:
  - **A · Libreria**: copertine grandi, titoli con grazie, vicino ad Apple Books;
  - **B · Scaffale**: griglia a 4 colonne con i capitoli nuovi sull'angolo e scheda
    compatta, come Paperback e Mihon;
  - **C · Indice**: tipografico, bianco e nero pieno, pensato per il Paperwhite.
  Cambiano Home, scheda della serie, barra in basso, titoli, pulsanti e copertine;
  scegliere uno stile applica anche il tema e la vista della libreria proposti.
- **Colori: a colori / bianco e nero** (*Altro → Aspetto → Colori*): in bianco e nero
  anche le copertine sono in grigio. Sul Paperwhite è l'unica modalità.
- Tema **Bianco** (quello dello stile Scaffale) e libreria fino a 4 colonne.

### Verificato
- 107 test automatici, tra cui 3 stili × Colorsoft e Paperwhite × colori e bianco e
  nero: ogni schermata entra nello schermo.
- Emulatore Colorsoft: i tre stili (Home e scheda), cambio di stile da Altro,
  bianco e nero con copertine in grigio. Emulatore Paperwhite: i tre stili.
- Non ancora sul Kindle vero.

## [0.7.3] — 2026-11-30

### Aggiunto
- **Icona di Tascabile per la barra di SimpleUI** (`icons/tascabile.svg`: una tavola a
  vignette con un fumetto, 48×48 e tratto spesso come le icone della barra). Se
  SimpleUI è installato, all'avvio Tascabile la copia tra le sue icone personali
  (`settings/simpleui/sui_icons/tascabile.svg`): si sceglie in *Azioni rapide
  personalizzate → matita → Icona → tascabile*. Passi in `docs/SIMPLEUI.md`; provato
  nell'emulatore.

## [0.7.2] — 2026-11-30

### Cambiato
- **Barra di stato nascosta nei capitoli di Tascabile** (anche quella di Apple Books
  Experience, che nei CBZ mostrava testi da libro come «8 pagine alla fine del
  capitolo»): la tavola usa tutta l'altezza. Vale solo per il capitolo aperto: libri,
  altri documenti e l'impostazione globale di KOReader restano com'erano. *Altro →
  Barra di stato nei capitoli → Come KOReader* la riporta. Provato nell'emulatore con
  Apple Books e SimpleUI attivi.

## [0.7.1] — 2026-11-30

### Corretto
- La finestra "È disponibile Tascabile E-Ink …" mostrava le novità in markdown grezzo
  (titoli, asterischi, righe spezzate): ora un punto per riga, solo la versione nuova.

### Verificato
- Nell'emulatore, dalla release reale v0.7.0 su GitHub: controllo automatico
  all'apertura, conferma, download, SHA-256, sostituzione della cartella, riavvio di
  KOReader e "Hai già l'ultima versione".

## [0.7.0] — 2026-11-30

### Aggiunto
- **Aggiornamenti dal Kindle** da GitHub Releases di `DarkDragonkz/Tascabile-E-Ink`:
  controllo automatico all'apertura (al massimo una volta al giorno, solo con il Wi-Fi
  già acceso, disattivabile in *Altro → Controllo automatico*) e *Altro → Controlla
  aggiornamenti*. L'installazione chiede sempre conferma, verifica lo SHA-256 con il
  file `.sha256` della release e la versione nel pacchetto, sostituisce la cartella del
  plugin con ripristino in caso di errore e propone il riavvio di KOReader.
- SHA-256 in Lua puro (`util/sha256.lua`) e lettura delle voci ZIP (`zip.read`).

### Cambiato
- Gli ZIP delle release sono non compressi ("stored"), così il plugin li legge senza
  librerie esterne.

## [0.6.0] — 2026-11-30

### Aggiunto
- BatCave: pagine dei capitoli e copertine scaricate dal **Network Gateway** con la
  nuova rotta `POST /v1/sources/batcave/image` (aggiunta al progetto Tascabile nel
  branch `feat/gateway-images`). Il Kindle non contatta mai direttamente
  `img.batcave.biz` né `batcave.biz/uploads`, che gli rispondevano con la verifica
  anti-bot. Una sola richiesta per immagine, nessun nuovo tentativo, file controllato
  e rimosso su errore.
- "Verifica connessione" indica quali fonti del gateway scaricano anche le immagini e
  avvisa se il server va aggiornato.

### Da sapere
- Serve il gateway aggiornato e ricostruito sul server (branch `feat/gateway-images`
  del progetto Tascabile); con un gateway vecchio BatCave mostra "aggiorna e
  ricostruisci il gateway".
- Provato nell'emulatore con il gateway reale aggiornato: copertine e capitolo
  BatCave (34 pagine) nel lettore nativo. Non ancora provato sul Kindle vero.

## [0.5.2] — 2026-11-30

### Corretto
- Subito dopo l'importazione di `gateway.txt` (o dopo aver cambiato indirizzo e
  token) le schermate già aperte usavano ancora la rete diretta: BatCave mostrava
  "verifica anti-bot" anche sugli elenchi. Ora l'importazione avviene prima di
  costruire le schermate e le fonti già in uso seguono il gateway. Provato
  nell'emulatore con il gateway reale: elenchi, scheda e capitoli di BatCave arrivano
  dal gateway.

### Limite confermato (emulatore, 30/11/2026)
- Le immagini di BatCave (`img.batcave.biz`, copertine in `batcave.biz/uploads`)
  ricevono la verifica anti-bot quando le scarica KOReader: il capitolo non si apre.
  Serve una via per le immagini sul gateway (lato server).

## [0.5.1] — 2026-11-30

### Corretto
- BatCave sul Kindle: il capitolo non si apriva con l'errore generico "verifica
  anti-bot". Le pagine arrivano dal gateway, ma le **immagini** (`img.batcave.biz`)
  si scaricano direttamente e il loro server risponde al Kindle con una verifica
  anti-bot. Ora il messaggio lo dice esplicitamente. Il contratto del gateway oggi
  serve solo testo: per leggere BatCave serve una via per le immagini lato server.

## [0.5.0] — 2026-11-30

### Aggiunto
- **Fonte BatCave** (`batcave.biz`, comics in inglese), su richiesta dell'utente:
  ultimi aggiornamenti, più votati, ricerca, scheda con editore/anno/autori, capitoli
  dal JSON della pagina e pagine dall'API del lettore. Le pagine passano dal Network
  Gateway dell'utente (fonte `batcave` già nel suo registro); immagini e copertine
  dirette. Senza gateway: errore esplicito. Parser provati sulle pagine reali del
  27/10/2026 del progetto Tascabile.
- Richieste POST anche sulla rete diretta.

### Corretto
- Ricerca globale: con quattro fonti i risultati per fonte si riducono per entrare
  nello schermo.

## [0.4.1] — 2026-11-30

### Aggiunto
- **Configurazione del Network Gateway dal PC:** un file `gateway.txt` copiato in
  `koreader/settings/tascabile/` (righe `indirizzo = …` e `token = …`) viene importato
  all'apertura di Tascabile e subito eliminato, anche se non valido. Modello in
  `docs/gateway.txt.esempio`.

## [0.4.0] — 2026-11-30

### Aggiunto
- **Network Gateway (facoltativo)** per le fonti protette da Cloudflare: client del
  Tascabile Network Gateway dell'utente (`POST /v1/sources/{id}/fetch`, Bearer).
  Read Comics Online passa dal gateway per le pagine HTML quando indirizzo e token sono
  impostati in *Altro → Network Gateway*; le immagini restano dirette. Attesa fino a
  60 s, nessun nuovo tentativo, errori chiari (token, fonte non nel registro, verifica,
  pausa con `Retry-After`, limite di richieste). Il token non viene mai mostrato, né
  scritto in registri o messaggi; "Rimuovi" lo cancella anche dalla copia di
  sicurezza. Dettagli in `docs/GATEWAY.md`.
- Decoder JSON (`util/json.decode`) e richieste POST con timeout lunghi nel trasporto.

### Note
- Sul server il registro contiene oggi solo `batcave`: Read Comics Online va aggiunta
  lato server (voce proposta in `docs/GATEWAY.md`).

## [0.3.0] — 2026-11-30

Prima versione provata nell'**emulatore di KOReader** (WSL, schermi Colorsoft
1264×1680 a colori e Paperwhite 1072×1448 in bianco e nero) con dati reali di
MangaWorld. Non ancora provata sul Kindle.

### Corretto
- **Download, cestino e "Cerca titoli" non facevano nulla.** Il widget di Tascabile
  aveva un metodo `toast`: KOReader lo trattava come un messaggio effimero, apriva
  menu e finestre *sotto* Tascabile e lasciava passare il tocco. Metodo rinominato
  `notice`; i dialoghi si aprono ora dopo la fine del tocco (`ui/present`).
- **Ricerca: "table: 0x…" al posto dei risultati.** Il processo di rete restituiva
  un errore finto anche quando riusciva (`ok and err or {…}` in `network/async`).
- **Tavola tagliata in basso nel lettore:** lo zoom predefinito di KOReader è
  "larghezza pagina"; per i capitoli di Tascabile si imposta "pagina intera"
  (larghezza solo per i webtoon), se il file non ha già una preferenza.
- Contenuto delle schermate centrato in verticale con un vuoto in alto: ora parte
  dall'alto.
- Etichette a destra troncate ("MangaWor…").

### Aggiunto
- **Vai al capitolo** nella scheda della serie (lente in alto o riga "Vai al
  capitolo…"): numero esatto o il più vicino, anche testo; porta alla pagina giusta
  e segna il capitolo con ▶. Esempio provato: One Piece, 1202 capitoli, 1050 →
  pagina 18 di 135.
- **Scarica da quel capitolo:** dopo "Vai al capitolo" il menu di download offre
  5, 10 o 25 capitoli a partire da quello trovato.
- **Vai alla pagina:** un tocco sul numero "N / M" in fondo a ogni elenco chiede la
  pagina; pressione lunga su ‹ e › porta alla prima e all'ultima.
- `scripts/emulatore.sh`: prova del plugin nell'emulatore KOReader in WSL (tocchi,
  testo, screenshot) per Colorsoft, Paperwhite e Paperwhite 5.

### Rimosso
- Il flag `_sui_keep_homescreen` aggiunto nella 0.2.2: la barra di SimpleUI non
  compariva perché nelle impostazioni di SimpleUI era disattivata
  (`simpleui_bar_enabled = false`, visto nel registro e nelle impostazioni del Kindle
  il 29/11/2026). Tascabile torna a non usare parti interne di SimpleUI.

## [0.2.2] — 2026-11-29

Correzioni dalla prova sul Kindle della v0.2.1.

### Corretto
- **Tavole tagliate a metà nel lettore** dopo aver riscaricato un capitolo: il CBZ era
  giusto (la copertina in standby era corretta), ma KOReader riusava le impostazioni
  salvate per il file vecchio e la modalità a scorrimento continuo. Ora:
  - eliminando o riscaricando un capitolo si eliminano anche le impostazioni di
    KOReader di quel file (`.sdr`);
  - i capitoli si aprono **una pagina per schermata**; lo scorrimento continuo si usa
    solo per le strisce verticali (webtoon), riconosciute dalle proporzioni.
- **Barra di SimpleUI sparita dopo aver chiuso Tascabile:** Tascabile chiede a
  SimpleUI (con il suo flag `_sui_keep_homescreen`) di lasciare la Home aperta sotto,
  così riappare con la sua barra alla chiusura.

## [0.2.1] — 2026-11-29

Correzioni dalla prova sul Kindle della v0.2.0.

### Corretto
- **Non si poteva uscire da Tascabile sul Kindle** (nessun tasto Indietro): le
  schermate principali hanno ora una **X** in alto a sinistra che chiude Tascabile;
  nelle schermate interne lo stesso posto resta la freccia Indietro.

### Aggiunto
- **Eliminazione rapida dei capitoli scaricati** (i progressi restano):
  - scheda serie, icona cestino: *Già letti*, *Tutti gli scaricati*, *Seleziona
    capitoli…*; in selezione multipla il cestino elimina i selezionati;
  - Download (cestino) e Altro: *Elimina capitoli già letti* in tutte le serie, e
    svuotamento della cache della lettura online.

## [0.2.0] — 2026-11-29

Correzioni dopo la prima prova sul Kindle (capitolo MangaWorld scaricato e aperto) e
idee prese da progetti simili (`docs/archivio/PROGETTI-SIMILI.md`). Non ancora provata sul Kindle.

### Aggiunto
- **Doppie pagine divise al download:** un'immagine più larga che alta diventa due
  pagine, per i manga prima la metà destra. Decodifica, ritaglio e JPEG con le
  funzioni di KOReader; se la divisione non riesce resta l'immagine intera.
  Impostazione *Altro → Doppie pagine* (Dividi / Lascia intere).
- **Fine del capitolo:** all'ultima pagina di un capitolo di Tascabile compare
  *Capitolo successivo / Torna a Tascabile / Resta qui*, qualunque sia l'azione di
  fine documento di KOReader (anche se impostata da altri plugin). Il capitolo viene
  segnato come letto. Impostazione *Altro → Fine del capitolo*.
- **Passaggio al capitolo successivo dentro lo stesso lettore** (`switchDocument`),
  senza chiudere e riaprire KOReader.
- **Modalità notte di KOReader:** Tascabile usa il tema Scuro con i colori già
  invertiti, così appare scuro (prima tornava chiaro) e le icone non hanno riquadri.

### Modificato
- Documentazione: zoom sulle vignette di KOReader (pressione lunga) e plugin di terzi
  per la lettura vignetta per vignetta; convivenza con *Apple Books Experience*;
  regole su aggiornamenti (solo Release con hash) ed estensioni (solo JSON).

## [0.1.0] — 2026-11-28

Prima milestone installabile (non ancora provata sul Kindle).

### Aggiunto
- Plugin KOReader `tascabile.koplugin` con voce nel menu ☰ e azioni per gesture.
- Interfaccia: Home (Continua a leggere, accessi rapidi), Libreria (griglia/elenco,
  filtri, ordinamenti, raccolte), Esplora (ricerca globale, fonti, cataloghi, filtri),
  scheda serie, Download, Aggiornamenti, Cronologia, Fonti, Altro (impostazioni).
- Temi Paper, Sepia, High Contrast, Scuro.
- Fonti MangaWorld (nuovi parser HTML per `mangaworld.me`), WeebCentral e
  Read Comics Online (bloccata da Cloudflare: errore esplicito).
- Lettura con il motore di KOReader su CBZ: direzione manga, ripresa della pagina,
  progressi, capitolo successivo/precedente.
- Download in CBZ verificati (CRC), coda persistente con pausa/ripresa, cache per la
  lettura online, importazione di CBZ/CBR/PDF locali.
- Persistenza atomica con backup, migrazioni, ripristino, esportazione JSON.
- 68 test offline e simulati, controllo sintattico, pacchetto ZIP riproducibile, CI.
