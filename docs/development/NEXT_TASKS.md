# Prossimi passi

Aggiornato il 07/12/2026 con la 0.15.0. Il programma completo e lo stato per requisito sono in
`COMPLETION_MATRIX.md`.

## Revisione definitiva · ancora aperto

1. **LibriMela 4.2.0** (UI API 1.4): tendina dall'alto sulle finestre a tutto schermo
   (`enableTopDrawer`), `currentTab`, `librimelaUpdateStatus()` per il centro aggiornamenti,
   `actions(key, ctx)` completa, «Altro» → «Impostazioni Tascabile»; prove con 4.1.2, 4.2.0, senza
   LibriMela e nei due ordini di aggiornamento.
2. **Redesign dal mockup**: scheda serie compatta, elenco capitoli con segmenti e intestazione
   «Titolo / Capitoli», trama e dettagli, Download Manager, Impostazioni a categorie (N-12),
   Cronologia raggruppata (N-11), Esplora.
3. **Finestre secondarie** (V-03…V-11), prestazioni, modalità notte, Paperwhite e modalità autonoma
   per ogni schermata nuova.
4. **Da provare nell'emulatore**: «Scarica di nuovo» da una fonte, sospensione e risveglio.
5. **Prova sul Kindle** dopo l'aggiornamento dalla Release.

# Storico · design «Mela»

Aggiornato il 07/12/2026 con la 0.13.0. Riferimenti alle voci di `UI_AUDIT.md` tra parentesi.

## Fatto nella 0.13.0

1. **Conferme e campi di testo** (M03, M05, A14): `Sheet.confirm` e `Sheet.input` ovunque; avviso Mela
   con titolo e verbo dell'azione; dentro LibriMela 1.3 i suoi `confirm`, `input`, `alert`, `toast`.
   I campi password restano InputDialog (l'API di LibriMela non li prevede).
2. **Barra delle pagine** (N05, N06): pulsanti tondi con icone; pressione lunga = prima/ultima pagina.
3. **Stati dei capitoli** (S07, S16): segni disegnati (letto, iniziato, nuovo, corrente, errore,
   in download, in pausa) e caselle di selezione disegnate.
4. **Risultati della ricerca** (E05): un gruppo per fonte con numero di risultati e «Mostra tutti»;
   errori con titolo per tipo e «Riprova»; offline una sola pagina.
5. **Trama e dettagli** (S05, S06): pagina propria, trama a pagine, gruppo Dettagli.
6. **Fine capitolo** (R04): foglio d'azioni Mela; `api.menu` dentro LibriMela.
7. **Cronologia** (L12, A02): sempre in Altro, e nel gruppo «Tascabile» di Esplora dentro LibriMela.
8. **Download** (D01, D04, D05): scheda di stato, coda, serie scaricate anche fuori libreria,
   aggiornamento dal vivo.
9. **Impostazioni e fonti** (A01, A09, A13, E12, E13): interruttori, gruppi, verifica della fonte.
10. **Offline ed errori** (E09, S18, U02, N09): pagina «Sei offline» con «Riprova» e «Apri la Libreria»,
    titoli per tipo di errore, nessun errore Lua a schermo.
11. **Navigazione dentro LibriMela** (N03, E01, I10): niente schede doppie; Esplora è la radice.
12. **UI Integration API 1.3 di LibriMela** (I11): adottata, con ripiego per la 1.2 e precedenti.
13. **Prova senza rete** nell'emulatore (`OFFLINE=1`).

## Ancora aperto

1. **Prova sul Kindle** dopo l'aggiornamento alla 0.13.0 dalla Release (Colorsoft; Paperwhite se possibile).
2. **Chip della Libreria** (L05): «▾» di testo → icona.
3. **Segno sulla scelta attuale** (E03, E11) nei menu di sezione e ordinamento.
4. **Riga d'informazione nei download** (D03): voce disattivata usata come testo.
5. **Avanzamento dell'aggiornamento** (A32): oggi nessun indicatore durante lo scaricamento.
6. **Cronologia**: una riga per ogni apertura dello stesso capitolo; valutare di raggruppare.
7. **Pagina Dettagli**: spazio vuoto in fondo alla prima pagina quando la trama è breve.
8. **Raggio dei gruppi**: 12 contro 22 di LibriMela, da riallineare se serve.
9. ~~Unire `feature/librimela-content` in `main`~~: fatto con la PR #2 il 07/12/2026.
