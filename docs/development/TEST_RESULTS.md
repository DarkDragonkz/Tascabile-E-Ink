# Risultati dei test · design «Mela»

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
