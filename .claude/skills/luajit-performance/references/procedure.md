# Procedure: luajit-performance

I comandi sono copiati dagli script dei repository, che sono indicati accanto.

## A. «È lento sul Kindle» (oppure «KOReader si chiude»)

1. **Cerca cosa è già noto.**
   - LibriMela: `KNOWN_LIMITATIONS.md` (L-01, L-02, K-07, K-09), D73 in `DECISIONS.md`.
   - Tascabile: `KNOWN_LIMITATIONS.md` (K3, K12, K15) e gli ADR di `docs/ARCHITETTURA.md`.
   - Tutti e due: la tabella «Prove sul Kindle» di `CHECKPOINT.md`.
   - Fatto quando: sai se il caso ha già una voce, una soglia o una decisione.
2. **Chiedi all'utente i dati del dispositivo.** Non li stimi tu.
   - LibriMela (K-07): aprire la Libreria due volte, la prima dopo un riavvio. Poi copiare da
     `koreader/crash.log` le righe «LibriMela: Libreria, scansione di N titoli in X ms» e
     «LibriMela: Libreria, filtri e ordine … in Y ms». Le scrive `standalone/library.lua`, solo
     da `Data.LOG_MIN_ITEMS` titoli in su (500).
   - Tascabile: nessun registro dei tempi nel codice. K12 chiede di misurare sul dispositivo,
     ma il metodo non è scritto: da concordare con l'utente.
   - Se KOReader si chiude: le righe di `koreader/crash.log` che contengono il nome del
     plugin, senza percorsi o nomi personali (`CONTRIBUTING.md` di LibriMela).
3. **Riproduci sul PC** con la procedura B.
   - Fatto quando: hai un numero del PC, con macchina e interprete, oppure hai scritto perché
     il caso non si riproduce sul PC (sospensione, rete vera, Kaleido…).
   - Un tempo misurato in WSL o nell'emulatore va confrontato solo con misure fatte dopo il
     13/12/2026, quando il disco di WSL è passato su un HDD.
4. **Proponi la correzione,** confrontandola con la soglia che riapre la voce. Esempio: L-02
   riapre l'indice persistente solo oltre circa 1 s sul Kindle.
5. **Nel resoconto** separa ciò che è misurato (dove, con cosa), ciò che è dedotto e ciò che
   resta da misurare sul Kindle.

## B. Misurare sul PC

1. **LibriMela, scansione e ordine della Libreria** (intestazione di `tools/bench_library.lua`).
   Si lancia dalla cartella di un KOReader isolato, con il suo `luajit`:

   ```bash
   ./luajit bench_library.lua N PLUGIN_DIR LIB_PARENT
   ```
   - Ogni esecuzione misura una sola libreria, `LIB_PARENT/lib<N>`. `LIB_PARENT` si può dare
     anche con `LM_BENCH_LIBS`.
   - Le librerie finte sono file `.epub` vuoti in cartelle Autore/Serie
     (`docs/archivio/PERFORMANCE_REPORT.md`, storia). Nel repository non c'è uno script che le
     crei.
   - L'istanza isolata sta in `~/koreader-dev` (ricreato il 09/12/2026): vedi skill
     `koreader-emulator-testing`.
   - Il codice da misurare va in una copia dentro Linux, creata da Windows:
     `git -C D:\... archive <tag> | wsl -d Ubuntu-24.04 -- bash -c 'mkdir -p ~/revX && tar -x -C ~/revX'`.
     Mai `git` in WSL su `/mnt/c` o `/mnt/d`. Togli `~/revX` quando non serve più.
   - L'output è una riga separata da tabulazioni, con questi campi: N, titoli trovati, oltre il
     limite, prima scansione, mediana di 5 scansioni, ordine per titolo, ordine «Recenti»
     (mediane di 3), memoria Lua in KiB.
2. **Tascabile, modello senza interfaccia** (intestazione di `tests/bench.lua`):

   ```bash
   luajit tests/bench.lua [radice-progetto] [cartella-temporanea]
   ```
   - Stampa una tabella Markdown di tempi medi, misurati con `os.clock` (tempo di CPU, non
     tempo reale). In fondo c'è la memoria Lua.
   - L'intestazione dice di riportare i tempi in `docs/archivio/PERFORMANCE_REPORT.md`, ma
     `docs/archivio/` è storia. Chiedi all'utente dove registrarli.
3. **Tascabile, interfaccia simulata.** Il test «§31» di `tests/test_ui_smoke.lua` (serie di
   3000 capitoli) stampa i tempi con gli stub, senza disegno, e fallisce sopra i 2 s. Per i
   comandi dei test vedi skill `koreader-emulator-testing`.
4. **Memoria.** I due benchmark stampano `collectgarbage("count")`, cioè solo l'heap di Lua: i
   `Blitbuffer` non ci sono.
5. **Correzione colori e refresh del Colorsoft.** LibriMela ha una simulazione per lo sviluppo:
   `COLORSOFT_SIM=1 tools/emulatore.sh start` (`tools/colorsoft_sim/`, test in
   `tools/test_colorsoft_sim.lua`). Dice quale waveform sceglierebbe il Kindle; i suoi tempi di
   refresh sono un modello, non tempi del Kindle.
   - Fatto quando: ogni numero ha accanto «PC» o «emulatore», la macchina, l'interprete e la
     data.

## C. Scrivere codice che crea o riceve un `Blitbuffer`

1. **Decidi chi lo possiede.** Per ogni `Blitbuffer.new`, `RenderImage:renderImageFile`,
   `getBookInfo(fp, true).cover_bb` deve esserci una di queste due cose:
   - un `free` esplicito;
   - un `ImageWidget` con `image_disposable = true` che lo riceve.
2. **Libera i buffer di lavoro** (maschere, copie in grigio) subito dopo l'ultimo `blitFrom` o
   `colorblitFrom`.
3. **Ridimensionando con `RenderImage:scaleBlitBuffer`,** il quarto argomento dice se liberare
   l'originale. Se le misure sono già quelle giuste, torna lo stesso buffer e non libera
   niente.
4. **Mostrando un file immagine che non è un'icona,** passa `file_do_cache = false` a
   `ImageWidget`.
5. **Ricostruendo un widget sul posto,** chiama `self:free()` prima di `init()`. Se dentro c'è
   un `ScrollableContainer`, chiama anche il suo `onCloseWidget`, come
   `Personalize:rebuild`.
6. **Immagini dalla rete o da file dell'utente:** prima leggi le dimensioni dall'intestazione
   (`tascabile/util/imagesize`), poi decodifica solo entro un limite.
   - Fatto quando: ogni percorso, errori compresi, libera il buffer una volta sola o lo cede.
     Guarda come esempio `Spread.split`, che libera anche quando l'immagine non è una doppia
     pagina.

## D. Aggiungere una cache

1. **Chiave di validità:** dimensione e data del file (`Library.check_file` di Tascabile),
   durata (`Data.SCAN_TTL` di LibriMela) o chiave del contenuto. Un'immagine saturata dalla
   Correzione colori ha il livello nella chiave (`cached_cover` in `ui/components.lua`).
2. **Limite e chi lo applica:** numero di voci (`title_key` di Tascabile svuota oltre 5000) o
   megabyte (`Queue:evict_online`; `Data.IMAGE_CACHE_BYTES` di LibriMela).
   - Fatto quando: trovi con una ricerca nel codice la chiamata che applica il limite. Per
     esempio, `Covers:trim` lo chiama `Context:trim_covers`, da `main.lua` e da
     `ui/screens/updates.lua`.
3. **Processo giusto.** Una cache in memoria va riempita nel processo principale: dentro un
   lavoro di `Async.run` si perde.
4. **Su disco o in memoria.** Se deve sopravvivere al riavvio va su disco: vedi skill
   `koreader-data-integrity` per scritture atomiche e posizione dei file.
5. **Test** del limite e dell'invalidazione. Per i comandi vedi skill
   `koreader-emulator-testing`.

## E. Aggiungere lavoro di rete o I/O lungo

1. **Tascabile:** usa `App:task(owner, fn, on_done)`. Passa da `Async.run` e lega il lavoro alla
   schermata: `App:cancel_tasks` lo annulla alla chiusura.
   - `fn` fa solo rete e filesystem e restituisce `risultato, errore`, con dati serializzabili.
   - `on_done` gira nel processo principale. Aggiorna la libreria lì, poi ridisegna con
     `App:refresh_if_current` o `App:refresh_soon`.
   - Se il risultato dipende dalla configurazione, confronta con lo stato di partenza
     (`gateway_at_start`, `docs/ARCHITETTURA.md`, «Ciclo di vita»).
2. **LibriMela:** non ha un meccanismo di sottoprocessi proprio. Un lavoro lungo nuovo va
   proposto all'utente prima di scriverlo. `Trapper:dismissableRunInSubprocess` di KOReader è
   lo schema da cui parte `network/async.lua` di Tascabile.
3. **Copertine e ridisegni:** una richiesta alla volta e ridisegni raggruppati, come
   `Covers:_pump` e `App:refresh_soon`.
   - Fatto quando: chiudendo la schermata a metà lavoro non resta nessun timer, e nessun
     risultato viene applicato a una schermata chiusa.
