# Revisione visiva · design «Mela»

Data: 07/12/2026 (0.13.0, aggiornato alla 0.25.0). Screenshot dall'emulatore isolato al 50%, in `ui-audit/` (`before/`, `after/`,
`comparisons/`). Esclusi gli screenshot con percorsi del computer e le pagine dei manga (diritti).
Tutte le revisioni sono nell'emulatore: **nessuna è stata fatta sul Kindle** (resa del Kaleido e del
Paperwhite, refresh e tempi restano da verificare sul dispositivo).

## 0.20.0–0.25.0

- 0.20.0–0.22.0: prove visive nell'emulatore descritte in `TEST_RESULTS.md` (LibriMela 4.10.0 e
  4.10.1, orizzontale, Download durante download veri con il gateway di prova).
- 0.23.0: avvisi lunghi (note di versione, orizzontale) con il testo che scorre dentro la scheda e i
  pulsanti sempre visibili; stato della serie e parole dei comics in italiano; «In attesa della
  fonte» nella scheda Download. Coperti dai test automatici; nessuno screenshot nuovo registrato.
- 0.24.0 e 0.25.0: nessuna modifica visiva, salvo i messaggi della verifica del Network Gateway e
  dei certificati (testo).

## Confronti prima/dopo (dentro LibriMela, 0.12.0)

| Schermata | Confronto | Cosa cambia |
|---|---|---|
| Esplora | `comparisons/lm-esplora.png` | Titolo grande serif, ricerca a capsula grigia, fonti in un gruppo arrotondato |
| Scheda serie | `comparisons/lm-serie.png` | Copertina con titolo, azione principale nera e tre azioni grigie a fianco; filtri a capsula |
| Novità | `comparisons/lm-novita.png` | Stato in grigio sotto il titolo, serie in un gruppo |

## 0.19.0 (`D:\Documents\Tascabile_Overhaul\26_finestre`)

| Area | Screenshot | Prima | Ora |
|---|---|---|---|
| Licenza e terze parti | `w01n`, `w02n` | TextViewer nativo di KOReader | Pagina di Tascabile con titolo, testo e pager |
| Scelta della cartella | `w03n`–`w05n` | PathChooser nativo | Schermata a gruppi: Posizione, Cartelle, «Usa questa cartella» |
| Scelte nelle impostazioni | `w06n`, `w07n`, `w10n` | Parole diverse tra riga e finestra («Sì/No», «Attivo») | Le stesse parole della riga, titoli uguali alle righe |
| Sottotitoli lunghi | `w11`, `w25` | Tagliati con «…» | Su due o tre righe |
| Copertine segnaposto | `w12` | Carattere del testo | Carattere dei titoli, come i libri di LibriMela |
| Libreria in elenco | `w13` | «✓ scaricati» | «105 scaricati», «1 scaricato», «Scaricata» |
| Gruppi | `w14` | Raggio fisso di Tascabile | Raggio delle schede di LibriMela |
| Scheda della serie | `w15`, `w16` | «Scarica ↓», «Leggi →» | Pulsanti con icone, testo senza frecce |
| QR | `w17` | QRMessage nativo a tutto schermo | Finestra di Tascabile con «Chiudi» |
| Fonti | `w23`–`w25` | «⚠» nel testo, verifica tagliata | Icona di avvertimento, verifica per intero |
| Paperwhite, senza LibriMela, SimpleUI | `p00`, `p01`, `a00`–`a03`, `u00`–`u08` | — | Leggibili; senza LibriMela le finestre sono quelle di Tascabile con la spunta |

Restano native, di proposito: i messaggi del lettore (InfoMessage durante la lettura), l'errore di
apertura in `main.lua`, la casella di testo (InputDialog, che LibriMela ristila da sé).

## 0.18.0 (`D:\Documents\Tascabile_Overhaul\21_download`, `22_impostazioni`, `23_cronologia`, `24_esplora`)

Confronto con le schermate 03 e 04 del mockup approvato:

| Area | Screenshot | Mockup | Differenze rimaste |
|---|---|---|---|
| Download | `d02` | 03 · Download Manager | Stessa struttura: scheda di stato grigia, «CODA» con icone, «SUL DISPOSITIVO» con lo spazio a destra, collegamento arancione. Accanto al titolo resta il cestino tondo («Libera spazio»), oltre a «N elementi». Percentuale e pagine compaiono solo se contate davvero: con la coda del profilo (mai avviata dopo la 0.18) la scheda dice «294 in attesa · 3 non riusciti» senza barra. La percentuale è per difetto (102 di 115 = 88%, il mockup scrive 89%) |
| Impostazioni | `s00` | 04 · Impostazioni | Uguale nella struttura. I riassunti dicono quello che c'è davvero («Cataloghi, lingue e contenuti per adulti», «Plugin, integrazione e licenze»). Icone di Tascabile nello stesso stile a tratto |
| Cronologia | `h00`, `h01` | non è nel mockup | Segmenti Serie/Capitoli di LibriMela, gruppi Mela con copertina piccola |
| Esplora | `e00` | non è nel mockup | Struttura di prima. Le icone delle righe sono di LibriMela (`bookmark`, `library`, `clock`, `explore`, `warning`, `wifi`) |
| Notte, Paperwhite, senza LibriMela | `d04`, `d05`, `d07`, `s05`–`s07`, `e02`, `h02` | — | Senza LibriMela «Altro» ha in più il gruppo Libreria, quindi due pagine |

I dati del mockup (Berserk 00.02, 102 di 115, 1,2 GB) non sono copiati: tutti i numeri vengono dalla
coda e dai file del profilo.

## 0.17.0 (`D:\Documents\Tascabile_Overhaul\18_scheda`, `19_lm47`)

Confronto con le schermate 01 e 02 del mockup approvato:

| Area | Screenshot | Mockup | Differenze rimaste |
|---|---|---|---|
| Scheda serie | `p08` | 01 · Scheda serie | Nessuna di sostanza: 4 righe in pagina 1, come nel mockup. Il pulsante «…» è quello di LibriMela |
| Pagina 2 | `p09` | 02 · Capitoli, pagina successiva | 7 righe invece di 8: le righe sono un po' più alte per tenere leggibili titolo e «Vol. · data» |
| Trama e dettagli | `p10`–`p12` | non è nel mockup | Titolo della serie in alto, «Trama e dettagli» sotto, gruppi Mela |
| Notte, bianco e nero, senza LibriMela | `p13_notte`, `p14_paperwhite`, `p21_standalone` | — | Senza LibriMela la barra in basso è quella di Tascabile, con 4 sezioni |

I dati del mockup non sono copiati: titolo, capitoli e date vengono dalla fonte.

## 0.15.0 (`D:\Documents\Tascabile_Overhaul\15_stati`)

| Area | Screenshot | Cosa si vede |
|---|---|---|
| Stati dei capitoli | `01_serie_lunga`, `02_ultima_pagina` | «File mancante» e «File danneggiato» con il segno d'errore; capitoli importati senza etichetta |
| File con problemi | `03_avviso_mancante`, `06_avviso_danneggiato`, `08_conferma_dimentica` | Avviso di LibriMela con le scelte in colonna e «Annulla»; conferma prima di dimenticare il file |
| Download | `11_download`, `12_download_nuovo` | Scheda di stato con «Riprendi coda» e «Gestisci coda»; gruppo «Sul dispositivo · Spazio occupato» |
| Sul dispositivo | `13_sul_dispositivo` | Serie raggruppate per tipo (Libreria, scaricate, importate, solo cache) con sottotitolo |
| Serie locale vuota | `14_fumetto_vuoto`, `15_fumetto_pulsante`, `16_fumetto_ricontrollato` | Pulsante principale «Ricontrolla la cartella» al posto di un pulsante inerte |
| Offline | `17_offline_onepiece`…`20_offline_onepiece_quieto` | Capitoli «Solo online» in grigio, «Sei offline · Riprova», nessuna richiesta di Wi-Fi |
| Paperwhite | `21_pw_home`…`26_pw_libera_spazio` | Download, «Gestisci coda», conferma di «Svuota coda», «Libera spazio» con numero e spazio |

## 0.13.0 (`after/v013-*`)

| Area | Screenshot | Cosa si vede |
|---|---|---|
| Home e ritorno | `v013-home`, `v013-ritorno-scheda` | Home autonoma; scheda serie con avanzamento dopo la lettura |
| Capitoli | `v013-stati-capitoli`, `v013-selezione` | Segni di stato disegnati, barra delle pagine a icone, caselle di selezione |
| Trama e dettagli | `v013-trama`, `v013-dettagli` | Pagina propria con trama a pagine e gruppo Dettagli |
| Esplora e cronologia | `v013-esplora`, `v013-cronologia` | Esplora autonoma; Cronologia come pagina |
| Offline | `v013-offline-catalogo`, `v013-offline-ricerca` | «Sei offline» con «Riprova» e «Apri la Libreria»; una sola pagina per la ricerca |
| Impostazioni e fonti | `v013-altro-lettura`, `v013-fonti-verifica` | Interruttori disegnati; gruppo per fonte con esito della verifica |
| Fogli | `v013-foglio-scarica` | Foglio Mela «Scarica capitoli» |
| Download | `v013-download`, `v013-download-pausa`, `v013-download-coda-vuota` | Scheda di stato, coda, pausa e ripresa, serie sul dispositivo |
| LibriMela 4.0.1 (API 1.2) | `v013-lm401-esplora` | Esplora come radice, gruppo «Tascabile», niente schede doppie |
| LibriMela 4.1.0 (API 1.3) | `v013-lm410-*` | Indietro a chevron, interruttori, conferma, errore, foglio, contatore dei download, barra di avanzamento, ritorno dalla lettura |

## Coerenza con LibriMela

- Colori: quelli di `UI.COLOR` di LibriMela 4 (nero, #555555, #EFEFEF, #BDBDBD, #E2E2E2).
- Pulsanti tondi da 48 con anello grigio; azione principale nera a capsula.
- Con LibriMela 1.3 interruttori, barre, stati vuoti ed errori, indietro, contatori, conferme, avvisi e
  campi di testo sono quelli di LibriMela; con la 1.2 o più vecchio li disegna Tascabile nello stesso stile.
- Gruppi: raggio 12 e filo #E2E2E2 (LibriMela usa 22 per le schede grandi): differenza voluta per le righe dense.
  Dalla 0.19.0, dentro LibriMela, il raggio viene dal suo token `radius_card`.
- Dalla 0.20.0 (LibriMela 4.10, UI API 1.5) il colore di richiamo viene dai token di LibriMela, la
  spunta e i contatori sono quelli di LibriMela; dalla 0.20.1 anche l'icona Download.

## Resta diverso (vedi `NEXT_TASKS.md`)

- ~~TextViewer, QR, PathChooser~~: sostituiti da finestre di Tascabile nella 0.19.0. Restano
  native, di proposito, i messaggi del lettore, l'errore di apertura in `main.lua` e i campi di
  testo e password (InputDialog).
- ~~Chip della Libreria con «▾» di testo; nessun segno sulla scelta attuale~~: corretti nella
  0.18.0 (V-01, V-02).
- Pager in stile LibriMela «Pagina X di Y» dentro LibriMela (scelta voluta), «1 / N» fuori.
- ~~Titoli dei fogli d'azioni di LibriMela accorciati a 42 caratteri con «…» (V-04, LM-020)~~: dalla
  0.28.0 il titolo passa intero e il foglio di LibriMela lo manda a capo nella scheda (T-01).
