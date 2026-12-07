# Inventario delle interfacce di Tascabile E-Ink (bozza)

Data: 07/12/2026 · Versione: 0.12.0-alpha.4 · Ricavato solo dal codice (`tascabile.koplugin/main.lua`, `tascabile/ui/`, `tascabile/reader/bridge.lua`, `tascabile/core/updater.lua`) al commit 9b7900b: non comprende le modifiche non ancora committate (es. intestazione «Mela» della scheda serie, in lavorazione il 07/12).

Stato del passaggio al design «Mela» (aggiornato dopo la 0.12.0): `VISUAL_REVIEW.md`, `NEXT_TASKS.md`, screenshot in `ui-audit/`.

Elenca ogni schermata, finestra, menu e messaggio che il codice può mostrare, per area. Serve da base per le prove nell'emulatore e per il passaggio a un design in stile Apple Books (LibriMela).
Le colonne da "Screenshot prima" a "Stato" sono vuote (—): si compilano dopo le prove.

**Legenda delle colonne**
- **ID**: lettera dell'area + numero (N navigazione, L libreria, U novità, E esplora, S scheda serie, R lettore, D download, A altro, M messaggi, I integrazioni).
- **Modulo**: file (sotto `tascabile/ui/` se non indicato) e funzione.
- **Percorso**: tocchi dall'apertura. *Avvio* = Home in modalità autonoma, Libreria dentro SimpleUI o LibriMela (lì non c'è la Home).
- **Modalità**: *Tutte* = stesso comportamento; *Aut.* = Tascabile da solo (stili A Mela, B Scaffale, C Indice); *SUI* = dentro SimpleUI; *LM* = dentro LibriMela 4; *Menu* = ButtonDialog nativo in Aut./SUI, foglio d'azioni di LibriMela in LM (`app.lua:menu`).
- **Funzioni**: cosa si può fare. **Note sul codice**: widget nativi non stilizzati, testi o misure fisse (misure in dp, scalate con `C.px`).

## 1. Navigazione e barre

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| N01 | Finestra principale | app.lua:init/rebuild | ☰ → Tascabile, azione rapida, gesto | Aut.: 4 sezioni con Home. SUI/LM: niente Home, sezioni Libreria · Novità · Esplora · Altro dentro le barre dell'ospite | Una pila di schermate per sezione; refresh full ogni N cambi | A tutto schermo; refresh full ogni `full_refresh_every` (6) | — | — | — | — | — | — | — |
| N02 | Barra superiore | components.lua:top_bar | Ogni schermata | Aut.: × chiude sulle radici, ‹ indietro sotto. SUI/LM: radici con schede (N03) | Titolo, indietro/chiudi, icone azione con numero | Altezza 64, slot 52, icone 30; titolo 26 (22 SUI), 18 maiuscolo nello stile C | — | — | — | — | — | — | — |
| N03 | Barra del titolo a schede | components.lua:tab_bar | Radice di ogni sezione | Solo SUI e LM | Libreria · Novità · Esplora · Altro, attiva in grassetto sottolineata; azioni a destra | Altezza 56, testo 21, spazio 22, riga 3; nessun controllo se schede e azioni non entrano | — | — | — | — | — | — | — |
| N04 | Barra in basso | components.lua:bottom_nav/nav_cell | Sempre visibile | Solo Aut. | Home, Libreria, Esplora, Altro; tocco sulla sezione attiva = torna alla radice | Altezza 72; A: icone + lineetta accento 28×3; B: pillola 60×34; C: solo testo | — | — | — | — | — | — | — |
| N05 | Barra delle pagine | components.lua:pager | Elenchi con più pagine | Aut. | ‹ › pagina, pressione lunga = prima/ultima, tocco su "2 / 7" → N07 | Frecce come testo "‹ ›" corpo 30, lati 80, altezza 48 | — | — | — | — | — | — | — |
| N06 | Barra delle pagine "sui" | components.lua:pager (`pager = "sui"`) | Come N05 | SUI e LM | « ‹ "Pagina X di Y" › » | Glifi di testo corpo 24, lati 64 | — | — | — | — | — | — | — |
| N07 | Vai alla pagina | components.lua:pager → ask | Tocco sul numero di pagina | Tutte | Tastiera numerica, "Vai" | InputDialog nativo | — | — | — | — | — | — | — |
| N08 | Gesti e tasti | app.lua:onSwipeTascabile/onBackTascabile | Swipe o tasti pagina/indietro | Tutte | Swipe = pagina; swipe → senza pagine = indietro | Nessun elemento grafico | — | — | — | — | — | — | — |
| N09 | Errore della schermata | app.lua:rebuild (pcall) | Una schermata va in errore | Tutte | "Si è verificato un errore" + testo tecnico | empty_state; mostra il messaggio Lua grezzo | — | — | — | — | — | — | — |

## 2. Libreria (con Home e Cronologia)

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| L01 | Home stile A (Mela) | screens/home.lua:build_library | Avvio | Solo Aut. | "Continua a leggere" (3 copertine; tocco riprende, pressione lunga apre la scheda), "Cronologia ›", "Novità nella tua libreria" (3 righe + "Tutte ›") o "Esplora" (fonti, Ultimi aggiornamenti, Download, Gestione delle fonti); barra: 🔍 e ⚙ (→ Altro) | Miniature 44×66, righe 80; link delle fonti tolti se superano il 45% dell'altezza | — | — | — | — | — | — | — |
| L02 | Home stile B (Scaffale) | home.lua:build_shelf/segments | Avvio | Solo Aut. | Segmenti In lettura / Novità · N / Tutte; griglia 4 colonne paginata con numero di nuovi | Segmenti raggio 8 fisso, bordo 1.5, altezza 44 | — | — | — | — | — | — | — |
| L03 | Home stile C (Indice) | home.lua:build_index/index_row | Avvio | Solo Aut. | "Riprendi" (titolo 36, barra, pulsante), elenchi numerati In lettura, Usciti da poco, Esplora | Numeri mono "01", righe 56 | — | — | — | — | — | — | — |
| L04 | Home vuota | home.lua (tre stili) | Avvio senza letture | Solo Aut. | Testi guida "Qui compariranno…", "Nessun nuovo capitolo…" | Testo 16-17 grigio in riquadri fissi 160/200 | — | — | — | — | — | — | — |
| L05 | Libreria | screens/library.lua:build | Barra in basso → Libreria (SUI/LM: avvio) | Tutte | Chip filtro "▾" e ordine "▾", numero di serie; griglia 2-4 colonne o elenco, paginata; barra: 🔍, ↓ con numero in coda, griglia/elenco | Barra filtri 56; chip con "▾" di testo | — | — | — | — | — | — | — |
| L06 | Libreria vuota / filtro vuoto | library.lua:build | Libreria senza serie o con filtro vuoto | Tutte | "La libreria è vuota" + Esplora; "Nessuna serie con questo filtro" + Mostra tutti | empty_state, pulsante largo 240 fisso | — | — | — | — | — | — | — |
| L07 | Menu Mostra (filtri) | library.lua:choose_filter | L05 → chip filtro | Menu | 9 filtri, raccolte, fonti, File locali, "Gestisci raccolte…" | Scelta attuale segnata con "✓ " nel testo | — | — | — | — | — | — | — |
| L08 | Menu Ordina per | library.lua:choose_sort | L05 → chip ordine | Menu | 6 ordinamenti + "Colonne: N (tocca per M)" | Colonne a ciclo 2 → 3 → 4 → 2 | — | — | — | — | — | — | — |
| L09 | Raccolte | library.lua:manage_collections | L07 → Gestisci raccolte… | Menu | + Nuova raccolta… (L10), Elimina "nome" (conferma) | — | — | — | — | — | — | — | — |
| L10 | Nuova raccolta | app.lua:prompt | L09 o S14 → + Nuova raccolta… | Tutte | Campo "Nome", Crea; errore come avviso | InputDialog nativo | — | — | — | — | — | — | — |
| L11 | Menu della serie (pressione lunga) | library.lua:entry_menu | L05 → pressione lunga su una serie | Menu | Apri scheda, Preferiti, 4 stati di lettura, Rimuovi dalla libreria (conferma) | — | — | — | — | — | — | — | — |
| L12 | Cronologia | screens/history.lua:build | Aut.: L01 → Cronologia ›; SUI/LM: Altro → Cronologia | Aut. solo dalla Home stile A | Ultimi capitoli (data, %), tocco legge, pressione lunga apre la scheda; vuota: "Cronologia vuota" | Elenco con miniature 56×84, righe 96 | — | — | — | — | — | — | — |

## 3. Novità

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| U01 | Aggiornamenti / Novità | screens/updates.lua:build/rows | Aut.: L01 → Tutte › o Ultimi aggiornamenti; L03 → Esplora; SUI/LM: scheda Novità | Titolo "Novità" in SUI/LM, "Aggiornamenti" in Aut. | ↻ avvia il controllo; serie con nuovi capitoli, tocco = scheda filtrata su "Nuovi"; paginata | Righe 88, miniature 48×72 | — | — | — | — | — | — | — |
| U02 | Controllo in corso / esito | updates.lua:start/build | U01 → ↻ | Tutte | "Controllo in corso: X di Y serie", poi "Controllate N serie · E errori" e fino a 3 errori | Solo testo, nessun annulla; errori corpo 13 | — | — | — | — | — | — | — |
| U03 | Nessun nuovo capitolo | updates.lua:build | U01 senza novità | Tutte | "Nessun nuovo capitolo" (+ "La libreria è aggiornata.") o invito "Tocca ↻…" | empty_state alto 260 fisso | — | — | — | — | — | — | — |

## 4. Esplora, fonti, cataloghi, ricerca

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| E01 | Esplora | screens/explore.lua:build | Barra in basso / scheda → Esplora | Tutte; in LM anche la scheda Esplora di LibriMela | Campo "Cerca titoli" (→ E04), riga "Cerca in" (→ E03), fonti attive con lingua, tipo, "⚠ accesso limitato" / "via gateway" | Campo: riquadro raggio 8 fisso, bordo grigio, testo 18 | — | — | — | — | — | — | — |
| E02 | Esplora senza fonti | explore.lua:build | Tutte le fonti spente | Tutte | "Nessuna fonte attiva" + Gestisci fonti | empty_state 300 | — | — | — | — | — | — | — |
| E03 | Menu Cerca in | explore.lua:choose_scope | E01 → Cerca in | Menu | Tutte le fonti / una fonte | Nessun segno sulla scelta attuale | — | — | — | — | — | — | — |
| E04 | Ricerca globale (dialogo) | explore.lua:global_search → app.prompt | 🔍 in Home, Libreria, Esplora, risultati; campo di E01 | Tutte | "Cerca manga e comics", Cerca; porta in Esplora | InputDialog nativo | — | — | — | — | — | — | — |
| E05 | Risultati della ricerca | screens/search.lua:build | E04 → Cerca | Tutte | Gruppi per fonte: "Ricerca in corso…", errore, "Nessun risultato", fino a 3 risultati, "Tutti ›" → E08 | Altezze stimate fisse 66/90/97 | — | — | — | — | — | — | — |
| E06 | Pagina della fonte | screens/source.lua:build | E01 → una fonte | Tutte | Lingua · tipo · dominio, avviso ⚠, Cataloghi, "Cerca in <fonte>", 🔍 | Avviso solo testo | — | — | — | — | — | — | — |
| E07 | Cerca in una fonte | source.lua:search, catalog.lua:search_here | E06 → Cerca; E08 → 🔍 | Tutte | "Cerca in <fonte>", Cerca | InputDialog nativo | — | — | — | — | — | — | — |
| E08 | Catalogo / ricerca di una fonte | screens/catalog.lua:build | E06 → catalogo; L01/L03 → link fonte; E05 → Tutti › | Tutte | Griglia paginata, carica le pagine del sito sfogliando; barra: filtro (se la fonte ne ha) e 🔍 | Colonne da `library_columns` | — | — | — | — | — | — | — |
| E09 | Catalogo: caricamento, errore, vuoto | catalog.lua:build | E08 | Tutte | "Caricamento…" + fonte; "Impossibile caricare" + Riprova; "Nessun risultato" / "Questa lista è vuota." | Caricamento solo testo, nessun indicatore | — | — | — | — | — | — | — |
| E10 | Filtri del catalogo | catalog.lua:edit_filters | E08 → icona filtro | Menu | Una riga per filtro "Nome: valore", Azzera filtri | Due livelli di menu | — | — | — | — | — | — | — |
| E11 | Valore di un filtro | catalog.lua:edit_filters (choices) | E10 → filtro | Menu | "Qualsiasi" + opzioni della fonte | Nessun segno sul valore attuale | — | — | — | — | — | — | — |
| E12 | Gestione delle fonti | screens/sources.lua:build | Altro → Gestione delle fonti; L01/L03; E02 | Tutte | Per fonte: dati, avviso, "Attiva ✓"/"Disattivata", "Verifica connessione"; nota legale in fondo | Pulsanti a metà larghezza; "✓" nel testo | — | — | — | — | — | — | — |
| E13 | Verifica della fonte | sources.lua:check | E12 → Verifica connessione | Tutte | "Verifica in corso…", "Raggiungibile · N titoli…", "Non raggiungibile: …" | Esito come testo nella pagina | — | — | — | — | — | — | — |

## 5. Scheda serie e capitoli

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| S01 | Intestazione stile A | screens/series.lua:header_library | Tocco su una serie (libreria, Home, catalogo, risultati, Novità) | Aut. stile A | Copertina centrata, titolo serif 26, dati; Riprendi/Leggi/Inizia; "↓" (S13); "+"/"✓" (S09, pressione lunga = aggiungi/rimuovi); trama in 2 righe → S05 | Copertina 16% della larghezza; "↓ + ✓" come testo in pulsanti 50×50 | — | — | — | — | — | — | — |
| S02 | Intestazione stile B | series.lua:header_shelf | Come S01 | Aut. stile B | Copertina a sinistra, chip stato/fonte/lingua, conteggi, pulsante + "✓/+" e "↓" | Chip 13, copertina 22% | — | — | — | — | — | — | — |
| S03 | Intestazione stile C | series.lua:header_index | Come S01 | Aut. stile C | Titolo 32, tabella Stato/Fonte/Capitoli, pulsante "→", link "Scarica…" e stato | Nessuna trama in pagina 1 | — | — | — | — | — | — | — |
| S04 | Intestazione integrata | series.lua:header_simpleui | Come S01 | SUI (copertina con ombra) e LM (bordo sottile) | Pulsante nero principale; "✓ In libreria ▾"/"+ Libreria", "Scarica ▾", "Dettagli ›" | Copertina 20%; trama spostata in S06 | — | — | — | — | — | — | — |
| S05 | Trama completa | series.lua:show_description | S01/S02 → trama; "Mostra trama ›" (A, B, C) | Solo Aut. | Trama + generi | TextViewer nativo | — | — | — | — | — | — | — |
| S06 | Dettagli | series.lua:show_details | S04 → Dettagli › | SUI e LM | Autore, disegni, stato, fonte, lingua, capitoli, "Sul Kindle", generi, altri titoli (max 5), trama | TextViewer nativo; testo "Sul Kindle" fisso | — | — | — | — | — | — | — |
| S07 | Elenco capitoli e riga d'accesso | series.lua:build/access_bar/chapter_row | Scheda serie | Tutte | Filtro ▾ (S08), "Recenti ▾"/"Dal primo ▴", "In lettura", "Vai a…" (S10); riga conteggi/stato; segni ✓ ◐ ● ○ ▶; tocco legge, pressione lunga S12; paginato | Segni Unicode; righe 60 (54 stile B); pulsanti 42 corpo 15 | — | — | — | — | — | — | — |
| S08 | Mostra capitoli (filtro) | series.lua:filter_menu | S07 → filtro | Menu | Tutti, Non letti, Scaricati, Nuovi | "✓ " nel testo | — | — | — | — | — | — | — |
| S09 | Stato di lettura | series.lua:status_menu | S01-S04 → stato; S11 → Stato di lettura… | Menu | In lettura, Da leggere, Completati, Abbandonati | Se fuori libreria il pulsante aggiunge (avviso "Aggiunto alla libreria") | — | — | — | — | — | — | — |
| S10 | Vai al capitolo | series.lua:ask_chapter | S07 → Vai a… | Tutte | "Numero, da X a Y"; evidenzia ▶; avvisi "Capitolo più vicino…" / "Nessun capitolo trovato" | InputDialog nativo, tastiera testo | — | — | — | — | — | — | — |
| S11 | Menu "…" della serie | series.lua:more_menu | Scheda → icona … | Menu | Aggiorna informazioni, Rileggi dal primo, Segna novità viste, Stato…, Preferiti, Raccolte…, Segna tutto letto / non letto, Elimina scaricati…, Seleziona capitoli…, QR, Aggiungi/Rimuovi libreria | 12 voci in un solo elenco | — | — | — | — | — | — | — |
| S12 | Menu del capitolo (pressione lunga) | series.lua:chapter_menu | S07 → pressione lunga | Menu | Leggi, Segna letto/non letto, Segna letti fino a qui, Elimina file / Annulla download / Scarica, Seleziona più capitoli | — | — | — | — | — | — | — | — |
| S13 | Scarica capitoli | series.lua:download_menu | S01/S02 "↓", S03 "Scarica…", S04 "Scarica ▾" | Menu | Dopo "Vai a": 5/10/25 da X; Prossimi 5/10; Tutti i non letti; Tutti (N) con conferma; Seleziona… | Serie locale: solo avviso | — | — | — | — | — | — | — |
| S14 | Raccolte della serie | series.lua:collections_menu | S11 → Raccolte… | Menu | Raccolte con ✓, + Nuova raccolta… (L10) | — | — | — | — | — | — | — | — |
| S15 | Elimina scaricati della serie | series.lua:delete_menu | S11 → Elimina capitoli scaricati… | Menu + conferma | Già letti (N), Tutti gli scaricati (N), Seleziona capitoli… | Nessuno scaricato: solo avviso | — | — | — | — | — | — | — |
| S16 | Selezione multipla | series.lua:top_bar (selecting)/chapter_row | S11, S12, S13 o S15 → Seleziona… | Tutte | Titolo "N selezionati"; ↓ scarica, 🗑 elimina (conferma), ✓ segna letti, × esce; righe ☐/☑ | Segni ☐☑ di testo; nessun "seleziona tutti" | — | — | — | — | — | — | — |
| S17 | QR della fonte | series.lua:more_menu (QRMessage) | S11 → Riferimento alla fonte (QR) | Tutte | QR dell'indirizzo della serie | QRMessage nativo, lato 70% dello schermo | — | — | — | — | — | — | — |
| S18 | Scheda: caricamento, errore, vuota | series.lua:build/access_bar | Scheda senza capitoli o con errore | Tutte | "Caricamento dei capitoli…", "aggiornamento dalla fonte…", errore nella riga info, "Nessun capitolo disponibile", "Nessun capitolo: <filtro>" + Mostra tutti | Testo 17 grigio, altezze fisse 70/120 | — | — | — | — | — | — | — |
| S19 | Rimuovi dalla libreria | series.lua:toggle_library | Pressione lunga su "+/✓"; S11 → Rimuovi | Tutte | Conferma "Rimuovi"; aggiunta = avviso | ConfirmBox nativo | — | — | — | — | — | — | — |

## 6. Lettore e ritorno

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| R01 | Preparazione del capitolo | reader/bridge.lua:read | Tocco su un capitolo non scaricato | Tutte | "Preparazione del capitolo… Tocca per annullare", poi apre il lettore | InfoMessage nativo, senza avanzamento | — | — | — | — | — | — | — |
| R02 | Errori di apertura | bridge.lua:read/open_file | Download o apertura falliti | Tutte | "Impossibile aprire il capitolo…", "…nel lettore.", "Il file di questo capitolo non è più sul dispositivo." | InfoMessage nativo | — | — | — | — | — | — | — |
| R03 | Lettore di KOReader | bridge.lua:open_file; main.lua:onReaderReady/hide_footer | Dopo R01 o capitolo scaricato | Tutte | Lettore nativo; direzione manga, zoom pagina/larghezza, barra di stato nascosta se scelto | Non disegnato da Tascabile | — | — | — | — | — | — | — |
| R04 | Fine del capitolo | main.lua:handle_chapter_end | Ultima pagina con "Fine del capitolo: Capitolo successivo" | Tutte (anche in LM) | "Capitolo finito.": Capitolo successivo: X (da scaricare), Torna a Tascabile, Resta qui | ButtonDialog nativo | — | — | — | — | — | — | — |
| R05 | Menu ☰ nel lettore | main.lua:addToMainMenu | Lettore → ☰ → Tascabile | Tutte | Apri Tascabile (sulla scheda), Capitolo successivo / precedente, Conserva questo capitolo nei download, Inverti la direzione di lettura | Menu nativo di KOReader | — | — | — | — | — | — | — |
| R06 | Messaggi del lettore | main.lua:adjacent/addToMainMenu | R05 o azioni gesto | Tutte | "Questo file non fa parte…", "…ultimo capitolo disponibile.", "…primo capitolo.", "Capitolo conservato…" / "Impossibile conservare…" | InfoMessage nativo, 3 s | — | — | — | — | — | — | — |
| R07 | Ritorno dal lettore | main.lua:init (state.reopen)/onCloseDocument | Chiudere il capitolo | Aut./SUI/LM: riapre la scheda (dentro la Library se aperta da lì); da Home di SUI: niente | Riapre la scheda se "Torna a Tascabile dopo la lettura" o scelta in R04 | — | — | — | — | — | — | — | — |
| R08 | Voce ☰ nel file manager | main.lua:addToMainMenu | ☰ → Tascabile | Tutte | Apre Tascabile | Menu nativo | — | — | — | — | — | — | — |
| R09 | Azioni per gesti | main.lua:onDispatcherRegisterActions | Impostazioni gesti di KOReader | Tutte | "Tascabile: apri", "capitolo successivo", "capitolo precedente" | Nessuna interfaccia propria | — | — | — | — | — | — | — |

## 7. Download

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| D01 | Download | screens/downloads.lua:build | L05 → ↓; L01/L03 → Download; Altro → Coda dei download; modulo SUI | Tutte | "Metti in pausa/Riprendi", "Riprova errori"; "In coda (N)" + "Svuota errori ›"; righe con stato; "Scaricati" + "Libreria ›", riepilogo e prima serie | Righe stimate con 65 e 200 fissi; mostra solo la prima serie scaricata; barra pagine sempre (in SUI/LM anche "Pagina 1 di 1") | — | — | — | — | — | — | — |
| D02 | Menu di un download | downloads.lua:rows | D01 → tocco su una riga | Menu | Riprova (se errore), Annulla, Apri la serie | — | — | — | — | — | — | — | — |
| D03 | Elimina capitoli scaricati | downloads.lua:delete_read | D01 → 🗑; Altro → Elimina capitoli già letti | Menu + conferma + avviso | Già letti in tutte le serie (N), Svuota la cache online, riga informativa | Voce disattivata usata come testo | — | — | — | — | — | — | — |
| D04 | Coda vuota | downloads.lua:build | D01 senza lavori | Tutte | "Nessun download in corso", "Nessun capitolo scaricato" | Righe semplici, non empty_state | — | — | — | — | — | — | — |
| D05 | Pausa dalla barra | downloads.lua:top_bar | D01 → ⏸ / ▶ | Tutte | Pausa/ripresa della coda | Doppione del pulsante in pagina | — | — | — | — | — | — | — |

## 8. Altro e impostazioni

Tutte le voci sono righe di `screens/more.lua:rows`, paginate (`More.paginate`). Percorso base: barra in basso → Altro (Aut., anche ⚙ nella Home) o scheda Altro (SUI/LM).

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| A01 | Altro (pagina) | more.lua:build | Altro | SUI/LM: + Cronologia e sezione "Modalità autonoma" | Sezioni Libreria e download · Lettura · Aspetto · Fonti e manutenzione | Titoli di sezione testo 16 grigio; righe 52/64 con "›" | — | — | — | — | — | — | — |
| A02 | Cronologia | more.lua:rows | Altro → Cronologia | Solo SUI/LM | → L12 | — | — | — | — | — | — | — | — |
| A03 | Coda dei download | more.lua:rows | Altro → Coda dei download | Tutte | → D01; a destra "N da scaricare · in pausa" | — | — | — | — | — | — | — | — |
| A04 | Elimina capitoli già letti | more.lua:rows → downloads.delete_read | Altro → Elimina… | Tutte | → D03 | — | — | — | — | — | — | — | — |
| A05 | Cartella dei download | more.lua:choose_folder | Altro → Cartella dei download | Tutte | Scelta cartella | PathChooser nativo | — | — | — | — | — | — | — |
| A06 | Cache per la lettura online | more.lua:rows | Altro → Cache… | Menu | 100/300/600/1000 MB, Svuota ora | Nessun segno sulla scelta attuale | — | — | — | — | — | — | — |
| A07 | Spazio libero minimo | more.lua:rows | Altro → Spazio libero minimo | Menu | 100/200/500/1000 MB | Nessun segno sulla scelta attuale | — | — | — | — | — | — | — |
| A08 | Importa una cartella di file | more.lua:choose_folder + Importer | Altro → Importa… | Tutte | Cartella → avviso "N serie e M file importati" | PathChooser nativo | — | — | — | — | — | — | — |
| A09 | Manga da destra a sinistra | more.lua:rows | Altro → riga | Tutte | Attivo / Disattivo al tocco | Interruttore come testo a destra | — | — | — | — | — | — | — |
| A10 | Doppie pagine | more.lua:rows | Altro → riga | Menu | Dividi / Lascia intere | "✓ " nel testo | — | — | — | — | — | — | — |
| A11 | Fine del capitolo | more.lua:rows | Altro → riga | Menu | Proponi il successivo / azione di KOReader | "✓ " nel testo | — | — | — | — | — | — | — |
| A12 | Barra di stato nei capitoli | more.lua:rows | Altro → riga | Tutte | Nascosta / Come KOReader al tocco | Interruttore come testo | — | — | — | — | — | — | — |
| A13 | Torna a Tascabile dopo la lettura | more.lua:rows | Altro → riga | Tutte | Attivo / Disattivo | Interruttore come testo | — | — | — | — | — | — | — |
| A14 | Contenuti per adulti | more.lua:rows | Altro → riga | Tutte | Mostra (con conferma) / Nascondi | ConfirmBox nativo | — | — | — | — | — | — | — |
| A15 | Colori | more.lua:rows/color_description | Altro → Colori | Tutte | A colori / Bianco e nero; su schermo grigio solo informazione | — | — | — | — | — | — | — | — |
| A16 | Refresh completo | more.lua:rows | Altro → riga | Menu | Ogni 1/3/6/10, Mai | Nessun segno sulla scelta attuale | — | — | — | — | — | — | — |
| A17 | Stile | more.lua:style_rows | Altro → Stile | Aut.: in Aspetto; SUI/LM: "Stile senza SimpleUI/LibriMela" in Modalità autonoma | A · Mela, B · Scaffale, C · Indice (con descrizione); cambia anche tema e vista | Voci lunghe (nome + descrizione) | — | — | — | — | — | — | — |
| A18 | Tema | more.lua:style_rows | Altro → Tema | Come A17 | Mela, Paper, Bianco, High Contrast, Scuro | "✓ " nel testo | — | — | — | — | — | — | — |
| A19 | Gestione delle fonti | more.lua:rows | Altro → Gestione delle fonti | Tutte | → E12 | Sottotitolo con elenco fonti fisso | — | — | — | — | — | — | — |
| A20 | Indirizzo del Network Gateway | more.lua:gateway_rows | Altro → Network Gateway (facoltativo) | Tutte | Campo "https://server[:porta]", Salva; errori come messaggio | InputDialog nativo | — | — | — | — | — | — | — |
| A21 | Token del Network Gateway | more.lua:gateway_rows | Altro → Token… | Tutte | Campo password, 64 esadecimali (vuoto = rimuovi) | InputDialog nativo | — | — | — | — | — | — | — |
| A22 | Verifica il Network Gateway | more.lua:gateway_rows | Altro → Verifica… | Tutte | Avviso "Verifica…", poi messaggio con fonti del registro e note su immagini e Read Comics Online | InfoMessage lungo senza timeout | — | — | — | — | — | — | — |
| A23 | Rimuovi indirizzo e token | more.lua:gateway_rows | Altro → Rimuovi… (solo se impostati) | Tutte | Conferma "Rimuovi" | ConfirmBox nativo | — | — | — | — | — | — | — |
| A24 | Import di gateway.txt | main.lua:open → core/context.lua:import_gateway_file | Apertura di Tascabile con gateway.txt nella cartella dati | Tutte | Messaggio con l'esito (importato, non letto, non eliminato…); file sempre eliminato | InfoMessage; in quell'apertura salta il controllo aggiornamenti | — | — | — | — | — | — | — |
| A25 | Crea un backup | more.lua:rows | Altro → Crea un backup | Tutte | Messaggio con il percorso del file | InfoMessage nativo | — | — | — | — | — | — | — |
| A26 | Ripristina un backup | more.lua:rows | Altro → Ripristina… | Tutte | Scelta file filtrata → conferma → messaggio | PathChooser + ConfirmBox nativi | — | — | — | — | — | — | — |
| A27 | Esporta libreria (JSON) | more.lua:rows | Altro → Esporta… | Tutte | Messaggio con il percorso | InfoMessage nativo | — | — | — | — | — | — | — |
| A28 | Versione | more.lua:rows | Altro → riga | Tutte | "Tascabile E-Ink · v0.12.0-alpha.4", nessuna azione | — | — | — | — | — | — | — | — |
| A29 | Controlla aggiornamenti | core/updater.lua:check_now | Altro → Controlla aggiornamenti | Tutte | Avviso "Controllo…", poi "Hai già l'ultima versione", errore o A31 | InfoMessage nativo | — | — | — | — | — | — | — |
| A30 | Controllo automatico | more.lua:rows; updater.lua:auto_check | Altro → riga; all'apertura (1 volta al giorno, Wi-Fi acceso) | Tutte | Attivo / Spento; in silenzio se non c'è niente | — | — | — | — | — | — | — | — |
| A31 | Offerta di aggiornamento | updater.lua:offer | A29 o A30 | Tutte | Versione nuova e installata, estratto delle note, "Installa" | ConfirmBox nativo con testo lungo | — | — | — | — | — | — | — |
| A32 | Installazione | updater.lua:install_flow | A31 → Installa | Tutte | "Scarico e verifico…"; errori: cartella sconosciuta, download in corso, non riuscito | InfoMessage nativo, nessun avanzamento | — | — | — | — | — | — | — |
| A33 | Riavvio | updater.lua:install_flow/restart | Dopo A32 riuscita | Tutte | "Tascabile aggiornato… (SHA-256 verificato)", "Riavvia" → riavvio di KOReader | ConfirmBox nativo | — | — | — | — | — | — | — |

## 9. Dialoghi e messaggi (funzioni comuni)

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| M01 | Avviso breve (toast) | app.lua:notice | Molte azioni (es. "N capitoli in coda") | Tutte | Si chiude da solo dopo 2 s (o dato) | InfoMessage nativo | — | — | — | — | — | — | — |
| M02 | Messaggio | app.lua:alert | Backup, gateway, errori di lettura | Tutte | Resta finché non si tocca | InfoMessage nativo | — | — | — | — | — | — | — |
| M03 | Conferma | app.lua:confirm | Eliminazioni, rimozioni, ripristino, adulti, installa, riavvia | Tutte | Pulsante OK con testo dato + "Annulla" | ConfirmBox nativo | — | — | — | — | — | — | — |
| M04 | Menu di scelte | app.lua:menu/_native_menu | Tutti i menu "Menu" | Aut./SUI: ButtonDialog; LM: foglio d'azioni (ritorno al nativo se fallisce) | Una voce per riga, voci disattivabili | Titolo centrato; scelta segnata con "✓ " | — | — | — | — | — | — | — |
| M05 | Richiesta di testo | app.lua:prompt | Ricerca, nuova raccolta | Tutte | Annulla / OK, tastiera aperta | InputDialog nativo | — | — | — | — | — | — | — |
| M06 | Richiesta di numero o password | components.lua:ask | Pagina, capitolo, gateway | Tutte | Tastiera numerica o campo nascosto | InputDialog nativo | — | — | — | — | — | — | — |
| M07 | Apertura non riuscita | main.lua:open | Errore all'apertura | Tutte | "Tascabile non si è aperto:" + errore | InfoMessage nativo con errore grezzo | — | — | — | — | — | — | — |
| M08 | Salvataggio non riuscito | app.lua:close; series.lua:on_leave | Chiudere Tascabile o una scheda | Tutte | "Salvataggio non riuscito: …" (avviso o messaggio) | InfoMessage nativo | — | — | — | — | — | — | — |

## 10. Integrazioni

| ID | Nome | Modulo | Percorso | Modalità | Funzioni | Note sul codice | Screenshot prima | Problemi grafici | Intervento | Priorità | Screenshot dopo | Test | Stato |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| I01 | Barre di SimpleUI attorno a Tascabile | simpleui.lua:register; app.lua:on_simpleui_inject | Azione rapida di SimpleUI che apre Tascabile | Solo SUI | Barra di stato e schede di SimpleUI, scheda accesa; stile e tema "simpleui", accento di SimpleUI | Refresh a tutto schermo | — | — | — | — | — | — | — |
| I02 | Modulo "Continua a leggere" | simpleui_continue.lua:module | Home di SimpleUI → Aggiungi modulo | Solo SUI | Libri e serie per ultima lettura; tocco riprende; pressione lunga: menu del libro di SUI o I05 | Vuoto: "Niente in lettura" | — | — | — | — | — | — | — |
| I03 | Modulo "Fumetti e manga" | simpleui_modules.lua:reading_module | Come I02 | Solo SUI | Copertine con bandierina %, tocco riprende, pressione lunga apre la scheda | Vuoto: "Nessun fumetto in lettura · apri Tascabile" | — | — | — | — | — | — | — |
| I04 | Modulo "Tascabile" (azioni rapide) | simpleui_modules.lua:actions_module | Come I02 | Solo SUI | Cerca, Libreria, Novità, Download | Quadrati raggio 14, icona 47% | — | — | — | — | — | — | — |
| I05 | Azioni della serie dalla Home | simpleui_continue.lua:series_hold | I02 → pressione lunga su una serie | SUI: ActionSheet di SimpleUI (altrimenti apre la scheda) | Riprendi…, Apri la scheda della serie, Mostra le novità (N) | — | — | — | — | — | — | — | — |
| I06 | Serie nella Library dell'ospite | simpleui_library.lua:register/items | Library di SimpleUI; Home e Libreria di LibriMela | SUI (estensione contenuti esterni) e LM | Serie accanto ai libri, didascalia "N nuovi · Cap. X · %"; tocco apre la scheda | Disegnate dall'ospite | — | — | — | — | — | — | — |
| I07 | Azioni della serie nella Library | simpleui_library.lua:register (actions) | I06 → pressione lunga | SUI e LM | Riprendi/Leggi…, Apri la scheda della serie, Mostra le novità (N) | Foglio dell'ospite | — | — | — | — | — | — | — |
| I08 | Menu Tascabile nella Library | simpleui_library.lua:register (menu) | Menu della Library dell'ospite | SUI e LM | Esplora fonti, Novità, Download, Impostazioni di Tascabile | — | — | — | — | — | — | — | — |
| I09 | Ricerca online dalla Library | simpleui_library.lua:register (search_online) | Ricerca nella Library → "Cerca «…» nelle fonti di Tascabile" | SUI e LM | Apre E05 con la parola cercata | — | — | — | — | — | — | — | — |
| I10 | Barre e tema di LibriMela | app.lua:_attach_librimela; librimela.lua | Apertura con LibriMela 4 attivo | Solo LM | Barre di LibriMela, scheda accesa (Home, Libreria, Esplora), colori e caratteri dai suoi token; notte = inversione | La scheda Esplora di LibriMela resta dentro Tascabile; tocco sulla scheda già accesa chiude Tascabile | — | — | — | — | — | — | — |
| I11 | Menu come fogli d'azioni | app.lua:menu | Ogni menu (M04) | Solo LM | Foglio d'azioni di LibriMela | Conferme, campi, TextViewer, QR e PathChooser restano nativi | — | — | — | — | — | — | — |
| I12 | Didascalia nel lettore di LibriMela | simpleui_library.lua:describe | Lettore aperto in LibriMela | Solo LM | Serie, capitolo, fonte, copertina | Solo dati: disegna LibriMela | — | — | — | — | — | — | — |
| I13 | Icona per SimpleUI | main.lua:offer_simpleui_icon | Avvio del file manager | Solo SUI | Copia tascabile.svg tra le icone di SimpleUI | Nessuna interfaccia | — | — | — | — | — | — | — |
