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
   | cambio di pagina, schermata, filtro, ordinamento | `app:refresh("flip")` |
   | aggiornamento sul posto di tutta la schermata | `app:refresh()` |
   | aggiornamento di un solo widget già disposto | `app:refresh_region(widget)` |
   | dati che arrivano a pezzi (copertine) | `app:refresh_soon(screen)` |
   | callback asincrono | `app:refresh_if_current(screen, mode)` |
   | tema, stile, colori | `app:refresh("full")` |

2. **LibriMela:** `setDirty` sul widget di finestra (`self` o `self.show_parent`), mai su un
   sottowidget.
   - `onShow` di una schermata intera: `"flashui"` su `self.dimen`;
   - ridisegno: `"ui"` su `self.dimen` o sulla zona che cambia;
   - quarto argomento `true` se ci sono immagini o colori (`self.has_images or W.colorOn()`);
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
   - colori spenti: inchiostro o un grigio della scala. Per l'accento, D81 dice «grigio scuro» e
     oggi il codice usa l'inchiostro: se lo cambi, chiedi il valore.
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
2. **Tascabile:** aggiungi la schermata a `tests/test_ui_smoke.lua` con `assert_fits`. Il ciclo
   delle risoluzioni dei tre stili prova 1264×1680 e 1072×1448: 1272×1696 e 1236×1648 non ci sono.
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

Si fa quando l'utente lo chiede, dopo il modulo unico di colori e misure (LibriMela
`NEXT_TASKS.md`, punti 5 e 6). Valori: palette B in `riferimenti.md`.

1. **Token una volta sola, nella UI API di LibriMela** (D80). È un'aggiunta al contratto: vedi
   skill `koreader-plugin-integration`.
2. **Mappa i ruoli di D85 sulle chiavi esistenti.** Proposta da confermare con l'utente:

   | Chiave Tascabile (`Theme.PALETTES`) | Chiave LibriMela (`API.COLORS`) | Ruolo D85 | Valore |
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
4. **Tascabile:** una voce in `Style.DEFS` e in `Style.ORDER`, una palette in
   `Theme.PALETTES` e in `Theme.ORDER`, il `preset` che la propone. Nessuna voce in
   `Theme.HIGHLIGHTS`: lo stile non ha accento.
5. **Copertine:** restano a colori sul Colorsoft. Lo stile non deve impostare
   `color_mode = "gray"`.
6. **Test:** la palette nuova entra nei controlli di contrasto e dei grigi neutri;
   `assert_fits` per lo stile nuovo, come per gli altri tre.
7. **Controllo:** foto dall'emulatore di tutti gli stili, a colori e in bianco e nero. Mela,
   Scaffale e Indice restano come prima.
