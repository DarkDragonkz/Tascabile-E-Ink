# Prossimi passi

Aggiornato il 07/12/2026 con la 0.22.0. Il programma completo e lo stato per requisito sono in
`COMPLETION_MATRIX.md`: tutti i punti della revisione definitiva e del collaudo reale (Fase F) sono
fatti, con le eccezioni tecniche documentate lì.

## Ancora aperto

1. **Prova sul Kindle** dopo l'aggiornamento dalla Release 0.22.1 (Colorsoft; Paperwhite se
   possibile). È la verifica che l'emulatore non sostituisce: refresh E-Ink reale, velocità, Wi-Fi
   che cade davvero, riposo e risveglio del Kindle con un download in corso (nell'emulatore: gateway
   di prova fermato e F2), riavvio dopo l'aggiornamento (nell'emulatore KOReader si chiude e va
   riaperto). Con la 0.21.0 l'utente ha confermato che le immagini di Read Comics Online arrivano dal
   gateway.
2. **LibriMela**: segnalazione 13 (Altro esce dallo schermo in orizzontale,
   `LIBRIMELA_API_REQUESTS.md`). Da sistemare in LibriMela, non da qui.
3. ~~**Mai eseguiti nell'emulatore**~~: fatti nella 0.22.0 con il Network Gateway di prova (scheda
   Download durante download veri, coda in pausa e lettura online, «Scarica di nuovo», sospensione e
   risveglio, backup e ripristino, OTA con l'avanzamento, orientamento orizzontale, gateway non
   disponibile). Restano fuori solo i download dalle fonti reali, per scelta.

## Storico della revisione definitiva

- 0.14.0: N-01, N-02, N-03, N-07. 0.15.0: N-04…N-10, N-13…N-15. 0.16.0: integrazione con
  LibriMela (I-01…I-06, §18, §21). 0.17.0: scheda serie, capitoli, trama (§24–§26). 0.18.0: Download,
  Impostazioni, Cronologia, Esplora (§22, §27–§29). 0.19.0: finestre secondarie, cataloghi e ricerca,
  revisione tecnica e prestazioni (§23, §30, §31, V-03…V-05, V-10, V-11, A32, task 8).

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
2. ~~**Chip della Libreria** (L05)~~: fatto nella 0.18.0.
3. ~~**Segno sulla scelta attuale** (E03, E11)~~: fatto nella 0.18.0.
4. ~~**Riga d'informazione nei download** (D03)~~: fatto nella 0.18.0.
5. ~~**Avanzamento dell'aggiornamento** (A32)~~: fatto nella 0.19.0.
6. ~~**Cronologia**~~: fatto nella 0.18.0.
7. ~~**Pagina Dettagli**~~: fatto nella 0.17.0.
8. ~~**Raggio dei gruppi**~~: fatto nella 0.19.0 (token `radius_card` di LibriMela).
9. ~~Unire `feature/librimela-content` in `main`~~: fatto con la PR #2 il 07/12/2026.
