# Risultati dei test · design «Mela»

## 0.22.1 (07/12/2026) · limite dell'attesa della rete con il dispositivo in rete

Notato durante l'ordine di aggiornamento della 0.22.0, guardando un profilo con 297 capitoli in coda
(coda in pausa) di fonti non raggiungibili: ripresa la coda con il Wi-Fi acceso, l'attesa della
0.22.0 l'avrebbe tenuta ferma finché la fonte non tornava, anche per i capitoli di altre fonti.
Analisi del codice, non osservato nell'emulatore.

| Prova | Risultato |
|---|---|
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 240 superati, 0 falliti |
| Test «coda: con il dispositivo in rete una fonte irraggiungibile…» | In rete: 4 attese, al quinto errore il capitolo è «non riuscito» e parte il seguente. Senza rete: attese senza limite, nessun capitolo «non riuscito» |

Le attese durano minuti (1, 2, 5, 10): nell'emulatore non è stata ripetuta l'intera sequenza, coperta
dal test automatico.

## 0.22.0 (07/12/2026) · collaudo reale nell'emulatore con un Network Gateway di prova

### Ambiente

- KOReader per PC (emulatore isolato, `scripts/emu-iso.sh`), Colorsoft 1272×1696, LibriMela 4.10.1.
  Profilo `dl` (copia della libreria di prova) per le prove 1–7 e 9, profilo `upd21a` per l'OTA.
- **Network Gateway di prova** (`scripts/fake_gateway.py`, `FAKEGW=1`): HTTPS su
  `gateway.prova.test:8443` con una CA di prova, stesso protocollo del gateway vero (`/v1/status`,
  `/v1/sources/<fonte>/fetch`, `/v1/sources/<fonte>/image`), sei serie «Alfa … Zeta di prova» da 6
  numeri di 8 pagine generate al volo, 1,5 s di ritardo per pagina. `cdn.readcomicsonline.ru` e
  `readcomicsonline.ru` risolvono sul server di prova, che risponde come la verifica anti-bot
  (403 `cf-mitigated: challenge`); con `FAKEGW_BLOCK` ogni altro host tranne GitHub non si risolve.
  Nessuna richiesta alle fonti reali, nessun contenuto reale, mai il gateway vero né il suo token.
- Screenshot in `D:\Documents\Tascabile_Overhaul\40_prove` (`p00`–`p85`, `r00`–`r10`), raccolti in
  `Tascabile_0.22.0_Visual_Review.zip` con `INDEX.md`.

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 86 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 239 superati, 0 falliti |
| `python3 scripts/package.py` | `tascabile-e-ink-v0.22.0.zip`, 106 file |

Test nuovi: coda in attesa della rete o del gateway e ripartenza (`test_downloads`); copertine con
stato non letto o vecchio (`test_gateway_images`); stato «immagini no» recente ma server aggiornato
(`test_gateway_images`); 502/503/504 e `UPSTREAM_UNAVAILABLE` (`test_gateway`); backup con riferimenti
orfani (`test_storage`); pressione lunga della Libreria autonoma, Esplora, Download, Libreria, catalogo
e scheda serie in orizzontale (`test_ui_smoke`).

### Emulatore

| # | Prova | Esito | Screenshot |
|---|---|---|---|
| 1 | **Download Manager durante download veri** (contenuti di prova dal gateway): «Scarica… › Tutti (6)» di Alfa, scheda «In download» con numero, pagine e percentuale aggiornate dal vivo (4 di 8 pagine 50% → 5 di 8 62%), coda con stati, «Metti in pausa», «Riprendi coda» | **Superata** | `p04`–`p10`, `p18`, `p19` |
| 2 | **Coda sospesa durante la lettura online** (N-07): coda in pausa con Beta #4 e #6; lettura online di Beta #5: il server riceve solo le pagine del #5, la coda resta in pausa con gli stessi capitoli | **Superata** | `p19`–`p22` |
| 3 | **Sospensione, risveglio, riconnessione**: Beta #4 in download, gateway fermato, F2 (riposo) e risveglio. **Difetto trovato:** il capitolo diventava «non riuscito». **Corretto:** «In attesa del Network Gateway», 6 di 8 pagine conservate, «Riprova ora»; riacceso il server, il capitolo riprende dalla pagina 7 e parte il #6 | **Superata dopo la correzione** | `p23`–`p26` |
| 4 | **File mancanti o danneggiati**: Alfa #3 cancellato («File mancante»), Alfa #2 troncato («File danneggiato», con il motivo nel foglio); «Scarica di nuovo» riscarica dal gateway, il capitolo si apre e i progressi restano | **Superata** | `p27`–`p35` |
| 5 | **Ritorno dalla lettura avviata da LibriMela**: da Tascabile torna alla scheda (`p17`); dalla Home di LibriMela (scheda Beta nella Home → lettura → ritorno alla scheda nella Home, `p40`–`p43`); dalla Libreria di LibriMela (`p44`–`p45`: Alfa); «Riprendi» dalla pressione lunga della Libreria apre la lettura (`p46`: **Beta**, non Alfa — la griglia di LibriMela, ordinata per lettura recente, dopo la lettura di Alfa ha spostato Beta nella cella premuta; verificato e documentato in FINALIZATION_MATRIX FIN-001); il ritorno da **Alfa** con «Riprendi» è rifatto nella 0.28.0 (`Tascabile_Final/final28/r16`–`r23`, T-07) e il ritorno porta alla scheda, poi indietro alla griglia com'era (design N-03 approvato) | **Superata** | `p17`, `p38`–`p46` |
| 6 | **Libreria unificata e autonoma**: la Libreria autonoma (Esplora › Libreria di Tascabile) resta; la pressione lunga **ora** ha le stesse azioni della unificata (prima solo stati e rimozione) | **Superata dopo la correzione** | `p47`, `p48` |
| 7 | **Orientamento orizzontale** (`fm_rotation_mode = 1`): Home, Esplora, Libreria, pagina della fonte, catalogo, scheda serie, Trama e dettagli, Impostazioni, Download. **Difetti trovati:** scheda serie con una sola riga di capitoli (`r04`), Esplora fuori schermo, griglie a 3 colonne, scheda Download sovrapposta. **Corretti** (Esplora a due colonne, scheda serie affiancata, griglie a 4 colonne). La scheda Download in orizzontale entra; il suo screenshot non è incluso perché mostrava una copertina reale del profilo | **Superata dopo le correzioni** | `r00`–`r10` |
| 8a | **Backup e ripristino**: «Crea un backup» → file in `Tascabile/`; Alfa tolta dalla libreria; «Ripristina un backup» → scelta del file → conferma → «Backup ripristinato.», Alfa di nuovo «In Libreria» e «In lettura», `before-restore.lua` creato. **Difetto trovato:** con riferimenti orfani il backup falliva («indice dei download del backup non valido», `p51` prima della correzione non conservato). **Corretto** | **Superata dopo la correzione** | `p50`–`p57` |
| 8b | **Aggiornamento OTA con avanzamento**: Tascabile 0.20.1 dalla release con LibriMela 4.10.1 (profilo `upd21a`), «Controlla aggiornamenti» → 0.21.0 da GitHub con le note → «Installa»; scaricamento limitato a 40 kB/s (`FAKEGW_SLOW`) per vederlo: «Scaricamento di 0.21.0 · 160 kB di 821 kB · 19%» → «717 kB di 821 kB · 87%» → «Aggiornamento installato (SHA-256 verificato)» → Riavvia → «Versione installata 0.21.0». Dati del profilo identici prima e dopo (9 serie, 24 file capitoli, 419 CBZ) | **Superata** | `p60`–`p66` |
| 9 | **Capacità del Network Gateway**: «Verifica il Network Gateway» con `images: true` (`p71`) e `images: false` (`p72`, «il gateway non scarica le immagini»); lettura online di Gamma con `images: false` → messaggio chiaro, una sola richiesta al CDN (`p74`). **Difetto trovato:** riattivate le immagini sul server, Tascabile restava sullo stato vecchio (`p75`). **Corretto:** rilegge `/v1/status` e il capitolo si apre dal gateway (`p76`, `p77`). Server in 503: messaggio chiaro nella verifica (`p78`) e in «Fonti › Verifica connessione» (`p81`, prima: «non ha risposto correttamente»); server spento: «Network Gateway non raggiungibile» (`p82`, `p83`) e catalogo con «Network Gateway non disponibile» e «Riprova» (`p84`); server riacceso: «Riprova» carica il catalogo (`p85`). Pagina Fonti con lo stato delle immagini per fonte (`p80`) | **Superata dopo le correzioni** | `p70`–`p85` |

### Non eseguibili da qui

- **Kindle vero:** refresh E-Ink reale, velocità, Wi-Fi vero che cade, sospensione con lo schermo di
  KOReader del Kindle. Nell'emulatore la rete «cade» fermando il gateway di prova; il riposo è F2.
- **Riavvio dopo l'OTA:** nell'emulatore «Riavvia» chiude KOReader (lo script di avvio non lo
  rilancia); riaperto a mano, la versione è quella nuova. Sul Kindle KOReader si riavvia da solo.
- **Fonti reali e gateway vero:** non usati nelle prove (nessun download di contenuti reali; indirizzo
  e token del gateway restano nel profilo dell'utente). Il gateway di prova riproduce il protocollo;
  il gateway vero l'ha confermato l'utente con la 0.21.0.
- **LibriMela in orizzontale:** la schermata Altro di LibriMela esce dallo schermo (`r05`). È di
  LibriMela, che non va modificato da qui: segnalato in `LIBRIMELA_API_REQUESTS.md`.

## 0.21.0 (07/12/2026) · immagini dal gateway per ogni fonte con `images: true`

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 86 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 233 superati, 0 falliti |

Test nuovi (`tests/test_gateway_images.lua`, gateway e fonte finti, nessuna rete):
- `images: true` per Read Comics Online: il worker legge `/v1/status` una volta e scarica ogni
  tavola con `POST /v1/sources/readcomicsonline/image`, mai direttamente dal CDN; con uno stato
  recente non lo rilegge.
- `images: false`: download diretto e, se arriva la verifica anti-bot, il messaggio «il gateway non
  scarica le immagini» con l'host del CDN; lo stato letto torna alla coda e viene salvato.
- Stato vecchio (oltre 6 ore): riletto prima del capitolo; se il gateway non risponde resta quello
  salvato. Senza stato: Read Comics Online diretto, BatCave dal gateway; fonte disattivata sul
  gateway: diretto.
- `Context`: «Verifica» salva `gateway_images` con indirizzo e ora, mai il token; le copertine su
  `cdn.readcomicsonline.ru` e `readcomicsonline.ru` passano dal gateway; lo stato si ricarica dopo
  `reload_gateway` e si ignora se l'indirizzo del gateway è cambiato.

Non provato: il gateway reale dall'emulatore (l'indirizzo e il token non escono dal profilo
dell'utente; nessun download reale dalle fonti). La rotta è stata provata dal server, come riporta
la richiesta.

## 0.20.1 (07/12/2026) · icona download di LibriMela 4.10.1

| Prova | Risultato |
|---|---|
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 229 superati, 0 falliti |
| Test «LibriMela 4.10.1…» | Senza `iconFile` pulsante e icona di Tascabile; con `iconFile("download")` il `roundButton` di LibriMela con `count` e `badge_outside`, e `C.icon("download")` usa il file di LibriMela solo nello stile LibriMela; un `iconFile` che va in errore lascia quella di Tascabile |
| Emulatore, LibriMela 4.10.1, profilo `f20` | Esplora: pulsante Download di LibriMela con «99+» fuori dall'icona (`z00`); Impostazioni Tascabile: riga «Download e archiviazione» con la stessa icona (`z01`); Libreria di Tascabile (`z02`). Screenshot in `D:\Documents\Tascabile_Overhaul\31_lm4101` |


## 0.20.0 (07/12/2026) · LibriMela 4.10.0, UI API 1.5 (richieste 7, 8, 10–12)

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 228 superati, 0 falliti |

Test nuovi (`test_ui_smoke`):
- «UI API 1.5…»: con `MINOR = 5` la voce «✓ Titolo» arriva al foglio di LibriMela come «Titolo» con
  `checked = true` e la sua azione; il colore di richiamo viene da `colors.highlight` e sparisce con
  `highlight_on = false`; `roundButton` riceve `count = 294` e `badge_outside = true` per «cerca»,
  mentre «download» resta di Tascabile. Con `MINOR = 4` tutto come prima.
- «Richieste 7 e 8…»: `onTascabileCheckUpdates(done)` chiama `done` una volta, dopo la risposta e con
  lo stato già salvato; senza `done` come prima. `onTascabileOpenSettings` apre la radice delle
  impostazioni sulla finestra aperta, o apre Tascabile su Esplora e poi le impostazioni.

### Emulatore (codice di `main`, LibriMela 4.10.0)

Profilo `f20` (copia di `f19`). Screenshot in `D:\Documents\Tascabile_Overhaul\29_lm410`.

| Prova | Esito | Screenshot |
|---|---|---|
| Altro di LibriMela | Riga «Tascabile E-Ink» nel gruppo Lettura | `x00` |
| Tocco su «Tascabile E-Ink» | Si apre «Impostazioni Tascabile», scheda Esplora accesa | `x01` |
| Libreria di Tascabile › chip «Tutti» | Foglio di LibriMela «Mostra» con la spunta di LibriMela a sinistra di «Tutti» | `x02` |
| Altro › Aggiornamenti › Tascabile › Controlla | Prima «ultima 0.17.0 · controllo oggi 16:22» (dato vecchio del profilo); a controllo finito la riga dice subito «Aggiornato · controllo oggi 18:03» insieme a «Hai già l'ultima versione (0.19.0)» | `x03`, `x04` |

Non provato nell'emulatore: il contatore nel disco di LibriMela (nessun pulsante con un'icona di
LibriMela ha un contatore oggi; solo test automatici).


## 0.19.0 (07/12/2026) · finestre di Tascabile, icone, prestazioni (§23, §30, §31, V-03…V-05, V-10, V-11, A32, task 8)

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 85 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 226 superati, 0 falliti |
| `python3 scripts/package.py` | zip con 106 file, compresi `files.lua`, `textpage.lua`, LICENSE e THIRD_PARTY_NOTICES; nessun test, `.git` o token |

Test nuovi (`test_ui_smoke`):
- «V-03, V-04…»: le scelte di Doppie pagine, Fine del capitolo, Barra di stato, Colori, Refresh e
  Contenuti per adulti usano le stesse parole della riga; i titoli delle finestre coincidono con le
  righe; i sottotitoli lunghi vanno su due righe.
- «V-10, V-11…»: la copertina segnaposto usa il carattere dei titoli; la colonna di destra della
  Libreria dice «N scaricati», «1 scaricato», «N issue scaricati» o «Scaricata».
- «§23: la ricerca per fonte…»: ogni fonte con risultati ha almeno una riga, quelle in più si
  dividono a turno; gli errori vanno su due righe.
- «§30: cartelle, file, testo e QR…»: scelta di una cartella e di un file di backup con la schermata
  `Files` (cartella superiore, file filtrati, «Usa questa cartella»), testo lungo a pagine
  (`TextPage`), QR in una finestra di Tascabile con «Chiudi».
- «§31: prestazioni con una serie di 3000 capitoli…»: apertura, pagine, filtri, «Vai al capitolo» e
  ritorno dalla lettura in 0–2 ms senza disegno.
- «§23: nessun simbolo di testo…»: nessuna stringa dell'interfaccia contiene ↓ → ↻ ▾ ⟳ ⚠ (tranne
  «A → Z»).
- «A32…»: durante un aggiornamento la pagina Aggiornamenti mostra «Scaricamento di 0.19.0»,
  «1,2 MB di 3,4 MB» e «35%», poi «Verifica e installazione»; il timer si ferma a fine lavoro.
- «Task 8…»: gruppi con il raggio delle schede di LibriMela (`lengths.radius_card`), quello di
  Tascabile senza LibriMela o con un valore non valido.
- «§30: i messaggi citano il percorso giusto…»: «Impostazioni Tascabile › …» dentro LibriMela,
  «Altro › …» senza.

### Emulatore (codice del ramo)

Screenshot in `D:\Documents\Tascabile_Overhaul\26_finestre`. Profili: `f19` (copia di `dm18`,
LibriMela 4.7.0), `dm18p` (Paperwhite in grigio), `sa` (senza LibriMela), `sui` (SimpleUI 3.1.1,
LibriMela disattivato, interfaccia inglese).

| Prova | Esito | Screenshot |
|---|---|---|
| Informazioni › Licenza (notte) | Testo della AGPL in una pagina di Tascabile con «Pagina 1 di N»; la pagina 2 continua | `w01n`, `w02n` |
| Download e archiviazione › Cartella dei download (notte) | Schermata `Files` con «Posizione», «Cartella superiore», cartelle e «Usa questa cartella»; la cartella superiore ha più pagine | `w03n`–`w05n` |
| Lettura, «Fine del capitolo» (notte) | Finestra di LibriMela con «Capitolo successivo» / «Come KOReader», le stesse parole della riga | `w06n`, `w07n` |
| Aspetto, «Stile senza LibriMela» (notte) | Titolo e voci corti, sottotitolo su due righe | `w08n`–`w10n`, `w11` |
| Libreria di Tascabile | Copertine segnaposto con il carattere dei titoli; elenco con «105 scaricati»; gruppi con il raggio di LibriMela | `w12`–`w14` |
| Scheda di One Piece (1203 capitoli) | Pulsanti quadrati con icone, «Leggi» senza freccia; menu «…» | `w15`, `w16` |
| QR della pagina della serie | Finestra di Tascabile con il codice e «Chiudi» | `w17` |
| Capitoli: ultima pagina, filtri, «Vai al capitolo» | Pager, chip e casella numerica funzionano | `w18`–`w22` |
| Fonti, verifica | Icona di avvertimento al posto di «⚠»; esito della verifica per intero su tre righe | `w23`–`w25` |
| Paperwhite in grigio | Impostazioni e Libreria leggibili | `p00`, `p01` |
| Senza LibriMela | Altro, Aspetto, finestra locale con la spunta, Libreria vuota con il percorso «Altro › Download e archiviazione» | `a00`–`a03` |
| SimpleUI 3.1.1 | Tascabile si apre, Altro, impostazioni e finestre locali leggibili | `u00`–`u08` |
| LibriMela 4.9.2 (uscita durante il lavoro), profilo `f19lm49` | Home, Esplora, Informazioni («LibriMela · UI API 1.4»), Libreria di Tascabile; nessun errore nel log | `27_lm492\m00`–`m03` |

Tempi nell'emulatore (One Piece, 1203 capitoli, dal tocco allo schermo fermo, misurati con catture
dello schermo su PC): apertura, pagina successiva, ultima pagina, filtro, ordine, «Vai al capitolo»
e indietro circa 0,2 s al primo cambiamento e 0,45 s allo schermo fermo. Non sono tempi del Kindle.

### Non provato nell'emulatore

- Orientamento orizzontale.
- Avanzamento dell'aggiornamento (A32) durante un aggiornamento vero: solo test automatici; la
  pagina viene vista dopo l'aggiornamento (RELEASE_STATUS).
- Download reali dalle fonti: solo test automatici.

## 0.18.0 (07/12/2026) · Download Manager, Impostazioni, Cronologia, Esplora (§22, §27–§29, N-11, N-12, V-01, V-02, V-07…V-09)

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 83 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 217 superati, 0 falliti |

Test nuovi:
- «coda §27» (`test_downloads`). Senza file di avanzamento nessun numero. Con il file, `focus`
  restituisce 102 di 115. La pausa le ricorda sul capitolo, che resta in coda; il capitolo mai avviato
  non ne ha. Il dato sopravvive al riavvio, e anche un errore ricorda le pagine contate fino allora.
- «UI §27: l'avanzamento aggiorna solo la scheda di stato». Con 10 di 40 pagine: «25%» e
  «10 di 40 pagine». Con 20 di 40, al giro del timer la scheda dice «50%», senza ricostruire la
  schermata (`rebuild` mai chiamato) e ridisegnando una zona. Senza pagine nuove non si ridisegna
  nulla.
- «UI: download in coda, pausa e ripresa». Mostra «2 elementi», «Coda in pausa», «2 in attesa» e
  «Non avviato», senza nessuna percentuale. Con pagine ricordate: «88%» (per difetto),
  «102 di 115 pagine», «In pausa» e «In coda».
- «LibriMela 1.3…»: con un contatore il pulsante tondo è di Tascabile e più largo dell'icona; senza,
  quello di LibriMela.
- «impostazioni, temi e gestione fonti». La prima pagina ha le categorie e una categoria apre la sua
  pagina. Il primo tocco su «Barra di stato nei capitoli» non cambia nulla: apre la scelta (N-12).
- «Altro: gruppi…». Per tre misure dello schermo, con e senza SimpleUI, controlla ogni pagina: la
  prima e ciascuna categoria. Nessun titolo resta isolato in fondo e nessuna pagina è troppo alta.
  «Modalità autonoma» compare solo in SimpleUI. Un gruppo diviso ripete il titolo (V-09).
- «§29, N-11». Le sessioni A, B, A danno una riga per serie e due capitoli, il primo «aperto 2 volte».
  Le etichette dei giorni sono Oggi, Ieri, «2 dicembre» e «1 marzo 2025». La vista Capitoli mostra
  «OGGI». Le tre sessioni restano salvate e il tocco sulla serie apre la scheda.
- «V-01, V-02»: nessun «▾» nella Libreria, l'icona `down.svg` è disegnata, e «Cerca in» ha una sola
  voce spuntata.
- «§22». Sorgenti con «Manga · Italiano» e l'icona `explore`. Con lo stato di rete forzato a offline
  il titolo è «Fonti · sei offline». Le righe di Tascabile hanno le icone.
- `Resume.short_label` toglie l'estensione dei file importati.

### Emulatore (codice del ramo)

Screenshot in `D:\Documents\Tascabile_Overhaul\21_download`, `22_impostazioni`, `23_cronologia`,
`24_esplora`. Profili nuovi: `dm18` è una copia di `upd17a` (LibriMela 4.7.0 e una coda di 297
capitoli in pausa, 3 non riusciti), poi `dm18n` (notte) e `dm18p` (Paperwhite,
`color_rendering = false`); `sa` è senza LibriMela.

| Prova | Esito | Screenshot |
|---|---|---|
| Esplora con 297 elementi in coda | Prima il badge «294» copriva la freccia; ora c'è «99+» nell'angolo | `d00` (prima), `d01` |
| Download dentro LibriMela 4.7 | «297 elementi»; «Coda in pausa · 294 in attesa · 3 non riusciti»; «Riprendi coda»/«Gestisci coda»; righe con ⚠ ed errore; «Pagina 1 di 99»; «Sul dispositivo · Spazio occupato: 1,9 GB» | `d02` |
| Gestisci coda | Riprova i non riusciti (3), Togli i non riusciti (3), Svuota la coda (297) | `d03` |
| Notte, Paperwhite in grigio | Notte corretta; in grigio il collegamento è nero grassetto | `d04`, `d05` |
| Senza LibriMela, coda vuota | «Nessun download in corso» con il suggerimento una volta sola; «Letture online in cache (34 MB)» invece di «(0)» | `d06`, `d07` |
| Impostazioni Tascabile (LibriMela 4.7) | Come il mockup 04: Preferenze e Servizi e dati con icone e riassunti | `s00` |
| Lettura, «Barra di stato nei capitoli» | Il tocco apre la scelta con «✓ Nascosta» | `s01`, `s02` |
| Aspetto, Informazioni | «Modalità autonoma» con stile e tema; «Integrazione: LibriMela · UI API 1.4» | `s03`, `s04` |
| Altro senza LibriMela | Libreria (Cronologia, Download) in cima; la pagina 2 ripete «SERVIZI E DATI» | `s05`, `s06` |
| Cronologia | Serie con «Ultimo: Cap. 300 · 5% · oggi 15:37»; Capitoli per giorno con «aperto 2 volte» | `h00`, `h01` |
| Esplora | Icone di Novità, Libreria, Cronologia; «Manga · Italiano», «Comics · Inglese»; ⚠ per le fonti limitate | `e00` |
| Libreria di Tascabile | Chip «Tutti» e «Ultima lettura» con l'icona a freccia | `e01` |
| Notte | Esplora, Impostazioni e Cronologia leggibili, icone chiare | `e02`, `s07`, `h02` |

Durante la prova un tocco ha cambiato per errore «Torna a Tascabile dopo la lettura» nel profilo
`dm18`; il valore è stato rimesso come prima nella stessa sessione (`s02`).

### Non provato nell'emulatore

- La scheda di stato durante un download vero (percentuale che sale da sola), per non scaricare
  capitoli dalle fonti: provata con i test automatici (timer, ridisegno di una zona).
- Il testo di licenza da Informazioni. Si apre solo quando `LICENSE` è nella cartella del plugin,
  cioè nel pacchetto della release; nel ramo sincronizzato manca, quindi la riga è senza freccia.
  Da provare dopo l'aggiornamento.
- Stili Scaffale e Indice con i pulsanti a freccia: solo test automatici.

## 0.17.0 (07/12/2026) · scheda della serie, capitoli e trama (§24–§26, V-06, V-12, V-13)

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 83 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 212 superati, 0 falliti |

Test nuovi:
- «§25: scheda Mela come il mockup»: niente trama nella scheda; ci sono «Capitoli», «disponibili» e
  «Vai al capitolo»; nessun «▾». Dalla pagina 2 restano il titolo della serie e «Capitoli», e le
  pagine 2 e 3 hanno lo stesso numero di righe. «Trama e dettagli» apre la trama con il titolo.
- «§26: trama breve e molti dati»: ogni pagina resta entro l'altezza; con una trama breve i dati
  partono subito sotto; «Altri titoli» è nell'ultima pagina.
- «Colore di richiamo»: arancione solo a colori, già invertito in modalità notte; niente colore con
  High Contrast e in bianco e nero. `C.tint` senza colore restituisce il widget com'è. Separatore
  delle migliaia.
- Icone degli stati (`offline`, `download`) e `Resume.short_label` dopo il nome della serie.

Lo stub di KOReader usato nei test misurava i `FrameContainer` con `width` e `height`. Il vero
KOReader invece li misura dal contenuto (`framecontainer.lua` dell'emulatore). Con lo stub corretto
sono emersi tre difetti reali, ora corretti:
- i cerchi degli stati erano alti 0 px, quindi disegnati sotto il centro della riga e non colorabili;
- i pulsanti tondi erano 4 px più larghi;
- `C.box` (separatori e barre) era alto 0 px nelle misure.

### Emulatore (codice del ramo)

Screenshot in `D:\Documents\Tascabile_Overhaul\18_scheda` e `19_lm47`.

| Prova | Esito | Screenshot |
|---|---|---|
| Scheda di One Piece dentro LibriMela 4.4.0, Colorsoft | Come il mockup: «1.203 capitoli · 1 nuovo» e «Nuovo» in arancione, le capsule, «Capitoli · 1.203 disponibili» e i segmenti | `p07` (prima della correzione del pallino), `p08` |
| Pallino del capitolo nuovo | Prima era nero e sotto il centro: il cerchio era alto 0 px e `C.tint` lo saltava (verificato con il log). Ora è arancione e centrato | `p07`, `p08` |
| Pagina 2 | Titolo «One Piece» in alto, «Capitoli» e segmenti, 7 righe, «Pagina 2 di 173» | `p09` |
| Trama e dettagli | Trama breve con «Autore» subito sotto, poi i dati su due pagine; «Altri titoli» intero | `p10`–`p12` |
| Modalità notte (profilo `upd16n`, copia) | Tema scuro; l'arancione resta arancione | `p13_notte` |
| Bianco e nero (profilo `upd16p`, Paperwhite, `color_rendering = false`) | Conteggio e «Nuovo» in nero grassetto, pallino nero pieno | `p14_paperwhite` |
| Senza LibriMela (profilo `upd16s`, plugin disattivato) | Stessa scheda; la barra delle pagine ora dice «Pagina 1 di 151» anche qui | `p21_standalone` |
| Serie locale (copia di profilo con i percorsi cambiati) | «Ricontrolla la cartella» con due sole capsule, senza doppione. Dopo il tocco: 2 capitoli e «File danneggiato» con l'icona ⚠ | `p24_locale`, `p25_locale` |
| LibriMela **4.7.0** (pacchetto della release, `sha256sum -c` OK) | La Home mostra «Cap. 002»; la scheda è uguale; il filtro «Nuovi» è in nero con «1 di 1.203» | `19_lm47/q00`–`q03` |

### Non provato nell'emulatore

- Stili Scaffale e Indice e integrazione SimpleUI dopo il cambio delle icone: solo test automatici.
- Una serie con un errore della fonte («… · Riprova» nella riga «Capitoli»): verificato solo nel codice.

## 0.16.0 (07/12/2026) · integrazione con LibriMela 4.2–4.4 (I-01…I-06, §18, §21)

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 83 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 209 superati, 0 falliti |

Test nuovi: Content API 1.1 (voci con `status`, `progress`, `storage`; serie scaricata fuori dalla
libreria elencata e di Tascabile senza essere aggiunta; nessuna riga 1.0 per LibriMela 4.3; SimpleUI
con il fornitore di prima; azioni per serie in libreria e fuori; `run` sincrono e con foglio e
`done`; azione sconosciuta e serie mancante), UI API 1.4 (`enableTopDrawer`, `currentTab`, ripiego
con la 1.3, errore di LibriMela, senza LibriMela), stato degli aggiornamenti (`unknown`, `offline`,
`available`, `current` dopo l'aggiornamento, `error` che conserva l'ultima versione, installazione in
attesa di riavvio), titolo «Impostazioni Tascabile».

### Emulatore (codice del ramo)

Profilo `ko_home_iso_dev` con LibriMela **4.4.0** (pacchetto della release, `sha256sum -c` OK) e
profilo `ko_home_iso_upd15` con LibriMela **4.1.2**. Screenshot in
`D:\Documents\Tascabile_Overhaul\16_librimela44`.

| Prova | Esito | Screenshot |
|---|---|---|
| Home di LibriMela 4.4 | Barre di avanzamento delle serie calcolate da Tascabile (Serie lunga 1%, One Piece 0%) | l00 |
| Libreria, pressione lunga su One Piece | Riprendi · Cap. 300 · 5%, Aggiungi ai preferiti, Scarica capitoli…, Apri la scheda, Mostra le novità (1), Stato di lettura · In lettura…, Togli dalla Libreria | l01–l02 |
| Stato di lettura → Completati | Foglio di LibriMela con ✓ su In lettura; avviso «Stato di lettura · Completati»; poi rimesso In lettura | l03–l04 |
| Altro › Aggiornamenti | Riga «Tascabile E-Ink · Installata 0.15.0»; Controlla: primo tentativo «GitHub non raggiungibile» (errore di rete passeggero, curl dallo stesso WSL rispondeva 200), secondo «Hai già l'ultima versione»; riaprendo la schermata «Aggiornato · controllo oggi 15:26» | l05–l11 |
| Esplora › ingranaggio | Titolo «Impostazioni Tascabile» | l12–l13 |
| Cartella dei download, swipe dall'alto | Si apre la tendina di LibriMela sopra il selettore; un tocco fuori la chiude | l14–l16 |
| Swipe dall'alto in Impostazioni Tascabile | Tendina di LibriMela | l17 |
| Cerca › «berserk» | Risultato locale «Da leggere · Scaricato»; «Cerca nelle fonti di Tascabile» apre i risultati con Cerca accesa | l18–l22 |
| Statistiche (I-06) | Capitolo di una pagina aperto 75 s: registrato senza tempo («No timestamp for previous page 0»); fumetto di prova con due pagine girate ogni 9 s: 10 s e 22 s registrati; Home «0 min oggi» con 52 s totali | l23–l31 |
| Libreria › Comics | Fumetto di prova e Le straordinarie avventure | l32 |
| Togli dalla Libreria (Berserk) | Conferma di LibriMela con il testo di Tascabile; avviso «Tolta dalla Libreria · progressi e capitoli restano»; Berserk resta nella Libreria di LibriMela come serie scaricata; il menu offre «Aggiungi alla Libreria…» | n02–n05 |
| Aggiungi alla Libreria… → Da leggere | Foglio «Aggiungi alla Libreria come…», avviso «Aggiunta alla Libreria · Da leggere» | n06–n07 |
| Scarica capitoli… | Si apre la scheda di Berserk con il foglio «Scarica capitoli» | n08–n09 |
| LibriMela 4.1.2 | Pressione lunga: righe 1.0 (Riprendi, Apri la scheda, Mostra le novità); Impostazioni Tascabile; selettore di cartelle senza errori | m00, m03, m05 |

Durante la prova con la 4.1.2 un tocco ha aperto per errore un capitolo vero di One Piece: lo
screenshot è stato cancellato subito e il lettore chiuso verificando il registro.

### Non provato nell'emulatore

- «Raccolte…» dal menu di LibriMela (il profilo di prova non ha raccolte; solo test automatici).
- Modalità autonoma senza LibriMela e SimpleUI (nessun cambiamento visibile; test automatici).

## 0.15.0 (07/12/2026) · N-04/05, N-06, N-08, N-09, N-10, N-13, N-14, N-15

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 83 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 203 superati, 0 falliti |

Test nuovi: stati dei file (online, cache, scaricato, importato, mancante, danneggiato, riferimento
diverso), contatori e `verify_files`, migrazione dei dati della 0.14 senza perdite, `forget_file` che
non cancella il file, `text.bytes`, `Importer.rescan`; coda: `clear` che non cambia la pausa,
dimensioni di download e cache, `delete_imported` solo su richiesta; interfaccia: avviso N-06 con le
scelte per stato, righe dei capitoli per stato e offline, testi delle conferme N-08, schermata
«Sul dispositivo», suggerimento di «Vai al capitolo» con il totale.

### Emulatore (profilo `ko_home_iso_dev`, LibriMela 4.1.2 integrata, codice del ramo)

Fixture: «Serie lunga di prova» (300 CBZ generati) con il capitolo 002 tolto e il 003 troncato
(`n06prep.sh`, ripristino con `n06undo.sh`); «Fumetto di prova» locale.

| Prova | Esito | Screenshot (`D:\Documents\Tascabile_Overhaul\15_stati`) |
|---|---|---|
| Righe dei capitoli | 002 «File mancante», 003 «File danneggiato» con il segno d'errore | 00–02 |
| Tocco su 002 | Avviso con Riprova, Ricontrolla la cartella, Dimentica il file; dopo aver rimesso il file «Riprova» apre il capitolo | 03–04 |
| Ritorno dalla lettura | Stessa pagina (38) con ✓ su 002 | 05 |
| Tocco su 003 | Avviso «(fine archivio non trovata)»; «Apri comunque» fa fallire il lettore e Tascabile si riapre a pagina 38 con «Il lettore non è riuscito…» | 06–07 |
| «Dimentica il file» | Conferma di LibriMela; il file resta sul disco | 08–10 |
| Pagina Download (Colorsoft) | Scheda di stato, coda e «Sul dispositivo · Spazio occupato» dentro lo schermo | 11–12 |
| «Sul dispositivo» | Berserk, One Piece (5 scaricati · 3 in cache), Manga di prova, Serie lunga (299 file), Blue Lock e Capes «Solo in cache» | 13 |
| Serie locale senza capitoli | Pulsante «Ricontrolla la cartella» che ritrova i 3 numeri | 14–16 |
| `OFFLINE=1` | Libreria funzionante; One Piece con capitoli «Solo online» in grigio, «Sei offline · Riprova», nessuna richiesta di Wi-Fi | 17–20 |
| Paperwhite 1236×1648 | Home, Esplora, Download, «Gestisci coda» (foglio di LibriMela), conferma di «Svuota coda» (annullata), «Libera spazio» con numero e spazio per voce | 21–26 |

### Non provato nell'emulatore

- «Scarica di nuovo» su un capitolo scaricato da una fonte (solo test automatici).
- Modalità notte e modalità autonoma senza LibriMela con le schermate nuove.
- Sospensione e risveglio (gestore collegato a `onResume`, verificato solo nel codice).

## 0.14.0 (07/12/2026) · N-01, N-02, N-03, N-07

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 79 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests-iso` | 190 superati, 0 falliti |

Test nuovi: «N-01/N-02» (stessa altezza su pagina 1 e 2, ogni capitolo in una sola pagina con due ordini,
«Vai a… 182» stabile dopo ridisegno e `refresh_soon`, il tocco apre l'id della riga, filtro e ordine);
«N-03» (pile conservate, stessa pagina/filtro/evidenziazione anche dopo un disegno ad altra misura,
«indietro» alla provenienza); «coda N-07» (pausa, lettura interattiva, nessun altro capitolo, pausa
durante la preparazione, riavvio, Riprendi); `Bridge.read` senza `resume`.

### Emulatore (profilo `ko_home_iso_dev`, LibriMela 4.1.2 integrata, codice del ramo)

Fixture: serie locale «Serie lunga di prova» da 300 CBZ generati, una pagina «CAPITOLO NNN» ciascuno
(importata da Altro › Importa una cartella), per verificare il contenuto aperto senza pagine protette.

| Prova | Esito | Screenshot (`D:\Documents\Tascabile_Overhaul`) |
|---|---|---|
| Colorsoft, «Vai a… 182» da pagina 1 | Pagina 16 di 38 con titolo, stabile dopo un nuovo disegno | N01/dopo_03, dopo_04 |
| Tocco su «Capitolo 182» | Il lettore mostra «CAPITOLO 182» | N01/dopo_05 |
| One Piece (1203 capitoli), «Vai a… 300» | Pagina 114 di 151; pagina 1 «1 di 151» | N07/dopo_01 |
| Paperwhite 1236×1648, One Piece | «1 di 151», «2 di 151» | N01/pw_scheda, pw_pagina2 |
| Lettura e ritorno (pagina 23, «Vai a 120», tocco su 126) | Lettore «CAPITOLO 126», ritorno a pagina 23 con ▶ su 120 e ✓ su 126 | N03/dopo_01…03 |
| Coda in pausa (297) + lettura online One Piece cap. 300 | Lettore aperto; per 90 s 297 in pausa, nessun CBZ permanente nuovo, cache online +1 | N07 (stato da `queue.lua`; pagina protetta non catturata) |
| Ritorno dalla lettura online | Pagina 114, cap. 300 al 5%, coda ancora in pausa | N07/dopo_02 |
| Aggiornamento 0.13.0 → 0.14.0 dall'updater | Vedi `RELEASE_STATUS.md` | UPD14/01…05 |

Non provato in questa release: ritorno dopo «Riprendi» dalla Home di LibriMela, LibriMela 4.2.0, modalità notte.

Distinguo test **automatici**, **emulatore** (KOReader vero su WSL, installazione e profili isolati
`~/koreader-dev/emu-iso`, `~/koreader-dev/ko_home_iso_*`, display :87, script `scripts/emu-iso.sh`) e
**dispositivo** (Kindle vero). L'emulatore e il profilo della chat di LibriMela (display :79, `lm-inst`)
non sono stati toccati.

## 0.13.0 (07/12/2026)

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 79 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests` | 186 superati, 0 falliti (dopo la 0.13.0: 187, con gli aggiornamenti dal foglio di LibriMela) |

Test nuovi: offline di catalogo, ricerca e scheda; schermata che va in errore; fogli (Mela, nativo,
LibriMela 1.2 e guasto); segni di stato e interruttori; trama a pagine; Cronologia con LibriMela 1.1;
ridisegno raggruppato (`refresh_soon`); download di serie fuori libreria; mattoni di LibriMela 1.3 con
ripiego sulla 1.2 (interruttore, barra, stati vuoti ed errori, indietro, contatore, conferma, avviso, campo).

### Emulatore (Colorsoft 1272×1696)

| Profilo | Modalità | Prove | Esito |
|---|---|---|---|
| `c13` | Autonoma | Scheda serie: lettura del 181, foglio «Capitolo finito», tocco fuori = «Resta qui», «Capitolo successivo» scarica e apre il 182, «Conserva questo capitolo» con avviso, ritorno alla scheda con avanzamento | OK |
| `c13` | Autonoma | Segni di stato, barra delle pagine a icone, selezione con caselle, «Trama e dettagli» a pagine, Cronologia | OK |
| `c13` | Autonoma | Download: foglio «Scarica capitoli», avanzamento dal vivo, pausa e ripresa, coda vuota, serie fuori libreria in «Sul dispositivo» | OK dopo due correzioni (schermata che non si aggiornava, serie fuori libreria mancanti) |
| `c13` | Autonoma | Altro › Lettura: interruttori acceso/spento; Fonti: «Verifica connessione» (MangaWorld raggiungibile, 16 titoli) | OK dopo una correzione (interruttore disegnato male) |
| `c13` + `OFFLINE=1` | Senza Internet (DNS e connect bloccati, Wi-Fi finto acceso) | Catalogo, ricerca, scheda: pagina «Sei offline», «Riprova», «Apri la Libreria» | OK dopo una correzione: prima restava «Caricamento…» |
| `c13`, Wi-Fi finto spento | Offline con richiesta di KOReader | «Cancel» lascia la pagina offline, «Turn on» la tiene | OK |
| `lm401` | Dentro LibriMela 4.0.1 (API 1.2) | Esplora come radice, gruppo «Tascabile», niente schede doppie, scheda serie | OK |
| `lm410` | Dentro LibriMela 4.1.0 (API 1.3) | Indietro a chevron, interruttori di LibriMela, conferma, `errorState` (Cloudflare), foglio `api.menu`, contatore «5» sui download, barra di avanzamento, ritorno dalla lettura con ✕ | OK |

| `lm410` con LibriMela **4.1.1** | Altro › Aggiornamenti, Tascabile chiuso | Riga «Tascabile»: «Hai già l'ultima versione (0.13.0)»; con la versione installata finta a 0.12.1: offerta con le note, «Installa», «Tascabile aggiornato alla versione 0.13.0 (SHA-256 verificato)» | OK dopo una correzione: la riga non compariva (gestori `on…` avvolti da KOReader) |
| `lm410` con LibriMela **4.1.2** (`Nav.callable`) | Altro › Aggiornamenti | Con il ramo di Tascabile: riga «Tascabile», «Hai già l'ultima versione (0.13.0)». Con la release 0.13.0 (solo metodi avvolti da KOReader): riga di ripiego «Tascabile: apri Altro › Aggiornamenti», che apre Tascabile | OK |

Nessun errore Lua nei log dell'emulatore nelle prove finali.

### Non eseguiti (0.13.0)

- **Dispositivo**: nessuna prova della 0.13.0 sul Kindle (arriva dalla Release con l'updater).
- **Paperwhite, notte, SimpleUI**: non ripetuti per la 0.13.0 (provati con la 0.12.0, sotto).
- **QR e PathChooser** (S17, A05, A08): widget nativi, non riprovati a schermo.
- **Interfaccia in inglese**: Tascabile è solo in italiano.

## 0.12.0 e 0.12.1

Data: 07/12/2026.

### Automatici

| Prova | Risultato |
|---|---|
| `luajit scripts/check_syntax.lua .` | 77 file, 0 errori |
| `luajit tests/run.lua . /tmp/tasc-tests` | 177 superati, 0 falliti (0.12.1: + mattoni di LibriMela 1.2 e alternativa) |

Test nuovi: conversione una tantum al tema Mela (`test_storage`), misure dei componenti Mela e
maiuscole con le vocali accentate (`test_ui_smoke`). Aggiornate le attese che citavano Paper, il
pulsante «↓» della scheda e le intestazioni in maiuscolo.

### Emulatore

| Modalità | Dispositivo | Schermate provate | Esito |
|---|---|---|---|
| Dentro LibriMela alpha.12 | Colorsoft 1272×1696 | Esplora, fonte, catalogo, ricerca, scheda serie, Novità, Libreria, Download, Altro | OK |
| Dentro LibriMela **alpha.13** (API 1.2, 0.12.1) | Colorsoft | Esplora con i mattoni di LibriMela, Libreria, scheda serie, menu, Altro | OK (`after/lm-alpha13-*.png`); trovata e corretta l'icona «indietro» (quella di LibriMela è una freccia curva) |
| Dentro LibriMela **alpha.11** | Colorsoft | Home LM, Esplora, scheda serie | OK, stesso aspetto |
| Autonoma (LibriMela disattivato) | Colorsoft | Home, Libreria vuota, Altro | OK; tema convertito da Paper a Mela |
| Autonoma | Paperwhite 1236×1648 | Home, scheda serie | OK |
| Autonoma, **notte** | Colorsoft | Home, scheda serie | OK: interfaccia invertita, copertine intatte |
| Dentro SimpleUI 3.1.1 | Colorsoft | Libreria, Esplora, Altro | OK: resta lo stile SimpleUI (voluto) |

Nessun errore Lua nei log dell'emulatore in nessuna prova.

#### Con il Network Gateway dell'utente (07/12, dopo la release)

Indirizzo e token presi, su autorizzazione dell'utente, dalle impostazioni di Tascabile sul
Kindle, copiati solo nel profilo isolato `ko_home_iso_gw` senza mostrarli, e tolti a fine prova.

| Prova | Esito |
|---|---|
| Esplora: Read Comics Online e BatCave «via gateway» | OK |
| BatCave: catalogo «Ultimi aggiornamenti» con copertine | OK (`ui-audit/after/gateway-batcave-catalogo.png`) |
| BatCave: scheda serie e lettura online del #1 | OK, avanzamento registrato |
| Read Comics Online: catalogo | «Questa fonte non è nel registro del tuo Network Gateway»: va aggiunta sul server; lo stato d'errore Mela è corretto (`errore-gateway-registro.png`) |
| Titolo lungo nella scheda serie | **Difetto trovato e corretto**: era tagliato su una riga; ora va su due (`gateway-batcave-serie.png`) |

### Non eseguiti

- **Senza rete**: non provato in emulatore questa volta (gli stati di errore sono coperti dai test automatici).
- **Interfaccia in inglese**: Tascabile è solo in italiano; non provato.
- **Dispositivo**: la v0.12.1 è installata sul Kindle Colorsoft (7/12, su richiesta dell'utente, vedi
  `RELEASE_STATUS.md`), ma non è ancora stata usata: manca la prova dopo il riavvio di KOReader.
- **Aggiornamento da una versione vecchia**: vedi `RELEASE_STATUS.md`.
