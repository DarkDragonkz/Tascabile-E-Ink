# Procedure operative: interfaccia e-ink

File, simboli e righe sono in `riferimenti.md`. I comandi dei test e degli emulatori sono nella
skill `koreader-emulator-testing`: qui si dice solo **che cosa** provare.

## 1. Cambiare o aggiungere un colore

1. **Gusto o correzione?** Se la modifica cambia l'aspetto in modo che l'utente noterebbe (un
   grigio nuovo, più contrasto, un colore diverso), passa alla procedura 5 e chiedi.
2. **Trova la palette più vicina** al codice che tocchi (`UI.COLOR`, `W.C`, `TMR.COLOR`,
   `API.COLORS` in LibriMela; `Theme.PALETTES` in Tascabile) e prendi il valore da lì.
3. **Valore nuovo:** un multiplo di `0x11`, grigio neutro (r = g = b) se è interfaccia o pagina.
4. **Contrasto:**
   - Tascabile: la palette deve passare i controlli di contrasto di `tests/test_ui_smoke.lua` (soglie in `riferimenti.md`);
   - LibriMela: non c'è un test di contrasto. Scrivi nel resoconto il rapporto calcolato con la
     formula di `Theme.contrast_ratio`.
5. **Colore cromatico** (arancio, grafici): segui la procedura 3.
6. **Controllo:** nel file toccato non compaiono colori letterali nuovi fuori dalla palette. Un
   controllo generico (git e grep, non preso dagli script dei repo) che elenca solo le righe
   aggiunte:

   ```bash
   git diff -U0 | grep "^+.*#[0-9A-Fa-f]\{6\}"
   ```

   Ogni riga trovata è un valore di palette oppure va nel resoconto come duplicato.

## 2. Scegliere il refresh

1. **Tascabile:** passa sempre da `App` (`ui/app.lua`), mai da `UIManager:setDirty` diretto.

   | Evento | Chiamata |
   |---|---|
   | vero cambio pagina di una schermata (griglia, elenco a pagine) | `app:refresh("page")` |
   | cambio di schermata, scheda, filtro, ordinamento | `app:refresh("flip")` |
   | aggiornamento sul posto di tutta la schermata | `app:refresh()` |
   | aggiornamento di un solo widget già disposto | `app:refresh_region(widget)` |
   | dati che arrivano a pezzi (copertine) | `app:refresh_soon(screen)` |
   | callback asincrono | `app:refresh_if_current(screen, mode)` |
   | colori, notte, livello della Correzione colori | `app:refresh("full")` |

   `"page"` è l'unico che a Forte può diventare un lampo a colori: non usarlo per aprire, tornare
   indietro o cambiare scheda.
2. **LibriMela:** le schermate passano da `UI.refresh(self, mode, opts)` (`librimela/ui.lua`), che
   sceglie il dithering con `UI.dither` e chiede il modo a `colorfix.refreshMode`.
   - `onShow` di una schermata intera: `UI.refresh(self, "flashui")`;
   - ridisegno: `UI.refresh(self, "ui")`;
   - cambio pagina: con `page_change` (l'unico refresh che a Forte lampeggia);
   - altri widget (fogli, pannello, tendina): `setDirty` sul widget di finestra (`self` o
     `self.show_parent`), mai su un sottowidget;
   - cambio di tema: un solo `"full"`.
3. **Niente timer** che ridisegnano da soli. Un ritardo che raggruppa ridisegni causati da dati
   (`refresh_soon`) va bene.
4. **Una regola dell'altro plugin** si adotta solo dopo averlo chiesto. Per esempio, in Tascabile
   l'apertura di una schermata con `"flashui"`, come fa LibriMela, invece che con `"full"`. In
   LibriMela `"flashui"` vale solo per l'apertura: pagine e ridisegni usano `"ui"`.
5. **Controllo:** nel resoconto scrivi il tipo di refresh scelto per ogni evento. Lampeggi e
   ghosting si giudicano solo sul Kindle: mettili fra le cose da guardare.

## 3. Rendere una scelta dipendente dal colore

1. **Usa l'helper unico:** `UI.colorOn()` in LibriMela, `Theme.use_color(settings)` in
   Tascabile. In LibriMela, se tocchi una copia (`Data.colorOn`, `comics.lua`), falla passare da
   `UI.colorOn` invece di aggiungerne un'altra.
2. **Due rami espliciti:**
   - colori accesi: colore dipinto in RGB32 (`W.fill`, `UI.Track`, `C.tint`);
   - colori spenti: inchiostro o un grigio della scala. L'accento diventa inchiostro nero (D81).
3. **Notte:** il colore cromatico si dipinge già invertito (`UI.paintHex`, argomento `inverted`
   di `Theme.highlight_color`). I grigi seguono l'inversione.
4. **Test:**
   - Tascabile: un caso con `S.COLOR = false` (`tests/stubs/koreader.lua`);
   - LibriMela: sostituisci `isColorEnabled` dello schermo finto, come fanno i controlli di
     `W.colorOn` in `tools/test_standalone.lua`, e rimettilo com'era alla fine.
5. **Emulatore:** «Resa dei colori» spenta. In Tascabile prova anche «Colori: bianco e nero».
6. **Controllo:** nel resoconto c'è la riga «da guardare sul Paperwhite».

## 4. Far entrare una schermata su tutti i dispositivi

1. **Misure:** larghezza e altezza da `Screen`, lunghezze con `UI.px`, `W.px` o `C.px`. Nessun
   numero di pixel legato a una risoluzione.
2. **Tascabile:** aggiungi la schermata a `tests/test_ui_smoke.lua` con `assert_fits`. Il test
   «UI: Mela × Colorsoft e Paperwhite…» prova 1264×1680 e 1072×1448: 1272×1696 e 1236×1648 non
   ci sono.
3. **LibriMela:** non c'è un controllo generale. Ci sono casi singoli in
   `tools/test_standalone.lua` (per esempio `More.fits`): aggiungine uno se la schermata ha un
   limite di altezza.
4. **Emulatore:** almeno la risoluzione più piccola (1072×1448) e quella del Colorsoft. In
   Tascabile anche l'orizzontale, che ha layout propri.
5. **Controllo:** nel resoconto ci sono le risoluzioni provate. Se hai usato 1264×1680 o
   1272×1696, scrivi quale: la scelta fra le due non è fatta.

## 5. Preparare un confronto di gusto per l'utente

È lo schema usato per la palette Kindle l'08/12/2026.

1. **Due o tre varianti**, con una tabella ruolo → valore per ciascuna. Valori sulla scala.
2. **Applica le varianti a una copia** del plugin in un profilo temporaneo dell'emulatore. Nessun
   commit.
3. **Foto affiancate** delle stesse schermate, sul Colorsoft e sul Paperwhite simulato. Mai foto
   dai mockup HTML.
4. **Scrivi i limiti della prova:** bianco e nero simulato, schermate non guardate, nessuna prova
   sul Kindle.
5. **Chiedi.** La decisione si registra nei documenti di lavoro (vedi skill
   `koreader-development`).

## 6. Stile Kindle: impostare il lavoro

Si fa quando l'utente lo chiede, in LibriMela, dopo il modulo unico di colori e misure
(LibriMela `NEXT_TASKS.md`, punti 5 e 6; Tascabile `NEXT_TASKS.md` §2). Valori: palette B in
`riferimenti.md`.

1. **Token una volta sola, nella UI API di LibriMela** (D80). È un'aggiunta al contratto: vedi
   skill `koreader-plugin-integration`.
2. **Mappa i ruoli di D85 sulle chiavi esistenti.** Proposta da confermare con l'utente:

   | Chiave Tascabile (palette `librimela`, da `M.palette`) | Chiave LibriMela (`API.COLORS`) | Ruolo D85 | Valore |
   |---|---|---|---|
   | `bg` | `bg` | sfondo | `#FFFFFF` |
   | `surface`, `card` | `card`, `fill` | superfici | `#EEEEEE` |
   | `separator`, `border` | `rule`, `border`, `card_border` | separatori e bordi | `#AAAAAA` |
   | `track` | `track` | binario | `#DDDDDD` |
   | `text` | `text` | testo | `#000000` |
   | `text2` | `text2` | testo secondario | `#666666` |
   | — | `text3`, `disabled` | testo terziario e disabilitato | `#999999` |
   | `accent`, `on_accent` | `accent`, `on_accent` | selezione | `#333333`, `#FFFFFF` |

   Chiedi dove il ruolo non è chiaro: per esempio se `card` di Tascabile resta bianca, come in
   Mela.
3. **LibriMela** oggi non ha una scelta di stile: dove metterla e come si chiama la decide
   l'utente.
4. **Tascabile:** nessuno stile né tema nuovo (`AGENTS.md`). Dentro LibriMela la palette arriva
   dai token (`M.palette` in `App:_load_theme`); fuori da LibriMela resta Mela. Se servono ruoli
   che i token non hanno, chiedili come campo nuovo della UI API. L'accento spento lo dicono i
   token (`highlight_on`, MINOR 5).
5. **Copertine:** restano a colori sul Colorsoft. Lo stile non deve impostare
   `color_mode = "gray"`.
6. **Test:** in Tascabile la palette dai token entra nei controlli di contrasto e dei grigi neutri
   di `tests/test_ui_smoke.lua`, con un host finto che dà i token Kindle.
7. **Controllo:** foto dall'emulatore, a colori e in bianco e nero. Mela resta come prima.

## 7. Toccare la Correzione colori

1. **Il lato giusto:** le regole sono di LibriMela (`librimela/colorfix.lua`, `UI.refresh`,
   MINOR 7 in `integration/ui.lua`). Tascabile legge e basta (`M.color_level`, `M.saturate`,
   `M.refresh_mode` in `ui/librimela.lua`): non copiarci soglie né regole.
2. **Leggi lo stato prima di cambiare:** D90, L-05 di `KNOWN_LIMITATIONS.md` e le ultime voci del
   `CHANGELOG.md`. Il riconoscimento delle pagine cambia spesso (4.10.34 in corso).
3. **Test:** LibriMela ha controlli in `tools/test_librimela.lua` e `tools/test_standalone.lua`;
   lo schermo simulato in `tools/test_colorsoft_sim.lua`. Tascabile ha i test «0.38.x» della
   Correzione colori in `tests/test_ui_smoke.lua`, con un host finto.
4. **Emulatore:** `COLORSOFT_SIM=1` con libri sintetici (`tools/colorsoft_sim/manga_sintetici.py`),
   mai libri veri dell'utente. Prova Spenta e Media, e Forte se tocchi le schermate con copertine.
5. **Controllo:** nel resoconto ci sono i livelli provati e la riga «da guardare sul Kindle»
   (lampi e colori veri).
