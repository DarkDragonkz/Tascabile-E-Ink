---
name: luajit-performance
description: Prestazioni e memoria dei plugin KOReader LibriMela e Tascabile E-Ink sul Kindle (LuaJIT e FFI). Copre Blitbuffer e `free`, le cache delle immagini e delle copertine, i require pigri all'avvio, la rete e l'I/O nei sottoprocessi, i benchmark del repository e i limiti noti di prestazioni. Usala quando qualcosa è lento, scatta o blocca l'interfaccia sul Kindle; quando KOReader si chiude o la memoria cresce; quando tocchi immagini, copertine, `ImageWidget`, `Blitbuffer` o `ffi`; quando aggiungi una cache, un `require` all'avvio o una richiesta di rete; quando scrivi un ciclo su migliaia di libri, serie o capitoli; quando ti chiedono tempi o misure.
---

# Prestazioni e memoria con LuaJIT

LibriMela e Tascabile girano nel LuaJIT di KOReader, sul Kindle. Questa skill separa due tipi
di fatti:
- **misurato o scritto nei repository:** ogni fatto cita il file o la decisione da cui viene;
- **«principio generale»:** regole note di LuaJIT, che nei repository non sono né misurate né
  scritte.

## Le misure

- **Nessuna misura sul Kindle** nei due repository, al commit di riferimento. Ci sono solo
  misure sul PC: tabella in `references/riferimenti.md`.
- **I tempi del PC non sono tempi del Kindle.** Non convertirli e non stimarli. Tascabile lo
  scrive come regola: nessuna misura di prestazioni o autonomia senza il dispositivo.
- **Le misure sul Kindle le fa l'utente.** La procedura è in `KNOWN_LIMITATIONS.md`: K-07 per
  LibriMela, K12 e K15 per Tascabile. Finché mancano, una proposta di ottimizzazione dice quale
  misura la giustificherebbe. Esempio: un indice persistente della Libreria si riapre solo se il
  Kindle supera circa 1 s (L-02, D73).
- **Ogni numero dice dove è stato misurato:** PC, emulatore o Kindle, e con quale interprete.
- **WSL è su un disco meccanico dal 13/12/2026** (`Ubuntu-24.04` spostato su E:). Un tempo
  misurato in WSL o nell'emulatore si confronta solo con misure fatte dopo lo spostamento.
- **Le copie per misurare si fanno da Windows:**
  `git -C D:\... archive <tag> | wsl -d Ubuntu-24.04 -- bash -c 'mkdir -p ~/revX && tar -x -C ~/revX'`.
  Mai `git` dentro WSL su `/mnt/c` o `/mnt/d`: è lento e falsa le misure.

## Memoria delle immagini

- **I pixel di un `Blitbuffer` stanno in memoria C,** fuori dall'heap di Lua (`BB.new` usa
  `C.calloc`). Quindi `collectgarbage("count")`, usato dai due benchmark, non li conta.
- **Liberali in modo esplicito.** Un finalizzatore FFI c'è (`BB.gc`), ma «principio
  generale»: il garbage collector di LuaJIT decide quando girare in base all'heap di Lua, non
  vede la memoria C e può arrivare tardi.
- **Chi crea un buffer lo libera,** oppure lo cede a un proprietario che lo libera:
  - `ImageWidget` con `image_disposable = true` libera l'immagine nel suo `free`, che
    `onCloseWidget` chiama alla chiusura della finestra;
  - `RenderImage:scaleBlitBuffer` libera l'originale, se il quarto argomento non è `false`;
  - le conversioni in grigio dei due plugin (`Data.grayCover`, `gray_image`) liberano la copia
    a colori.
- **I buffer di lavoro si liberano subito dopo l'uso:** maschere e copie temporanee in
  `annotations.lua` e in `ui/components.lua`.
- **Quando sostituisci un figlio o ricostruisci un widget, libera quello vecchio.** Lo schema
  dei due plugin è `self:free()` e poi `init()`. Attenzione: il `free` di un widget non libera
  la tela di `ScrollableContainer`: la liberano solo il suo `onCloseWidget` e `reset`. Vedi
  `Personalize:rebuild` di LibriMela.
- **Copertine da file con `file_do_cache = false`.** Altrimenti `ImageWidget` le mette in
  `ImageCache`, che ha 8 MiB pensati per le icone di KOReader.
- **Controlla le dimensioni prima di decodificare.** Tascabile legge l'intestazione
  dell'immagine (`util/imagesize`) e rifiuta le immagini troppo grandi. LibriMela non apre mai
  documenti nel processo principale: prende le copertine dalla cache del Cover Browser (D6).

## Cache

Una cache serve solo con una **chiave di validità** e un **limite**, e il limite deve avere chi
lo applica. Esempi:
- Tascabile tiene le copertine su disco entro 60 MB (`Covers:trim`, dalla 0.32.0). La pulizia
  la chiama `Context:trim_covers`, una volta per sessione e a fine aggiornamenti; non toglie
  mai le copertine delle serie in Libreria, in «Continua a leggere» o con capitoli sul
  dispositivo.
- LibriMela tiene in memoria le copertine dei fornitori già ridimensionate, entro 16 MB in
  tutto e 3 MB l'una (4.10.31-4.10.32), e le libera quando si apre un libro.
- Una copertina che dipende dalla Correzione colori ha il livello nella chiave.

L'elenco delle cache dei due plugin, con chiavi e limiti, è in `references/riferimenti.md`.

## Avvio: require pigri

- **LibriMela** carica subito solo `settings`, `themes`, `content/registry` e
  `integration/ui`. Gli ultimi due devono stare in `package.loaded` prima che Tascabile si
  inizializzi: vedi skill `koreader-plugin-integration`. Gli altri moduli passano dal proxy
  `lazy()` di `main.lua`.
- **Tascabile** crea il `Context` al primo uso (`context()` in `main.lua`) e fa i `require`
  dentro le funzioni.
- **Prezzo dei require pigri:** dopo che l'aggiornamento ha scambiato la cartella del plugin,
  un modulo non ancora caricato verrebbe letto dalla versione nuova.
  - LibriMela carica tutti i suoi moduli prima di installare (`LibriMela:installUpdate`).
  - Tascabile chiede di riavviare KOReader. Se nel frattempo un modulo pigro possa caricarsi
    dalla cartella nuova è da verificare.
  - Per l'updater vedi skill `koreader-release-engineering`.
- **Non c'è nessuna misura del tempo di avvio** nei repository.

## Rete e I/O

- **LuaSocket è bloccante** (ADR-004 di Tascabile).
- **In Tascabile ogni richiesta gira in un sottoprocesso,** con `Async.run`
  (`network/async.lua`). Regole del sottoprocesso:
  - fa solo rete e filesystem;
  - restituisce `risultato, errore` con soli dati serializzabili;
  - non tocca libreria e interfaccia: ha una copia della memoria, e le sue modifiche si
    perdono.
- **Lo stato fra sottoprocessi passa da un file.** Per esempio l'intervallo minimo per host
  usa un file con lock (ADR-006). Deduzione da verificare: le cache in memoria riempite dentro
  un lavoro, come `Http.resolved` per il DNS, finiscono con il sottoprocesso.
- **I risultati si applicano nel processo principale.** Si ridisegna solo se la schermata è
  ancora quella visibile. Come si ridisegna e come si raggruppano i ridisegni: vedi skill
  `eink-ui-engineering`.
- **LibriMela non ha sottoprocessi propri.**
  - L'estrazione delle copertine la fa il Cover Browser (`extractInBackground`).
  - L'updater scarica nel processo principale, con limiti di tempo e di dimensione
    (`ARCHITECTURE.md`, «Aggiornamenti»).
- **Scritture su disco solo su eventi:** vedi skill `koreader-data-integrity`.

## CPU nei percorsi caldi

- **Calcola una volta per elemento, non a ogni confronto.** Esempi: le chiavi di ordinamento
  dei titoli (D73 in LibriMela, CHANGELOG 0.23.0 in Tascabile).
- **Calcola una volta per cambiamento, non a ogni ridisegno.** Esempi: la ricerca nell'indice
  di `header.lua` e la copertina della tendina, letta una volta per menu.
- **Correzione colori di LibriMela:** decide pagina per pagina e, dalla 4.10.31, guarda la
  pagina che KOReader ha già preparato, senza disegnarla una seconda volta. Tascabile satura
  ogni copertina una volta sola, già alla sua misura. Le regole cambiano ancora (4.10.34 in
  corso): leggile in D90, L-05 e `librimela/colorfix.lua`, non copiarle qui.
- **Limita i cicli sui dati dell'utente:** la Libreria di LibriMela legge al massimo 10 000
  file e 8 livelli (L-01). Oltre il limite lo dice, non tace.
- **Niente lavoro inutile sul processore dell'e-reader:**
  - HTML letto a segmenti, senza un albero completo (ADR-005);
  - CBZ «stored», senza compressione;
  - CRC-32 calcolato con l'FFI.

## LuaJIT e FFI

- **L'FFI diretta è rara:** si usa solo in `downloads/zip.lua` e in `util/fs.lua` (`M.replace`,
  solo su Windows) di Tascabile, e negli strumenti di sviluppo di LibriMela
  (`tools/bench_library.lua`, la simulazione `tools/colorsoft_sim/`). Il resto passa dai moduli
  `ffi/…` di KOReader.
- **I colori di KOReader sono cdata.** LuaJIT chiama il loro `__eq` anche in un confronto con
  `nil`, e `__eq` fallisce. Un campo che può contenere un colore si confronta con
  `type(x) == "nil"` (D62).
- **«Principio generale»:**
  - nei cicli caldi tieni le funzioni in variabili locali, come `util/sha256.lua`
    (`local band, bor, bxor, bnot = bit.band, bit.bor, bit.bxor, bit.bnot`);
  - costruisci le stringhe lunghe con `table.concat`;
  - fuori dai cicli caldi preferisci il codice chiaro: misura prima di ottimizzare.

## Dove leggere il resto

- `references/procedure.md`: rispondere a «è lento sul Kindle», misurare sul PC, scrivere
  codice con `Blitbuffer`, aggiungere una cache, aggiungere lavoro di rete o I/O.
- `references/riferimenti.md`: misure esistenti, cache dei due plugin, limiti di memoria, simboli
  di KOReader e dei repository con i numeri di riga, limiti noti di prestazioni.
