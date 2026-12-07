# Richieste a LibriMela: widget condivisi

Data: 07/12/2026 · Tascabile 0.13.0 · LibriMela UI Integration API 1.3 (LibriMela 4.1.0).

## Stato: API 1.3 adottata (Tascabile 0.13.0)

LibriMela 4.1.0 ha pubblicato la MINOR 3 (consegna in `docs/development/TASCABILE_INTEGRATION_HANDOFF.md`
di LibriMela, letta in sola lettura). Tascabile la usa dentro LibriMela tramite `LM.v13(nome)`
(`ui/librimela.lua`: mattoni disponibili, `MINOR >= 3` e funzione presente) e `C.lm13(nome)`:

| Funzione 1.3 | Dove la usa Tascabile | Ripiego (1.2, alpha.11, senza LibriMela) |
|---|---|---|
| `switch` | `C.switch` (Altro, Fonti) | interruttore disegnato da Tascabile |
| `progressBar` | `C.progress` (Download, Home) | barra propria |
| `emptyState`, `errorState` | `C.empty_state`, `C.error_state` (senza azione secondaria) | stato vuoto ed errore Mela; con «Apri la Libreria» sempre quello di Tascabile |
| `backButton` | `C.large_header` (indietro a chevron) | pulsante tondo |
| `roundButton{ count }` | pulsante Download con contatore (Esplora, Libreria) | pulsante tondo con numero disegnato da Tascabile |
| `confirm` | `Sheet.confirm` | avviso Mela con «Annulla» |
| `alert`, `toast` | `Sheet.message` (titolo in testa al testo) | avviso Mela |
| `input` | `Sheet.input` (tranne password e descrizioni) | InputDialog nativo |

Ogni chiamata è in `pcall`: se la funzione manca, restituisce `nil` o va in errore, Tascabile usa il
ripiego. Prove automatiche in `tests/test_ui_smoke.lua` («LibriMela 1.3»); prova in emulatore con
LibriMela 4.1.0 e 4.0.1 (vedi `TEST_RESULTS.md`).

**LibriMela 4.1.1 · Altro › Aggiornamenti.** La riga «Tascabile» chiama `onTascabileCheckUpdates()` se
`type(fm.tascabile.onTascabileCheckUpdates) == "function"`. KOReader però avvolge ogni gestore `on…` dei
plugin in una tabella chiamabile (`HandlerSandbox` in `frontend/pluginloader.lua`): con il solo metodo
della classe la riga non compariva (nemmeno quella di ripiego con `onTascabileOpen`). Tascabile mette
sull'istanza del FileManager una funzione vera con lo stesso nome; segnalato a LibriMela, che può
accettare anche le tabelle con `__call` o mandare l'evento `TascabileCheckUpdates`. LibriMela **4.1.2** lo fa
(`Nav.callable`): provato nell'emulatore con il ramo di Tascabile e con la release 0.13.0 (riga di ripiego).

Esito delle richieste qui sotto (risposta di LibriMela, sezione «Risposta alle richieste di Tascabile»):
**1–5 fatte**, **6 non fatta per scelta** (il TextViewer di KOReader ha scorrimento, ricerca e selezione;
con LibriMela attivo è già ridisegnato): Tascabile ha comunque spostato trama e dettagli in una pagina
propria (S05, S06), e usa il TextViewer solo dove serve.


## Cosa offriva l'API 1 (MINOR 1, alpha.12)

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

## Regole per usarle

- Controllare `API_VERSION == 1` e che la funzione esista prima di chiamarla (`MINOR` non basta).
- Tenere sempre l'alternativa: Tascabile deve funzionare con LibriMela alpha.11 e senza LibriMela.
- Nessun nome qui sopra esiste oggi nell'API: sono proposte, da concordare nel repository LibriMela.
