# Matrice di completamento · revisione definitiva (D6–E)

Avviata il 07/12/2026 dopo la revisione visiva indipendente della 0.13.0
(`D:\Documents\Tascabile_Visual_Audit`, FINDINGS N/V/I) e il mockup approvato
`Tascabile_mockup_Colorsoft.png` (scheda serie, capitoli pagina 2, Download Manager, Impostazioni).

Legenda stato: **Fatto** (implementato, test automatico, provato nell'emulatore) · **Parziale** ·
**Aperto** · **Dipende** (serve un'API di LibriMela) · **Non applicabile** (con motivo).
Gli screenshot «dopo» sono in `D:\Documents\Tascabile_Overhaul\<ID>\`; i «prima» sono quelli
dell'audit (colonna Screenshot di FINDINGS).

Versioni di riferimento: Tascabile 0.13.0 → 0.14.0; LibriMela 4.1.2 (emulatore) e 4.2.0 (UI API 1.4,
pubblicata dalla sessione di LibriMela); KOReader v2026.07.2-363 emulatore.

## Fase D6.1 · problemi funzionali

| ID | Prio | Requisito | Stato | Causa | Correzione | Commit | Test | Screenshot | Release | Residui |
|---|---|---|---|---|---|---|---|---|---|---|
| N-01 (§7) | P0 | Capitolo sbagliato dopo «Vai a…» | **Fatto** | Barra del titolo alta 58 px sulla pagina 1 e 68 sulle altre; barra calcolata prima di `build()`: lo schermo mostrava 9 righe, il ridisegno successivo (coda) 8, e la riga sotto il dito cambiava | `keep_height` nella barra della scheda, barra rifatta dopo `build()`, tocco per id del capitolo | bae34f4 | `test_ui_smoke` «N-01/N-02»; emulatore: serie di prova da 300 capitoli, «Vai a 182» → tocco → pagina «CAPITOLO 182» | N01/dopo_03…05 | 0.14.0 | — |
| N-02 (§9) | P1 | Totale delle pagine dei capitoli coerente | **Fatto** | Stessa causa di N-01 (altezza disponibile diversa tra pagina 1 e successive); cache dell'intestazione con firma incompleta | Altezza costante; firma con titolo, autore, stato, novità | bae34f4 | copertura di ogni pagina senza salti/ripetizioni, due ordini, filtro | N01, N07 (One Piece 1/151, 114/151; Paperwhite 2/151) | 0.14.0 | — |
| N-03 (§10) | P1 | Ritorno dalla lettura nello stesso punto | **Fatto** | La finestra si chiudeva per il lettore e al ritorno si riapriva la scheda da zero (pagina 1, filtro perso, «indietro» alla Libreria) | `App:snapshot`/`App:restore`: le pile di schermate sopravvivono; `on_restore` per scheda, Download, Ricerca; ancora dell'elenco stabile | bae34f4 | `test_ui_smoke` «N-03» (anche disegno ad altra misura); emulatore con LibriMela | N03/dopo_01…03 (pagina 23 → lettura → pagina 23) | 0.14.0 | Ritorno da Home/Libreria di LibriMela («Riprendi» senza finestra di Tascabile): resta la scheda come prima, da riprovare |
| N-07 (§8) | P0 | Coda in pausa che riparte da sola | **Fatto** | `Bridge.read` chiamava `queue:resume()` per scaricare il capitolo da leggere: ripartiva tutta la coda | Lavoro `interactive` (solo lui con la coda in pausa), macchina a stati in `downloads/queue.lua` | 5bff804 | `test_downloads` «N-07», `test_ui_smoke` (nessun `resume`) ; emulatore: 297 in pausa, lettura online del cap. 300, 90 s: 297 in pausa, nessun CBZ nuovo | N07 | 0.14.0 | — |
| N-04, N-05 (§11) | P1 | Stati distinti: online, cache, scaricato, importato, in coda, in download, in pausa, fallito, mancante, danneggiato | Aperto | | | | | | | |
| N-06 (§12) | P1 | File mancanti o danneggiati | Aperto | | | | | | | |
| N-08 (§13) | P1 | Conferme delle azioni massive, «Svuota coda» | Aperto | | | | | | | |
| N-09 (§14) | P2 | Serie scaricate fuori dalla Libreria raggiungibili | Aperto | | | | | | | |
| N-10 | P2 | «+ Libreria» aggiunge senza avviso | Aperto | | | | | | | |
| N-11 (§29) | P2 | Cronologia con capitoli ripetuti | Aperto | | | | | | | |
| N-12 | P2 | Impostazioni che cambiano al primo tocco | Aperto | | | | | | | |
| N-13 (§15) | P1 | Stati di lettura coerenti, avanzamento della serie | Aperto | | | | | | | |
| N-14 (§16) | P1 | Offline in tutta l'applicazione | Aperto | | | | | | | |
| N-15 | P3 | «Vai al capitolo» da 1 a 358 con 359 capitoli | Aperto | | | | | | | |

## Fase D6.2 · integrazione con LibriMela

| ID | Prio | Requisito | Stato | Note |
|---|---|---|---|---|
| I-01 (§17) | P1 | Tendina dall'alto dentro Tascabile | Aperto | LibriMela 4.2.0 (UI API 1.4) la installa con `attach`; Tascabile: verificare, `enableTopDrawer` sulle finestre a tutto schermo senza `attach` |
| §18 | P1 | Navigazione globale (Home, Libreria, Esplora, Cerca, Altro) | Aperto | `currentTab` (1.4) per le finestre nate da Cerca; «Altro» di LibriMela dalla 4.2.0 |
| I-03, I-04 (§19) | P1 | Libreria unificata: azioni della serie da LibriMela | Aperto | Content API `actions(key, ctx)` esiste già: preferiti, stato, raccolte, libreria, download, aggiornamento |
| I-02 (§20) | P1 | Centro aggiornamenti | Parziale | `onTascabileCheckUpdates` nella 0.14.0; manca `librimelaUpdateStatus()` (contratto 4.2.0) |
| I-05 | P2 | «Altro» di Tascabile → «Impostazioni Tascabile» | Aperto | |
| I-06 | P3 | «0 min oggi» nella Home di LibriMela dopo letture di Tascabile | Aperto | Da verificare: statistiche di KOReader per i CBZ di Tascabile |
| §21 | — | `LIBRIMELA_API_REQUESTS.md` aggiornato | Aperto | |

## Fase D7 · redesign dal mockup approvato

| ID | Requisito | Stato |
|---|---|---|
| §22 | Esplora: icone, fonti, lingua, tipo, connessione | Aperto |
| §23, V-01, V-02 | Cataloghi e ricerca; chip con «▾» di testo; scelta attuale segnata sempre allo stesso modo | Aperto |
| §24 | Scheda serie compatta come nel mockup | Aperto |
| §25, V-12, V-13 | Elenco capitoli: intestazione persistente «Titolo / Capitoli», filtri a segmenti, indicatori uniformi | Aperto |
| §26, V-06 | Trama e dettagli a pagine misurate | Aperto |
| §27, V-07, V-08 | Download Manager come nel mockup | Aperto |
| §28, V-09 | Impostazioni Tascabile a categorie | Aperto |
| §29 | Cronologia | Aperto |
| §30, V-03…V-05 | Finestre secondarie uniformi | Aperto |
| V-10, V-11 | Copertine mancanti, etichetta «Offline» | Aperto |

## Fase E · stabilità, prestazioni, dati

| ID | Requisito | Stato |
|---|---|---|
| §31 | Revisione tecnica (callback di schermate chiuse, timer, refresh) | Parziale: `App:restore` riattacca le schermate; `refresh_if_current` già presente |
| §32 | Preservazione dei dati e migrazioni | Parziale: aggiornamento 0.13.0 → 0.14.0 con libreria, coda e progressi conservati |
| §33 | Collaudo (LibriMela corrente/precedente/assente, notte, Paperwhite…) | Parziale |
| §34 | Release intermedie | 0.14.0 pubblicata |

## Task aperti ereditati (NEXT_TASKS della 0.13.0)

| # | Task | Stato |
|---|---|---|
| 1 | Prova sul Kindle | Dell'utente (aggiornamento dall'updater) |
| 2 | Chip della Libreria con «▾» (L05) | → V-01 |
| 3 | Segno sulla scelta attuale (E03, E11) | → V-02 |
| 4 | Riga d'informazione nei download (D03) | → §27 |
| 5 | Avanzamento dell'aggiornamento (A32) | Aperto |
| 6 | Cronologia raggruppata | → N-11 |
| 7 | Spazio vuoto in Dettagli | → §26 |
| 8 | Raggio dei gruppi 12 contro 22 | Aperto |
