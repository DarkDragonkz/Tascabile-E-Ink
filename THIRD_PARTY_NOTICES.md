# Note su componenti e materiale di terze parti

Tascabile E-Ink è distribuito con licenza **GNU AGPL-3.0-or-later** (vedi `LICENSE`),
la stessa di KOReader, di cui è un plugin e di cui usa le librerie a runtime.

## Codice

Il codice di Tascabile E-Ink è stato **scritto da zero** per questo progetto. Non
contiene file copiati da altri repository. In particolare:

- **Tascabile (Paperback)** — <https://github.com/DarkDragonkz/Tascabile>, MIT con
  file GPL-3.0-or-later (motore MangaWorld derivato da Inkdex). Dal progetto
  originale sono stati ripresi **conoscenze e regole verificate** (URL delle fonti,
  ID stabili `linkId/slug`, gestione degli annual di Read Comics Online, titoli
  doppiamente codificati, reader `?style=list`), non il codice TypeScript. Il payload
  JSON `$MC` su cui si basava il motore GPL non esiste più su `mangaworld.me`
  (verificato il 28/11/2026): i parser MangaWorld qui sono nuovi e leggono l'HTML.
  Anche se un giudice ritenesse derivate quelle regole, la AGPL-3.0 è compatibile con
  GPL-3.0-or-later e con MIT.
- **KOReader** — <https://github.com/koreader/koreader>, AGPL-3.0. Il plugin usa a
  runtime le API e i widget di KOReader (UIManager, widget, LuaSocket/LuaSec,
  `ffi/util`, DocSettings, ReaderUI). Nessun file di KOReader è incluso.
- **TachiKindle** (Apache-2.0), **rakuyomi** (AGPL-3.0), **Project: Title** (AGPL-3.0),
  **bookshelf.koplugin** (AGPL-3.0), **appearance.koplugin** (GPL-3.0), **Mihon**
  (Apache-2.0), **Aidoku** (GPL-3.0): studiati come riferimento architetturale
  (vedi `docs/RICERCA.md`); nessuna porzione di codice è stata copiata.

## Fixture di test

- `fixtures/readcomicsonline/*-2026-10.html`: pagine pubbliche catturate dal
  proprietario il 27/10/2026 e già presenti nel repository Tascabile.
- `fixtures/mangaworld/*-2026-11.html`, `fixtures/weebcentral/*-2026-11.html`:
  pagine pubbliche catturate il 28/11/2026 con un client HTTP semplice.

Le fixture servono solo ai test automatici offline (verifica dei parser), non sono
incluse nel pacchetto installabile e restano proprietà dei rispettivi siti. Non
contengono immagini delle tavole.

## Icone, font e design

- Icone in `tascabile.koplugin/icons/`: disegnate per questo progetto (SVG a tratto),
  stessa licenza del progetto.
- Font: quelli di KOReader (Noto Sans e fallback). Nessun font proprietario.
- Nessun logo, font o asset Apple: l'ispirazione ad Apple Books riguarda solo
  principi di layout (copertine protagoniste, spaziature, gerarchia tipografica).
