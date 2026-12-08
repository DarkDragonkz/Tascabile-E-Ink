# Progetti simili e convivenza con altri plugin (29/11/2026)

Analisi fatta dopo la prima prova sul Kindle (One Piece cap. 180 da MangaWorld:
scaricato, CBZ creato e aperto nel lettore nativo). Solo idee e riferimenti: nessun
codice è stato copiato. Se in futuro se ne riprende, rispettare le licenze indicate.

## 1. Progetti esaminati

| Progetto | Cosa è | Licenza | Stato |
| --- | --- | --- | --- |
| [TachiKindle](https://github.com/Darkgoatie/TachiKindle) | plugin KOReader con estensioni JSON + script Lua, lettura online con `ImageViewer` | Apache-2.0 | attivo (09/2026), provato su Paperwhite 11 |
| [suwayomi.koplugin](https://github.com/LK4D4/suwayomi.koplugin) | client KOReader per un server Suwayomi; scarica CBZ locali | non dichiarata (solo idee) | attivo (11/2026) |
| [rakuyomi](https://github.com/hanatsumi/rakuyomi) | plugin KOReader con server Rust sul dispositivo, fonti Aidoku | AGPL-3.0 | archiviato; fork tachibana-shin (repository non più raggiungibile il 29/11) |
| [Kindle Comic Converter](https://github.com/ciromattia/kcc) | convertitore da PC per e-ink | ISC | attivo |
| [Suwayomi-Server](https://github.com/Suwayomi/Suwayomi-Server) / [Mihon](https://github.com/mihonapp/mihon) | server / app Android stile Tachiyomi | MPL-2.0 / Apache-2.0 | attivi |
| [Tome (TomeSync)](https://github.com/bndct-devops/tome) | plugin KOReader di sincronizzazione con un server personale | non visibile | attivo |
| [Kaizoku](https://github.com/oae/kaizoku) | downloader self-hosted | MIT | archiviato (02/2025) |
| [KORComic ComicReader](https://github.com/KORComic/comicreader.koplugin) | doppia pagina affiancata in orizzontale per CBZ/PDF (RTL, copertina da sola, attivazione automatica in orizzontale) | AGPL-3.0 | attivo (11/2026); sostituisce moduli del lettore e i file del plugin Statistiche |
| [KORComic ComicMeta](https://github.com/KORComic/comicmeta.koplugin) | legge `ComicInfo.xml` dei CBZ come metadati di KOReader | GPL-3.0 | attivo (11/2026); non accetta contributi scritti con l'AI |
| [Comic Dual Page](https://github.com/Akrota/koreader-comic-dual-page) | fork di ComicReader: le pagine più larghe che alte restano da sole e le altre si riaccoppiano | AGPL-3.0 | attivo (11/2026), provato su Kobo Libra Colour |
| [Comic Display](https://github.com/Akrota/koreader-comic-display) | contro il ghosting sui colori (refresh a colori o doppio refresh solo sulle pagine che servono), bordi scuri | MIT | attivo (11/2026), solo per i fumetti |
| [Comic Panel Zoom](https://github.com/Akrota/koreader-comic-panel-zoom) | lettura vignetta per vignetta con rilevamento automatico (fork di *Dynamic Panel Zoom*) | MIT | attivo (11/2026) |
| [CBZ Converter](https://github.com/Akrota/koreader-cbz-converter) | converte PDF/EPUB/CBR in CBZ sul dispositivo, salvando le pagine in JPG con le funzioni di KOReader | MIT | attivo (11/2026) |

## 2. Idee utili per Tascabile

### Da adottare (proposte per la v0.2)

1. **Divisione delle doppie pagine** (KCC, `--splitter`, `--manga-style`): un'immagine
   più larga che alta viene divisa in due pagine durante il download; per i manga
   prima la metà destra. KCC offre anche "ruota" ed "entrambe" (spread intero ruotato
   + due metà). Su Tascabile: impostazione *Doppie pagine: dividi / ruota / lascia*.
   Da fare con le funzioni immagine di KOReader (decodifica + ritaglio + salvataggio),
   senza binari esterni.
2. **"Capitolo successivo" alla fine del capitolo** (suwayomi.koplugin,
   `reader_finish.lua`): si avvolge *solo l'istanza* `ui.status` del lettore aperto;
   la fine del documento nativa resta, ma per i CBZ di Tascabile compare un'azione
   per il capitolo seguente. Risolve il limite noto ("EndOfBook gestito prima dei
   plugin") e funziona qualunque sia l'*azione di fine documento* globale.
3. **Passaggio al capitolo con `switchDocument`** invece di chiudere e riaprire il
   lettore: meno refresh e meno eventi di chiusura per gli altri plugin.
4. **Tenere pronti N capitoli non letti** (suwayomi.koplugin *Auto-download*) e
   **cancellare dopo la lettura tenendo gli ultimi N** (*Delete after reading*).
5. **Zoom sulle vignette di KOReader** (*Panel zoom (manga/comic)*, pressione lunga
   su una vignetta; impostazione per estensione `panel_zoom_enabled`). Esiste per i
   documenti a pagine, quindi anche per i CBZ: va documentato e, a richiesta,
   attivato per i `.cbz` da *Altro*. Correzione rispetto alla v0.1.0, che lo dava per
   non disponibile.

6. **Compatibilità con l'ecosistema KORComic** (nessun codice copiato):
   - i CBZ di Tascabile contengono già un `ComicInfo.xml` standard (serie, numero,
     titolo, autore, `Manga=YesAndRightToLeft`): con **ComicMeta** installato compaiono
     come metadati in KOReader;
   - con **ComicReader / Comic Dual Page** si può leggere a doppia pagina in
     orizzontale. Tascabile potrebbe preimpostare per i suoi CBZ manga la loro
     direzione RTL, come fa già con `inverse_reading_order`. La chiave va letta nel
     loro codice prima di usarla;
   - per la **lettura vignetta per vignetta** si consigliano Comic Panel Zoom o
     Dynamic Panel Zoom invece di reimplementarla.
7. **Doppie pagine: dividere solo quello che serve.** Usare la regola di Comic Dual
   Page: una pagina più larga che alta è una doppia pagina. Conferma che la divisione
   si può fare sul Kindle con le sole funzioni di KOReader: CBZ Converter salva già
   pagine JPG sul dispositivo.
8. **Refresh solo dove serve** (Comic Display): un refresh pulito solo per le tavole
   a colori o molto scure, invece che a ogni pagina. Da provare sul Kaleido prima di
   farne un'impostazione.

### Da valutare più avanti

- **Ritaglio dei margini e dei numeri di pagina**, **autocontrasto/gamma** per neri
  sbiaditi (KCC `--cropping`, `--autolevel`): KOReader ha già ritaglio e contrasto
  nel lettore; meglio non ritoccare le immagini salvate.
- **`--eraserainbow`** di KCC per l'effetto arcobaleno del Kaleido: costoso
  (trasformata di Fourier) su un Kindle; solo se serve davvero.
- **Webtoon tagliato in pagine** all'altezza dello schermo (KCC `kcc-c2p --height`).
- **Tracker AniList/MyAnimeList** (Mihon, Suwayomi): già previsto come fase successiva.
- **Lettura online pagina per pagina con `ImageViewer`** (TachiKindle): più immediata,
  ma senza ritaglio, doppia pagina, direzione manga e progressi del lettore nativo, e
  il caricamento blocca l'interfaccia. Si resta sui CBZ (ADR-003).

### Da non adottare

- Aggiornamento automatico dall'ultimo commit di un ramo (TachiKindle): contrario alla
  regola "solo release verificabili".
- Estensioni scaricate ed eseguite a runtime (TachiKindle, rakuyomi): contrario alla
  regola "nessun codice remoto".
- Server nativo sul dispositivo (rakuyomi) o server esterno (Suwayomi): l'utente non
  vuole un server da ospitare, per ora (29/11/2026).
- Sostituire moduli del lettore o file di altri plugin (ComicReader sovrascrive
  `statistics.koplugin`): Tascabile resta compatibile con questi plugin, non li
  rimpiazza.
- FlareSolverr o simili per Cloudflare (Suwayomi): è un aggiramento, escluso.

## 3. Convivenza con *Apple Books Experience* (applebooks-experience.koplugin v2.1.0)

Analisi del codice del plugin dell'utente (sessione separata). Non c'è un conflitto
di codice: nomi, azioni Dispatcher, voci di menu e cartelle dei dati sono diversi, e
Apple Books modifica solo istanze del lettore aperto. Ci sono però impostazioni
**globali** di KOReader che toccano anche i CBZ di Tascabile:

| Cosa fa Apple Books | Effetto sui capitoli di Tascabile | Dove conviene correggere |
| --- | --- | --- |
| Barra di stato «Apple Books» (preset globale) installata in ogni documento | Compare anche nei CBZ ("8 pagine alla fine del capitolo · 2 di 10", visibile nella prima foto) e toglie altezza alla tavola; nei CBZ "capitolo" = tutto il file | **Risolto in Tascabile v0.7.2:** nei suoi CBZ la barra di KOReader (con il testo di Apple Books) è nascosta solo nel lettore aperto, senza salvare l'impostazione globale; facoltativo in *Altro* |
| Configurazione consigliata: azione di fine documento = *scheda di stato* | A fine capitolo compare la scheda voto/nota invece di proseguire | Tascabile: idea n. 2 (fine capitolo propria per i suoi CBZ) |
| Gesti globali: angolo in alto a sinistra = Indice, in basso a destra = pannello «Aa» | Nei manga quegli angoli non girano pagina; l'indice di un CBZ è vuoto | Apple Books: ignorare il pannello nei documenti non crengine |
| Modalità notte sospesa nei fumetti e ripristinata alla chiusura | Chiudendo un capitolo, Tascabile si riapre con lo schermo invertito; con il tema Scuro di Tascabile il risultato torna chiaro. A ogni capitolo: due inversioni e un avviso | Tascabile: con la modalità notte attiva usare una palette chiara (l'inversione la rende scura) |
| Profilo E-Ink «Bilanciato»: niente refresh completo sulle pagine con immagini, uno ogni 8 pagine | Più residui (ghosting) tra una tavola e l'altra | Tascabile: opzione di refresh completo a ogni tavola per i suoi CBZ, da provare sul Kindle |
| Menu in font Inter | Anche Tascabile usa Inter (stessi font di sistema di KOReader) | Nessun intervento |

Nessuna di queste voci è stata ancora verificata sul Kindle: sono dedotte dal codice e
dalla foto della prima prova.

## 4. Convivenza con *SimpleUI* (simpleui.koplugin, GPL-3.0)

- SimpleUI aggiunge la sua barra in basso solo alle schermate di KOReader (libreria,
  cronologia, raccolte, la sua Home). Tascabile è a tutto schermo con la sua barra: la
  barra di SimpleUI è coperta mentre Tascabile è aperto.
- Quando si apre un widget a tutto schermo con un nome, SimpleUI **chiude** la sua Home
  e dovrebbe riaprirla alla chiusura del widget. Sul Kindle dell'utente (29/11/2026,
  v0.2.1) dopo la X di Tascabile la barra non ricompariva.
- **Causa reale (29/11/2026):** nel registro di KOReader e nelle impostazioni del
  Kindle (`settings/simpleui/sui_settings.lua`) risultava `simpleui_bar_enabled =
  false`: la barra era disattivata in SimpleUI (*Impostazioni → Barre → Barra di
  navigazione → Attiva barra di navigazione*). Tascabile non scrive mai le impostazioni
  di SimpleUI. Il flag `_sui_keep_homescreen` provato nella v0.2.2 è stato tolto:
  SimpleUI gestisce da sé la Home sotto i widget a tutto schermo.
- Tascabile si aggiunge come scheda della barra di SimpleUI con un'azione rapida
  personalizzata di tipo plugin: passaggi provati nell'emulatore in `docs/SIMPLEUI.md`.
