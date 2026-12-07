# Richieste a LibriMela: widget condivisi

Data: 07/12/2026 · Tascabile 0.20.1 · UI API 1.5 (LibriMela 4.10.0), LibriMela UI Integration API 1.4 (LibriMela 4.2.0) e
Content API 1.1 (LibriMela 4.3.0); provato con LibriMela 4.9.2, 4.7.0, 4.4.0 e 4.1.2. Le versioni
4.5–4.9.2 non portano contratti nuovi per Tascabile (CHANGELOG di LibriMela).

Nella 0.19.0 Tascabile usa anche `tokens().lengths.radius_card` per il raggio dei gruppi e sostituisce
con finestre proprie quelle native che LibriMela non ristila (TextViewer, PathChooser, QRMessage).
Per testo lungo, scelta di cartelle e QR LibriMela non offre widget: Tascabile li disegna con i
token di LibriMela e li sostituirà se l'API li aggiungerà.

## Riconciliazione finale con LibriMela 4.10.10 (08/12/2026, Tascabile 0.28.0)

Confronto con `KNOWN_LIMITATIONS.md` §5 di LibriMela (voci T-01…T-07 «Dipendono da Tascabile»),
`LIBRARY_PARITY.md`, `CONTENT_API.md` e il registro `content/registry.lua` della 4.10.10, letti in
sola lettura. Ogni voce è stata controllata nel codice prima di cambiarlo.

| Voce | Richiesta di LibriMela | Verifica nel codice di Tascabile 0.27.0 | Esito |
|---|---|---|---|
| T-01 (LM-020) | Titoli non troncati nel menu | `Sheet.clip_title` accorciava a 42 caratteri; il foglio di LibriMela gestisce da sé i titoli lunghi (`Actions.splitTitle`, dalla 4.0: oltre 34 caratteri il titolo va a capo nella scheda) | **Corretto nella 0.28.0**: titolo intero (`final28/r15`) |
| T-02 | `describe()` come `owns` con `device = true` | Il fornitore di LibriMela 1.1 dichiarava suoi (`owns`) i capitoli delle serie scaricate fuori libreria, ma `describe` usava la regola senza `device`: tendina e statistiche non li riconoscevano | **Corretto nella 0.28.0** |
| T-03 | Esportare «Da leggere» (`plan`) | `plan` senza letture dava già `status = "unread"` («Da leggere»); con un capitolo letto Tascabile stesso passa a «In lettura» | **Già fatto**: nessuna modifica; test aggiunto, emulatore `final28/r11` |
| T-04 | Dichiarare «Segna come letto» ed «Elimina capitoli» | Mancavano | **Corretto nella 0.28.0**: `mark_read` / `mark_unread` con `confirm`; `x_delete` con `destructive = true` e conferma (numero, spazio, file importati mai toccati) (`final28/r03`–`r08`, `r16`–`r18`) |
| T-05 | Fornire `updated_time` | Mancava | **Corretto nella 0.28.0**: data dell'ultimo capitolo in secondi; LibriMela 4.10.10 la usa per «Aggiornati» (Content API MINOR 2) (`final28/r32`) |
| T-06 | Nome leggibile per la fonte locale | `source` era `nil` per la fonte `local`: LibriMela mostrava «Tascabile» | **Corretto nella 0.28.0**: «File locali», come nella Libreria di Tascabile (`final28/r09`–`r11`) |
| T-07 | Rifare la foto p46 (ritorno da Alfa) | p46 mostrava Beta (FIN-001, documentato dalla 0.23.0) | **Prova rifatta**: Alfa › Riprendi → Alfa n. 3 → scheda di Alfa → griglia (`final28/r16`–`r23`) |
| INV-061 | C3 (ritorno alla scheda) | Come T-07 | Chiuso nell'emulatore da tutte e due le parti; Kindle |
| INV-060 | Due «Esplora» (K-12 di LibriMela) | Due copie di Tascabile caricate insieme: un fornitore per id, una sola «Esplora» | Non riprodotta (`final28/r24`, `r25`); Kindle |
| Segnalazione 13 | Altro e Cerca in orizzontale | — | Corretta in 4.10.6; verificata con 4.10.9 (`final28/r26`, `r27`) |
| Segnalazione 14 | Libreria in orizzontale | — | Riprodotta con 4.10.9 (`final28/r02`); **corretta in LibriMela 4.10.10** (`final28/r30`) |

Contratti: nessuno nuovo. `updated_time` è il campo facoltativo della Content API MINOR 2; il
fornitore di Tascabile usa il ramo 1.1 per ogni `MINOR >= 1`, quindi funziona con 4.3–4.10.10.

## Riconciliazione con LibriMela (finalizzazione, 07/12/2026)

Confronto con `docs/development/FINALIZATION_MATRIX.md` di LibriMela (commit 7324835, 4.10.6),
letto in sola lettura. Il repository di LibriMela non è stato modificato da qui.

| Voce | LibriMela 4.10.6 | Tascabile | Esito |
|---|---|---|---|
| LM-055 / LM-014 | **Chiuso**: filtro «Scaricati» (`R.onDevice`), «saved» non conta come offline | `storage = "downloaded"` solo con file veri sul dispositivo (0.16.0); dalla 0.23.0 la Libreria conta come il Download Manager e una serie con soli capitoli in cache dice «N in cache» | Allineati: stesso criterio dalle due parti |
| LM-032 | **Chiuso** (prova congiunta) | `LM.tab_for("search")` dalla 0.16.0 (`l18`–`l22`) | Allineati |
| LM-038b | **Chiuso** (prova congiunta) | `onTascabileCheckUpdates(done)` e `librimelaUpdateStatus()` (0.16.0, 0.20.0; `x03`, `x04`) | Allineati |
| LM-020 | «da fare nel repo di Tascabile»: titoli troncati nel menu | Troncamento **voluto** (V-04, 0.19.0): il titolo del foglio d'azioni passato a `api.menu` è accorciato a 42 caratteri con «…» perché il foglio di LibriMela lo andrebbe a capo sotto «Fine». Il titolo intero resta nella scheda della serie | Chiuso lato Tascabile come scelta di design. **Superato nella 0.28.0** (T-01): il foglio di LibriMela gestisce già i titoli lunghi, Tascabile passa il titolo intero |
| Segnalazione 13 | Chiusa in 4.10.6 (`Nav.fitRows`, Altro in orizzontale) | — | Da riprovare in orizzontale con LibriMela 4.10.6 |

### Segnalazione 14 (07/12/2026, prove di compatibilità della 0.25.0)

In orizzontale (`fm_rotation_mode = 1`, Colorsoft 1696×1272) la **Libreria** di LibriMela 4.10.6 con
4 colonne mette «Pagina 1 di 2» sopra la riga dei titoli, e il filo della barra di pagina attraversa le
copertine. Dentro la scheda di una serie di Tascabile, aperta dalla stessa Libreria, l'orizzontale è
corretto. Prova: `Tascabile_Final/compat/l02` (Libreria), `l03` (scheda di Tascabile). Va sistemato in
LibriMela; non è un contratto per Tascabile.

Aggiornamento dell'08/12/2026: ancora presente con LibriMela 4.10.9 (`final28/r02`, `r02z`;
con un filtro attivo i titoli finiscono anche sotto la barra delle schede, `r11`), **corretta in
LibriMela 4.10.10** (copertine più piccole in orizzontale, `final28/r30`).

## Stato: UI API 1.5 adottata (Tascabile 0.20.0)

LibriMela 4.10.0 (UI API MINOR 5, PR DarkDragonkz/LibriMela#19) ha fatto le richieste 7–12. Tascabile
0.20.0 le usa così, sempre con la verifica di `MINOR` e il ripiego di prima:

| # | In LibriMela 4.10.0 | In Tascabile 0.20.0 |
|---|---|---|
| 7 | `onTascabileCheckUpdates(done)`; la riga si rilegge per 2 minuti | `done` chiamata a controllo finito, dopo aver salvato l'esito (`Updater.check_now`) |
| 8 | Riga «Tascabile E-Ink» in Altro; `onTascabileOpenSettings()` se c'è | `onTascabileOpenSettings`: Impostazioni Tascabile sulla finestra aperta, o Tascabile aperto su Esplora con le impostazioni sopra |
| 9 | Pressione lunga sui minuti della Home: spiega le soglie | Niente da fare in Tascabile |
| 10 | `tokens().colors.highlight`, `tokens().highlight_on` | Il colore di richiamo dentro LibriMela viene da lì; con `highlight_on = false` inchiostro |
| 11 | `roundButton{ count, badge_outside = true }` | Pulsanti con un'icona di LibriMela (cerca, filtri, menu…): il contatore va a LibriMela. Download resta di Tascabile: LibriMela non ha l'icona |
| 12 | `checked = true` nelle voci di `menu` | La voce con «✓ » in testa diventa `checked = true` senza il segno nel testo |

Prove: test «UI API 1.5…» e «Richieste 7 e 8…»; emulatore con LibriMela 4.10.0 (`29_lm410`).

LibriMela 4.10.1 aggiunge l'icona `download` (`api.iconFile("download")`, MINOR invariata). Tascabile
0.20.1 la usa: il pulsante Download diventa il `roundButton` di LibriMela con il contatore fuori
dall'icona, e le righe con l'icona download usano lo stesso file. Senza `iconFile` o senza il file
resta l'icona di Tascabile (test «LibriMela 4.10.1…», emulatore `31_lm4101`).

### Segnalazione (07/12/2026, prove della 0.22.0)

| # | Cosa | Dove si vede |
|---|---|---|
| 13 | In orizzontale (`fm_rotation_mode = 1`, Colorsoft 1696×1272) la schermata **Altro** di LibriMela 4.10.1 esce dallo schermo: il gruppo «KOReader» finisce sotto la barra delle schede, senza pagine né scorrimento. Le schermate di Tascabile dentro LibriMela in orizzontale sono state sistemate nella 0.22.0 | `40_prove/r05` |

Non è un contratto per Tascabile: va sistemato in LibriMela.

## Stato: UI API 1.4 e Content API 1.1 adottate (Tascabile 0.16.0)

Fonti, lette in sola lettura dalla release v4.4.0 di LibriMela: `TASCABILE_INTEGRATION_HANDOFF.md`,
`UI_API.md` (MINOR 4), `CONTENT_API.md` (versione 1.1).

| Contratto di LibriMela | Dove lo usa Tascabile | Ripiego |
|---|---|---|
| `enableTopDrawer(window)` (1.4) | `Present.show` per ogni finestra con `covers_fullscreen`: selettori di cartelle di Impostazioni (cartella dei download, ripristino di un backup). La finestra principale ha già la tendina con `attach` | LibriMela 4.1 o assente: niente (`LM.enable_top_drawer` restituisce `false`) |
| `currentTab()` (1.4) | «Cerca nelle fonti di Tascabile» da Cerca: la scheda accesa resta Cerca (`LM.tab_for("search")`) | senza: la scheda è quella di prima (Libreria) |
| Scheda «Altro» (1.4) | la sezione «Altro» di Tascabile dentro LibriMela si chiama **«Impostazioni Tascabile»** (I-05) | da sola e in SimpleUI resta «Altro» |
| `librimelaUpdateStatus()` (contratto «Aggiornamenti» 4.2) | funzione sull'istanza del FileManager: `{ installed, latest, state, checked, error, note }` dall'ultimo controllo salvato (`update_status` nelle impostazioni); `offline` senza rete; dopo un'installazione `available` con «riavvia KOReader». Nessuna richiesta di rete | `onTascabileCheckUpdates` resta (4.1.1+) |
| Content API 1.1: `capabilities`, `item_actions`, `run` (4.3) | Riprendi, Apri la scheda, Mostra le novità, Scarica capitoli… (apre la scheda con il foglio di download), Aggiungi ai / Togli dai preferiti, Stato di lettura… (foglio con i 4 stati), Raccolte… (solo se ce ne sono), Aggiungi alla Libreria… (serie fuori libreria), Togli dalla Libreria (con il testo di conferma di Tascabile). Le scelte con un foglio rispondono con `done` | registro 1.0 (LibriMela ≤ 4.2) e SimpleUI: le righe `actions()` di prima, con un fornitore distinto per ospite |
| Content API 1.1: `status`, `progress`, `storage`, `favorite` della voce | stato da quello scelto in Tascabile (Da leggere → `unread`, In lettura, Completati → `finished`, Abbandonati → `abandoned`), altrimenti dai capitoli completati; `progress` = completati / capitoli (N-13), assente se nessuno è completato; `storage` come «Sul dispositivo» (importata, scaricata, in libreria, solo cache, online) | campi ignorati da chi non li conosce |
| Serie scaricate fuori dalla libreria (proposta LM-055/LM-014) | solo per LibriMela 1.1: compaiono come voci `storage = "downloaded"` e i loro file sono di Tascabile (`owns`); **non** vengono aggiunte alla libreria di Tascabile | SimpleUI: solo la libreria, come prima |
| `kind = "comic"` | anche dalla fonte, quando la serie non ha il tipo | |

Prove: `tests/test_simpleui_library.lua` («LibriMela 1.1…», «LibriMela 1.4…», «I-05…»),
`tests/test_update.lua` («stato per LibriMela»); emulatore con LibriMela 4.4.0 e 4.1.2
(`TEST_RESULTS.md`, 0.16.0).

### Richieste nuove (07/12/2026, dopo le prove con LibriMela 4.4.0)

| # | Richiesta | Osservato | Effetto oggi |
|---|---|---|---|
| 7 | Rileggere `librimelaUpdateStatus()` quando si chiude il messaggio di «Controlla» (o passare a `onTascabileCheckUpdates` una funzione `done`) | Dopo «Controlla» la riga resta «Mai controllato» finché non si esce e si rientra in Aggiornamenti | Stato giusto solo alla riapertura |
| 8 | Voce «Tascabile E-Ink» in Altro (citata nel documento di consegna) | In LibriMela 4.4.0 la schermata Altro non la mostra; le impostazioni di Tascabile restano in Esplora › ingranaggio | Nessuno: Tascabile non ne dipende |
| 9 | Statistiche nella Home («min oggi») | Contano le statistiche di KOReader: la prima pagina di un documento non ha tempo finché non si gira, le pagine sotto i 5 secondi sono scartate. Per i capitoli di Tascabile il tempo viene registrato (prova del 07/12: 10 s e 22 s per due pagine) | I-06: non è un difetto di Tascabile; eventualmente LibriMela può spiegarlo nella Home |
| 10 | Colore di richiamo nei token (per esempio `tokens().colors.highlight`) | `tokens().colors.accent` è nero; l'arancione è `UI.ACCENT`, interno a LibriMela. Tascabile 0.17.0 scrive lo stesso valore (`#E8590C`) nel proprio tema e lo usa solo con i colori attivi | Se LibriMela cambia l'arancione, Tascabile resta con quello vecchio |
| 11 | Badge di `roundButton`: disco nell'angolo fuori dall'icona e «99+» oltre 99, come dice il documento di consegna | Con LibriMela 4.4 e 4.7 `count = 294` scrive «294» in un disco largo che copre la freccia di download | Tascabile 0.18.0 disegna da sé i pulsanti con un contatore (stesso aspetto, badge piccolo nell'angolo); senza contatore usa ancora `roundButton` di LibriMela |
| 12 | Voce scelta nei fogli `menu` (per esempio `checked = true`, disegnata come il segno di LibriMela) | La scelta attuale si può segnare solo con «✓ » nel testo; il foglio Mela di Tascabile la disegna invece con il segno a destra e il grassetto | Dentro LibriMela il segno è «✓ » all'inizio della voce, fuori è a destra: uniforme in ciascun ambiente, non tra i due |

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
