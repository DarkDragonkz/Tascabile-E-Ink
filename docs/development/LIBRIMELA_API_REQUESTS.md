# Richieste a LibriMela: widget condivisi

Data: 07/12/2026 · Tascabile 0.12.0 · LibriMela UI Integration API 1 (MINOR 1, alpha.12).

## Cosa offre oggi l'API

La UI Integration API (`librimela/integration/ui`) condivide colori, misure e caratteri (`tokens()`),
l'area libera (`area()`), le barre (`attach`, `update`, `setTab`, `on_refresh`), il foglio d'azioni
(`menu`), il pannello rapido e le icone (`iconFile`). **Non condivide i widget.**

Tascabile quindi ricostruisce i pezzi delle schermate di LibriMela con i widget di KOReader
(`tascabile/ui/components.lua`, sezione «design system Mela»): pulsante tondo, controllo segmentato,
gruppo di righe, campo di ricerca, intestazione grande. Funzionano uguali con e senza LibriMela.

## Aggiornamento: API 1.2 (LibriMela 4.0.0-alpha.13)

La richiesta n. 1 è arrivata in parte: `largeTitle`, `groupCaption`, `searchField`, `group`,
`segmented`, `roundButton` e le icone nelle voci di `menu`. Dalla 0.12.1 Tascabile li usa dentro
LibriMela (`C.lm_blocks()` in `ui/components.lua`, `LM.blocks()` in `ui/librimela.lua`), con i
propri componenti come alternativa. Restano aperte le richieste 2–6 e: righe con sottotitolo in
`group`, un'icona «indietro» a chevron, `roundButton` con contatore.

## Risposta di LibriMela (7/12/2026)

La sessione di LibriMela ha risposto punto per punto in `docs/development/TASCABILE_INTEGRATION_HANDOFF.md`,
sezione «Risposta alle richieste» (commit d94fa22 sul ramo `feature/librimela-4-standalone` di LibriMela):

- **1**: in parte con la MINOR 2 (vedi sopra); lo `switch` non c'è ancora.
- **2–4**: non servono funzioni nuove. Con LibriMela attivo, ConfirmBox, InputDialog e InfoMessage
  sono già ridisegnati dagli hook di `dialogs.lua` di LibriMela: Tascabile può continuare a usarli.
- **5–6**: non ancora; candidate per la MINOR 3.
- La regola qui sotto (controllare che la funzione esista, oltre a `MINOR >= 2`) è condivisa.

## Richieste

Nessuna è necessaria per la 0.12.0: tutte hanno già un'alternativa in Tascabile. Servono a non
duplicare il codice e a seguire LibriMela quando cambia aspetto.

| # | Richiesta | Perché | Alternativa attuale in Tascabile |
|---|---|---|---|
| 1 | Widget `round`, `segmented`, `group`/`row`, `switch` esposti dall'API (es. `API.widgets()`), con versione | Oggi sono copie: se LibriMela cambia raggio o grigi, Tascabile resta indietro | `C.round_button`, `C.segmented`, `C.group`, `C.row` |
| 2 | Conferma in stile foglio (`API.confirm(title, text, ok_label, on_ok)`) | Eliminare, ripristinare e installare usano ancora ConfirmBox di KOReader | ConfirmBox nativo |
| 3 | Campo di testo in un foglio (`API.input(title, hint, on_done)`) | Ricerca, «Vai al capitolo», nuova raccolta usano InputDialog nativo | InputDialog nativo |
| 4 | Avviso breve (`API.toast(text)`) | Gli InfoMessage di KOReader stonano nelle schermate LibriMela | InfoMessage nativo |
| 5 | Stato vuoto e avanzamento (`API.empty(...)`, `API.progress(...)`) | Stessa tipografia e stesso spazio dei vuoti di LibriMela | `C.empty_state`, barra di avanzamento propria |
| 6 | Visore di testo (trama, dettagli) in un foglio | La trama usa TextViewer nativo | TextViewer nativo |

## Regole per usarle quando arriveranno

- Controllare `API_VERSION == 1` e che la funzione esista prima di chiamarla (`MINOR` non basta).
- Tenere sempre l'alternativa: Tascabile deve funzionare con LibriMela alpha.11 e senza LibriMela.
- Nessun nome qui sopra esiste oggi nell'API: sono proposte, da concordare nel repository LibriMela.
