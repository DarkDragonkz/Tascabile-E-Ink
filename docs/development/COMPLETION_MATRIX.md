# Matrice di completamento · revisione definitiva (D6–E)

Avviata il 07/12/2026 dopo la revisione visiva indipendente della 0.13.0
(`D:\Documents\Tascabile_Visual_Audit`, FINDINGS N/V/I) e il mockup approvato
`Tascabile_mockup_Colorsoft.png` (scheda serie, capitoli pagina 2, Download Manager, Impostazioni).

Legenda stato: **Fatto** (implementato, test automatico, provato nell'emulatore) · **Parziale** ·
**Aperto** · **Dipende** (serve un'API di LibriMela) · **Non applicabile** (con motivo).
Gli screenshot «dopo» sono in `D:\Documents\Tascabile_Overhaul\<ID>\`; i «prima» sono quelli
dell'audit (colonna Screenshot di FINDINGS).

Versioni di riferimento: Tascabile 0.13.0 → 0.14.0 → 0.15.0 → 0.16.0 → 0.17.0 → 0.18.0 → 0.19.0; LibriMela 4.1.2, 4.4.0 e 4.7.0
(emulatore; UI API 1.4 e Content API 1.1 invariate dalla 4.4 alla 4.7, documenti confrontati); KOReader
v2026.07.2-363 emulatore. Poi 0.20.0–0.22.1 (LibriMela 4.10.0–4.10.1, Fase F) e la finalizzazione
0.23.0–0.25.0 (Fase G). Versione attuale: **0.25.0**.

## Punti generali

| ID | Requisito | Stato |
|---|---|---|
| §1 | Missione e autorizzazioni (push, tag, release di Tascabile; niente force push, niente cancellazioni) | **Rispettato**: release ordinarie dalla 0.14.0 alla 0.25.0, nessun force push, nessuna release cancellata (il ramo `feature/librimela-content` è stato cancellato dopo la PR #3, su richiesta dell'utente) |
| §2 | Repository e responsabilità (LibriMela non modificato, richieste in `LIBRIMELA_API_REQUESTS.md`) | **Rispettato**: richieste 1–12; nessun commit nel repository di LibriMela |
| §3 | Recupero del contesto | **Fatto** (CHECKPOINT, NEXT_TASKS, audit e mockup letti all'avvio) |
| §4 | Ambiente di sviluppo separato (emulatore isolato `emu-iso`, profili propri, nessun intervento sul Kindle) | **Rispettato**: profili `ko_home_iso_*`, display :87; SimpleUI copiato e poi tolto dall'emulatore isolato per la prova del 0.19.0 |
| §5 | Skill | Nessuna skill di progetto da usare oltre a quelle già seguite |
| §6 | Design approvato (mockup Colorsoft) | Confronti nelle sezioni D7 e in VISUAL_REVIEW |
| §35 | Matrice unica | Questo documento |
| §36 | Condizione finale | Vedi la fine del documento |

## Fase D6.1 · problemi funzionali

| ID | Prio | Requisito | Stato | Causa | Correzione | Commit | Test | Screenshot | Release | Residui |
|---|---|---|---|---|---|---|---|---|---|---|
| N-01 (§7) | P0 | Capitolo sbagliato dopo «Vai a…» | **Fatto** | Barra del titolo alta 58 px sulla pagina 1 e 68 sulle altre; barra calcolata prima di `build()`: lo schermo mostrava 9 righe, il ridisegno successivo (coda) 8, e la riga sotto il dito cambiava | `keep_height` nella barra della scheda, barra rifatta dopo `build()`, tocco per id del capitolo | bae34f4 | `test_ui_smoke` «N-01/N-02»; emulatore: serie di prova da 300 capitoli, «Vai a 182» → tocco → pagina «CAPITOLO 182» | N01/dopo_03…05 | 0.14.0 | — |
| N-02 (§9) | P1 | Totale delle pagine dei capitoli coerente | **Fatto** | Stessa causa di N-01 (altezza disponibile diversa tra pagina 1 e successive); cache dell'intestazione con firma incompleta | Altezza costante; firma con titolo, autore, stato, novità | bae34f4 | copertura di ogni pagina senza salti/ripetizioni, due ordini, filtro | N01, N07 (One Piece 1/151, 114/151; Paperwhite 2/151) | 0.14.0 | — |
| N-03 (§10) | P1 | Ritorno dalla lettura nello stesso punto | **Fatto** | La finestra si chiudeva per il lettore e al ritorno si riapriva la scheda da zero (pagina 1, filtro perso, «indietro» alla Libreria) | `App:snapshot`/`App:restore`: le pile di schermate sopravvivono; `on_restore` per scheda, Download, Ricerca; ancora dell'elenco stabile | bae34f4 | `test_ui_smoke` «N-03» (anche disegno ad altra misura); emulatore con LibriMela | N03/dopo_01…03 (pagina 23 → lettura → pagina 23) | 0.14.0 | Ritorno da Home/Libreria di LibriMela («Riprendi» senza finestra di Tascabile): resta la scheda come prima, da riprovare |
| N-07 (§8) | P0 | Coda in pausa che riparte da sola | **Fatto** | `Bridge.read` chiamava `queue:resume()` per scaricare il capitolo da leggere: ripartiva tutta la coda | Lavoro `interactive` (solo lui con la coda in pausa), macchina a stati in `downloads/queue.lua` | 5bff804 | `test_downloads` «N-07», `test_ui_smoke` (nessun `resume`) ; emulatore: 297 in pausa, lettura online del cap. 300, 90 s: 297 in pausa, nessun CBZ nuovo | N07 | 0.14.0 | — |
| N-04, N-05 (§11) | P1 | Stati distinti: online, cache, scaricato, importato, in coda, in download, in pausa, fallito, mancante, danneggiato | **Fatto** | Un solo contatore «scaricati» che sommava cache, download e file importati, senza controllare che il file esistesse | `Library:file_state` (online, cache, scaricato, importato, mancante, danneggiato, con controllo dell'archivio ZIP memorizzato per dimensione e data); stati della coda prima di quelli del file (`ui/chapter_status.lua`); contatori separati per serie (`downloaded`, `imported`, `cached`, `missing`, `offline`), ricontrollati all'apertura e nella pagina Download; i file importati non si cancellano mai da soli | 469be7b | `test_storage` (stati, contatori, migrazione dalla 0.14), `test_ui_smoke` (righe per stato) | `15_stati\00`–`02`, `11`–`13` | 0.15.0 | |
| N-06 (§12) | P1 | File mancanti o danneggiati | **Fatto** | Il tocco apriva il lettore su un file assente o rotto; KOReader mostrava «No reader engine…» e tornava al gestore dei file perdendo la serie | `Bridge.file_problem`: messaggio per file mancante, danneggiato o illeggibile con Riprova, Scarica di nuovo, Ricontrolla la cartella, Apri comunque, Dimentica il file (con conferma, il file non si cancella); se il lettore fallisce Tascabile si riapre sulla stessa pagina della serie con il messaggio | 469be7b | `test_ui_smoke` (scelte per stato), `test_storage` (`forget_file`, `Importer.rescan`) | `15_stati\03`–`10`, `14`–`16` | 0.15.0 | «Scarica di nuovo» provato solo nei test automatici |
| N-08 (§13) | P1 | Conferme delle azioni massive, «Svuota coda» | **Fatto** | Conferme generiche senza numero, spazio liberato né conseguenze; «Svuota coda» non spiegava che si perdono le pagine già scaricate | `ui/bulk.lua`: ogni conferma dice quanti elementi, quanto spazio si libera, cosa succede e che letture e progressi restano; «Libera spazio» separa già letti, tutti i download e cache; «Gestisci coda» con riprova e rimozione dei falliti | 469be7b, questa release | `test_downloads` (`clear`, dimensioni), `test_ui_smoke` (testi delle conferme) | `15_stati\11`–`12`, `23`–`26` (Paperwhite) | 0.15.0 | |
| N-09 (§14) | P2 | Serie scaricate fuori dalla Libreria raggiungibili | **Fatto** | Le serie non salvate con capitoli sul dispositivo comparivano solo come riga nella pagina Download | Schermata «Sul dispositivo» (tutte, in Libreria, scaricate, importate, solo cache) dalla pagina Download e da «Libera spazio»; nessuna aggiunta automatica alla Libreria | 469be7b | `test_ui_smoke` (schermata e filtri) | `15_stati\13` | 0.15.0 | |
| N-10 | P2 | «+ Libreria» aggiunge senza avviso | **Fatto** | Il pulsante salvava la serie con lo stato predefinito senza dirlo | Il pulsante apre «Aggiungi alla Libreria come…» e conferma con l'avviso «Aggiunta alla Libreria · stato»; «Rimuovi dalla Libreria…» con conferma | 469be7b | `test_ui_smoke` | — | 0.15.0 | |
| N-11 (§29) | P2 | Cronologia con capitoli ripetuti | **Fatto** | La cronologia salva ogni sessione (A, B, A sono tre voci) e la schermata le mostrava una per una | Vista «Capitoli»: ogni capitolo una volta, all'ultima apertura, con «aperto N volte», raggruppati per giorno; vista «Serie»: una riga per serie con l'ultimo capitolo letto. Le sessioni salvate non si toccano | e0c7564 | `test_ui_smoke` «§29, N-11» | `23_cronologiah00`–`h02` | 0.18.0 | — |
| N-12 | P2 | Impostazioni che cambiano al primo tocco | **Fatto** | «Barra di stato» e «Colori» erano interruttori nascosti dietro un valore scritto, le righe vicine aprivano un foglio | Ogni impostazione con più valori apre l'elenco con la scelta attuale spuntata; restano interruttori solo quelli disegnati come tali | 2c4ba57 | `test_ui_smoke` «impostazioni…» (il primo tocco non cambia nulla) | `22_impostazionis02` | 0.18.0 | — |
| N-13 (§15) | P1 | Stati di lettura coerenti, avanzamento della serie | **Fatto** | L'avanzamento usava il numero dell'ultimo capitolo letto | Avanzamento dai capitoli completati («cap. N · X di Y letti» nella Home, «Letti X di Y» nei dettagli) | 469be7b | `test_storage` (`completed_count`) | — | 0.15.0 | |
| N-14 (§16) | P1 | Offline in tutta l'applicazione | **Fatto** | Aprire una serie senza rete chiedeva il Wi-Fi; le copertine mancanti venivano segnate come fallite | Probe di rete con 20 s di memoria (`network/status.lua`), ricaricata a connessione, disconnessione e risveglio; apertura della serie in silenzio con «Sei offline · Riprova»; capitoli solo online in grigio («Solo online»); nessuna richiesta di copertine offline | 469be7b | `test_ui_smoke` (righe offline, apertura senza rete) | `15_stati\17`–`20` (emulatore con `OFFLINE=1`) | 0.15.0 | Sospensione e risveglio provati solo nel codice e nei test |
| N-15 | P3 | «Vai al capitolo» da 1 a 358 con 359 capitoli | **Fatto** | Il suggerimento usava i numeri del primo e dell'ultimo capitolo, non il totale | «Numero da X a Y · N capitoli[, M senza numero]» | 469be7b | `test_ui_smoke` | | 0.15.0 | |

## Fase D6.2 · integrazione con LibriMela

| ID | Prio | Requisito | Stato | Note |
|---|---|---|---|---|
| I-01 (§17) | P1 | Tendina dall'alto dentro Tascabile | **Fatto** | Finestra principale: già con `attach` di LibriMela 4.2+ (provato su Impostazioni Tascabile). Finestre a tutto schermo aperte da Tascabile (selettori di cartelle): `enableTopDrawer` in `Present.show` (`covers_fullscreen`). LibriMela 4.1: nessun cambiamento, selettore provato. Test «LibriMela 1.4». Screenshot `16_librimela44\l14`–`l17`, `m05` |
| §18 | P1 | Navigazione globale (Home, Libreria, Esplora, Cerca, Altro) | **Fatto** | «Cerca nelle fonti di Tascabile» da Cerca tiene accesa Cerca (`currentTab`, `LM.tab_for("search")`); «Altro» apre l'Altro di LibriMela (4.2+). Screenshot `l18`–`l22` |
| I-03, I-04 (§19) | P1 | Libreria unificata: azioni della serie da LibriMela | **Fatto** | Content API 1.1: `item_actions`/`run` (Riprendi, scheda, novità, scarica, preferiti, stato di lettura, raccolte, aggiungi/togli dalla Libreria), `status`, `progress`, `storage`, `favorite`; serie scaricate fuori libreria come voci `downloaded` senza aggiungerle; fornitori distinti per SimpleUI e LibriMela ≤ 4.2 (righe 1.0). Test «LibriMela 1.1…». Screenshot `l01`–`l04`, `l21`, `l31`–`l32`, `m00` (4.1.2). Restano solo nella Libreria di Tascabile: filtri per fonte e griglia regolabile (D7) |
| I-02 (§20) | P1 | Centro aggiornamenti | **Fatto** | `librimelaUpdateStatus()` dall'ultimo controllo salvato (`Updater.remember`/`Updater.status`): «Aggiornato · controllo oggi 15:26»; aggiornamento 0.14.0 → 0.15.0 da LibriMela › Aggiornamenti. Test «stato per LibriMela». Screenshot `l06`–`l11`. La riga si aggiorna solo riaprendo la schermata (richiesta 7 a LibriMela) |
| I-05 | P2 | «Altro» di Tascabile → «Impostazioni Tascabile» | **Fatto** | `More:top_bar` dentro LibriMela; da solo e in SimpleUI «Altro». Test «I-05». Screenshot `l13`, `m03` |
| I-06 | P3 | «0 min oggi» nella Home di LibriMela dopo letture di Tascabile | **Non applicabile** | Le statistiche di KOReader registrano i capitoli di Tascabile (prova: due pagine da 10 e 22 s, totale di oggi 52 s → «0 min» corretto). La prima pagina non ha tempo finché non si gira e le pagine sotto 5 s sono scartate: regole di KOReader. Segnalato a LibriMela (richiesta 9). Screenshot `l30`–`l31` |
| §21 | — | `LIBRIMELA_API_REQUESTS.md` aggiornato | **Fatto** | Sezione «UI API 1.4 e Content API 1.1 adottate», richieste 7–12, tutte fatte in LibriMela 4.10.0 e usate dalla 0.20.0 |

## Fase D7 · redesign dal mockup approvato

| ID | Requisito | Stato |
|---|---|---|
| §22 | Esplora: icone, fonti, lingua, tipo, connessione | **Fatto 0.18.0** (e19ece7): icone per Novità, Libreria, Cronologia (presenti in LibriMela e in Tascabile); fonti con «Manga · Italiano»/«Comics · Inglese» e l'icona dello stato (diretta, via gateway, limitata); «Fonti · sei offline» senza rete. Struttura invariata. `24_esplorae00`, `e02` (notte). Test «§22…» |
| §23, V-01, V-02 | Cataloghi e ricerca; chip con «▾» di testo; scelta attuale segnata sempre allo stesso modo | **Fatto 0.19.0** (e19ece7, b4419ef, 9f511d1, f62e172). 0.19.0: la ricerca raggruppata divide le righe libere tra le fonti con più risultati (`Search.share_rows`), errori su due righe, nessuna sovrapposizione (TE-030); la ricerca in una fonte ne mostra il nome (TE-031/032); «↓ ✓ → ↻ ⚠» nel testo sostituiti da icone (`C.button` con `icon`, `C.notice`) e un test controlla tutte le stringhe; percorsi delle impostazioni secondo l'interfaccia (`App:settings_path`). `26_finestre/w23`–`w25`, `w13`. Test «§23…». Prima, 0.18.0: V-01 icona a freccia (`down.svg`) al posto di «▾» in chip e pulsanti di scelta (`24_esplorae01`); V-02 «✓» su ogni scelta attuale (Cerca in, filtri del catalogo, File locali, Refresh, Cache, Spazio libero…), resa dal foglio di ciascun ambiente (Mela: segno a destra e grassetto; LibriMela e KOReader: «✓ » nel testo). Restano per la 0.19: uniformità di griglie, elenchi, stati di caricamento ed errori dei cataloghi |
| §24 | Scheda serie compatta come nel mockup | **Fatto 0.17.0**: copertina, titolo serif, autore, fonte · stato, «N capitoli · N nuovo» nel colore di richiamo, «Riprendi» nero, capsule In Libreria · Scarica… · Trama e dettagli (serie locali: Ricontrolla, o due capsule se il pulsante nero già ricontrolla la cartella); niente trama nella scheda. Screenshot `18_scheda/p08`, `p13_notte`, `p14_paperwhite`, `p21_standalone`, `p25_locale`, `19_lm47/q01` |
| §25, V-12, V-13 | Elenco capitoli: intestazione persistente «Titolo / Capitoli», filtri a segmenti, indicatori uniformi | **Fatto 0.17.0**: «Capitoli» + «N disponibili»/«N di M» e quattro capsule su ogni pagina, titolo della serie in alto dalla pagina 2 (`p09`); filtro attivo in nero (`q03`); «Nuovo» e pallino nel colore di richiamo, stato del file con icona + parola (`ChapterStatus.ICONS`, `p25_locale`); righe per pagina stabili (test «§25…»). Nello stile Mela e dentro LibriMela; gli stili Scaffale e Indice tengono la riga d'accesso precedente con le stesse icone |
| §26, V-06 | Trama e dettagli a pagine misurate | **Fatto 0.17.0**: pagine composte sulle altezze misurate, dati divisi riga per riga (anche un valore più alto della pagina, «(segue)»), titolo della serie in alto (`p10`–`p12`). Test «§26…». V-06 per «Altri titoli» risolto qui; «Altre serie scaricate» resta con §27 |
| §27, V-07, V-08 | Download Manager come nel mockup | **Fatto 0.18.0** (2695b32): scheda di stato con capitolo in corso o interrotto, percentuale e pagine solo se contate (pausa ed errori ricordano le pagine, `Queue:focus`), «N in attesa», Riprendi/Metti in pausa, Gestisci coda; aggiornamento della sola scheda durante il download (`C.live`, `App:refresh_region`); righe con icona di stato e numero per pagina dallo spazio libero (V-07); «Sul dispositivo» con spazio occupato; badge «99+» fuori dall'icona (V-08). `21_downloadd00`–`d07` (notte `d04`, Paperwhite `d05`, autonoma `d07`). Test «§27…» in `test_downloads` e `test_ui_smoke`. Stato «In download» provato nei test automatici e non nell'emulatore (nessun download reale) |
| §28, V-09 | Impostazioni Tascabile a categorie | **Fatto 0.18.0** (2c4ba57): prima pagina come il mockup 04 (Preferenze: Lettura, Aspetto, Fonti, Download e archiviazione; Servizi e dati: Network Gateway, Backup e dati, Aggiornamenti, Informazioni), una pagina per categoria; fuori da LibriMela anche Cronologia e Download; tutte le impostazioni di prima conservate; titolo del gruppo ripetuto sulla pagina successiva (V-09). `22_impostazionis00`–`s07` |
| §29 | Cronologia | **Fatto 0.18.0** (e0c7564): viste «Serie» e «Capitoli» (vedi N-11); tocco su una serie → scheda; su un capitolo → lettura; tocco lungo → serie. `23_cronologiah00`–`h02` |
| §30, V-03…V-05 | Finestre secondarie uniformi | **Fatto 0.19.0** (b4419ef, de610eb, 9f511d1, 1d90bc8, f62e172): conferme, avvisi, messaggi e campi di testo passano da LibriMela 1.3+ (`confirm`, `alert`, `toast`, `input`) o dal foglio Mela locale; scelta di cartelle e file (`screens/files.lua`), testi lunghi (`screens/textpage.lua`) e QR (`Sheet.qr`) ora sono finestre di Tascabile al posto di PathChooser, TextViewer e QRMessage; V-03 stesse parole nella riga e nel foglio; V-04 titoli su una riga (`Sheet.clip_title`); V-05 sottotitoli su più righe dove servono (`subtitle_lines`: stile, colori, esito della verifica delle fonti, errori della ricerca). `26_finestre/w01n`–`w10n` (notte), `w17` (QR), `p01` (Paperwhite), `a02` (autonoma), `u08` (SimpleUI). Test «V-03, V-04…», «§30…». **Eccezioni documentate:** i messaggi del lettore (`reader/bridge.lua`: «Preparazione del capitolo…», capitolo che non si apre) e l'errore di apertura in `main.lua` restano `InfoMessage` di KOReader, perché compaiono senza la finestra di Tascabile; LibriMela li ridisegna con `dialogs.lua`. Il campo di testo è l'`InputDialog` di KOReader (ridisegnato da LibriMela). Nel foglio di LibriMela la scelta attuale resta «✓ » nel testo (richiesta 12) |
| V-10, V-11 | Copertine mancanti, etichetta «Offline» | **Fatto 0.19.0** (b4419ef): il segnaposto usa il font dei titoli dello stile (serif in Mela e LibriMela); nell'elenco della Libreria «105 scaricati» al posto di «Offline» (`Grid.offline_label`). `26_finestre/w12`, `w13`. Test «V-10, V-11…» |

## Fase E · stabilità, prestazioni, dati

| ID | Requisito | Stato |
|---|---|---|
| §31 | Revisione tecnica (callback di schermate chiuse, timer, refresh) | **Fatto 0.19.0**: callback asincroni ignorati a finestra chiusa (`App:task`), ridisegni solo della schermata visibile (`refresh_if_current`, `refresh_soon`), il timer della scheda Download si ferma senza listener o fuori schermata, il timer dell'aggiornamento (A32) si ferma a installazione finita o finestra chiusa, `Overlay:dismiss` idempotente (timeout dei messaggi), sondaggio di `Async` annullato con `unschedule`; `App:refresh_region` non disegna a finestra chiusa. Prestazioni: test «§31…» su 3000 capitoli (0–2 ms senza disegno per apertura, pagine, filtri, Vai a, ritorno dalla lettura); emulatore con One Piece (1203 capitoli): circa 0,45 s fino allo schermo fermo per apertura, pagina successiva, ultima pagina, filtro, ordine, «Vai al capitolo», indietro (misura con cattura dello schermo, PC e non Kindle). Parser, downloader e servizi di rete non riscritti |
| §32 | Preservazione dei dati e migrazioni | **Fatto 0.19.0**: aggiornamenti 0.13.0 → 0.14.0 → … → 0.18.0 → 0.19.0 → 0.20.0 → 0.20.1 → 0.21.0 → 0.22.0 → 0.22.1 con libreria (9 serie, stati, letture), coda e 419 CBZ conservati, negli ordini di aggiornamento con LibriMela (RELEASE_STATUS). Nessun formato nuovo nella 0.19.0 e nella 0.20.0. Per 0.23.0–0.25.0 nessuna prova di aggiornamento registrata. I file importati e i dati di lettura non vengono mai cancellati da soli |
| §33 | Collaudo (LibriMela corrente/precedente/assente, notte, Paperwhite…) | **Fatto 0.19.0** per quanto eseguibile nell'emulatore: LibriMela 4.9.2 (corrente, `27_lm492`, `28_aggiornamento`), 4.7.0 e 4.4.0/4.1.2 (precedenti, release 0.16–0.19), senza LibriMela (`sa`), modalità autonoma, SimpleUI 3.1.1 (`26_finestre/u05`–`u08`), giorno, notte, Colorsoft, Paperwhite in grigio, cataloghi, ricerca, serie, capitoli, download, pausa e ripresa, offline, errori, riavvio, persistenza, migrazione (RELEASE_STATUS). Dalla 0.22.0 anche orizzontale, download veri con contenuti di prova, sospensione e risveglio, backup, OTA reale e gateway non disponibile (Fase F). Non eseguiti: download dalle fonti reali, prova sul Kindle (dell'utente) |
| §34 | Release intermedie | 0.14.0, 0.15.0, 0.16.0, 0.17.0, 0.18.0, 0.19.0, 0.20.0, 0.20.1, 0.21.0, 0.22.0, 0.22.1 pubblicate (non bozza, non prerelease, latest, zip e sha256), ciascuna con gli ordini di aggiornamento provati nell'emulatore (RELEASE_STATUS; per la 0.22.0 un ordine, l'altro con la 0.22.1). 0.23.0, 0.24.0 e 0.25.0 pubblicate allo stesso modo (0.25.0 latest); per queste tre gli ordini di aggiornamento non sono registrati in RELEASE_STATUS |

## Fase F · collaudo reale (0.22.0)

Richiesta del 07/12/2026 dopo la verifica indipendente della 0.21.0 e di LibriMela 4.10.1. Emulatore
KOReader per PC con un Network Gateway di prova (contenuti generati, nessuna fonte reale). Dettagli in
`TEST_RESULTS.md` (0.22.0); screenshot in `40_prove`.

| # | Attività | Stato |
|---|---|---|
| F-1 | Download Manager durante download veri (contenuti di prova) | **Verificato 0.22.0**: avanzamento dal vivo per pagine e percentuale, coda, pausa e ripresa (`p04`–`p10`, `p18`, `p19`) |
| F-2 | Coda sospesa durante la lettura online (N-07) | **Verificato 0.22.0**: la lettura scarica solo il capitolo aperto, la coda resta in pausa (`p19`–`p22`) |
| F-3 | Sospensione, risveglio e riconnessione | **Corretto e verificato 0.22.0**: prima il capitolo diventava «non riuscito»; ora «In attesa del Network Gateway / della rete», pagine conservate, ripartenza al risveglio, al ritorno della rete, a tempo o con «Riprova ora» (`p23`–`p26`); dalla 0.22.1, con il dispositivo in rete, al più 4 attese di fila, poi il capitolo fallisce e la coda prosegue. Test «coda: senza rete…», «coda: con il dispositivo in rete…» |
| F-4 | «Scarica di nuovo» per file mancanti o danneggiati | **Verificato 0.22.0** (`p27`–`p35`) |
| F-5 | Ritorno dalla lettura avviata dalla Home o dalla Libreria di LibriMela | **Verificato 0.22.0**: ritorno alla scheda nella stessa scheda di LibriMela, poi indietro all'elenco (design N-03) (`p17`, `p38`–`p46`); ritorno da **Alfa** con «Riprendi» dalla Libreria rifatto nella 0.28.0 (`final28/r16`–`r23`, T-07) |
| F-6 | Parità della Libreria unificata, mantenendo quella autonoma | **Fatto 0.22.0**: stessa pressione lunga (Riprendi, Apri scheda, novità, Scarica capitoli, preferiti, raccolte, stati, rimozione); la Libreria autonoma resta (`p47`, `p48`). Test «UI: la pressione lunga…» |
| F-7 | Orientamento orizzontale | **Fatto 0.22.0**: Esplora a due colonne, scheda serie affiancata, griglie a 4 colonne, Download senza sovrapposizioni (`r00`–`r10`). Test «UI: in orizzontale…». Altro di LibriMela: segnalato |
| F-8 | Backup, ripristino e OTA con avanzamento | **Corretto e verificato 0.22.0**: backup che falliva con riferimenti orfani corretto; ripristino verificato (`p50`–`p57`); OTA reale 0.20.1 → 0.21.0 con avanzamento visibile e dati identici (`p60`–`p66`). Test «library: un riferimento a file orfano…» |
| F-9 | Capacità del Network Gateway, anche con il server non disponibile | **Corretto e verificato 0.22.0**: `images: true/false`, server aggiornato senza nuova verifica (prima restava lo stato vecchio), 503 con messaggio chiaro (prima generico), server spento, «Riprova» al ritorno (`p70`–`p85`). Test nuovi in `test_gateway_images` e `test_gateway` |

## Fase G · finalizzazione (0.23.0–0.25.0)

Nessuna funzione nuova. Prove: test automatici e CI; nessuna prova sul Kindle.

| # | Attività | Stato |
|---|---|---|
| G-1 | Coda con una fonte o un gateway irraggiungibili: attese per ambito, tentativi contati per capitolo, stato del gateway di una configurazione superata ignorato | **Fatto 0.23.0** (a447467). Test «coda §8…», «coda §9…» |
| G-2 | «Riprendi» dalla Libreria di LibriMela con id di capitolo uguali tra serie (FIN-001) | **Verificato 0.23.0** con un test nuovo; lo screenshot `p46` della 0.22.0 era descritto male (TEST_RESULTS corretto) |
| G-3 | Avvisi lunghi scorrevoli, stato della serie e parole dei comics in italiano, «Fonte non raggiungibile», Download «In attesa della fonte», Libreria «N in cache» | **Fatto 0.23.0** (bef46ed, f3fa133). ○ Kindle |
| G-4 | Prestazioni della Libreria e del salvataggio; misure in `tests/bench.lua` | **Fatto 0.23.0** (b62f063): misure sul PC, non sul Kindle |
| G-5 | Luacheck nella CI, 0 avvisi | **Fatto 0.23.0** (8b25b26) |
| G-6 | Sicurezza: indirizzi locali in forme insolite, percorsi dei backup, directory centrale dei CBZ, token nella copia `.corrupt` | **Fatto 0.24.0** (9b4ece2). Test SEC-002, SEC-003 e controlli aggiunti |
| G-7 | Certificati HTTPS sempre verificati; messaggi per certificato non valido o mancante | **Fatto 0.25.0** (d3600f7). Test SEC-T1; provato nel runtime di KOReader sul PC. ○ Kindle |
| G-8 | Diagnostica della verifica del Network Gateway (passo, risposta, codice, protocollo facoltativo); risposte di una configurazione superata ignorate | **Fatto 0.25.0** (e0e0595). ○ con il gateway vero sul Kindle |
| G-9 | Codice morto: 8 funzioni mai chiamate tolte | **Fatto 0.25.0** (cddba34) |
| G-10 | Riconciliazione con LibriMela 4.10.6 (LM-055/014, LM-032, LM-038b, LM-020, segnalazione 13) | **Fatto** (a4bcec0, `LIBRIMELA_API_REQUESTS.md`); segnalazione 13 da riprovare con LibriMela 4.10.6; riconciliazione finale con LibriMela 4.10.10 (T-01…T-07, INV-060/061, segnalazioni 13 e 14) nella 0.28.0 |

## Task aperti ereditati (NEXT_TASKS della 0.13.0)

| # | Task | Stato |
|---|---|---|
| 1 | Prova sul Kindle | Dell'utente (aggiornamento dall'updater) |
| 2 | Chip della Libreria con «▾» (L05) | **Fatto 0.18.0** (V-01) |
| 3 | Segno sulla scelta attuale (E03, E11) | **Fatto 0.18.0** (V-02) |
| 4 | Riga d'informazione nei download (D03) | **Fatto 0.18.0** (§27) |
| 5 | Avanzamento dell'aggiornamento (A32) | **Fatto 0.19.0** (7ee3ffd): «Scaricamento di X · 1,2 MB di 3,4 MB · 35%» e «Verifica e installazione» nella pagina Aggiornamenti, aggiornata ogni 2 s (`Updater.progress`). Test «A32…». **Provato nella 0.22.0** con un'installazione reale 0.20.1 → 0.21.0 da GitHub (19% → 87% → installato, `40_prove/p60`–`p66`) |
| 6 | Cronologia raggruppata | **Fatto 0.18.0** (N-11) |
| 7 | Spazio vuoto in Dettagli | **Fatto 0.17.0** (§26) |
| 8 | Raggio dei gruppi 12 contro 22 | **Fatto 0.19.0** (7ee3ffd): dentro LibriMela il raggio viene dal token `radius_card`; fuori resta 12. `26_finestre/w14`. Test «Task 8…» |

## Condizione finale (§36)

Tutti i punti del prompt, dei FINDINGS, delle interfacce dell'audit e dei task ereditati sono
**Fatto** o **Verificato**, con queste eccezioni tecniche documentate:

| Eccezione | Perché | Dove |
|---|---|---|
| Prova sul Kindle vero (nessuna versione dalla 0.12.0 alla 0.25.0) | Il Kindle non si tocca da qui; l'aggiornamento arriva dall'updater | NEXT_TASKS, RELEASE_STATUS |
| Download dalle fonti reali | Nelle prove non si scaricano contenuti reali: dalla 0.22.0 i download veri passano da un Network Gateway di prova con lo stesso protocollo (`scripts/fake_gateway.py`) | TEST_RESULTS 0.22.0 |
| Wi-Fi e sospensione del Kindle vero | Nell'emulatore la rete cade fermando il gateway di prova e il riposo è F2 | TEST_RESULTS 0.22.0 |
| Altro di LibriMela in orizzontale | Usciva dallo schermo; è di LibriMela (segnalazione 13), chiusa in LibriMela 4.10.6: da riprovare | LIBRIMELA_API_REQUESTS |
| Limiti di sicurezza noti | Hash senza firma, controllo del nome host del LuaSec di KOReader, `is_inside` testuale e altri | SECURITY.md |
| Finestre native rimaste | Messaggi del lettore durante la lettura, errore di apertura in `main.lua`, casella di testo (ristilata da LibriMela) | VISUAL_REVIEW 0.19.0 |
