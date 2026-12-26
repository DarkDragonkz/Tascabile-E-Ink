# Test

## Come eseguirli

```text
luajit tests/run.lua                  # Linux/macOS/CI
python scripts/lua.py tests/run.lua   # Windows (pip install lupa: LuaJIT 2.1 incorporato)
luajit scripts/check_syntax.lua .     # compila tutti i file Lua
luacheck --no-color tascabile.koplugin tests scripts   # regole in .luacheckrc (dalla 0.23.0)
python scripts/package.py             # crea dist/tascabile-e-ink-v<versione>.zip (+ .sha256)
luajit tests/bench.lua                # misure del modello, non è un test (dalla 0.23.0)
```

Un solo file: `TASCABILE_TEST=test_sources luajit tests/run.lua` (dalla 0.38.1 vale per ogni
file: il runner installa da sé gli stub di KOReader). La CI usa
`luajit tests/run.lua . "$RUNNER_TEMP/tascabile-tests"` (secondo argomento: cartella
temporanea). Regole per test e fixture: `CONTRIBUTING.md`.

## Stato attuale

In CI (LuaJIT, Linux) passano **623 test** (0.51.0: capitoli solo in AVIF e fonti collegate; 0.50.2: capitolo finito, annullato o in pausa mentre si legge; 0.50.1: logica di tutto il codice, un test per difetto in `test_logic.lua` e `test_tracker.lua`; 0.50.0: salvataggi dopo la schermata, copertine pronte e a gruppi, testi compressi, copie della cache; 0.49.5: numeri di pagina insoliti e pagina interrotta di MangaWorld, registro senza titoli; 0.49.4: immagini interrotte, capitoli incompleti, copertine grandi, precedenza al capitolo toccato; 0.49.3: connessione riusata tra le pagine, schermate costruite una volta sola; 0.49.2: ultima pagina in arrivo, capitoli lasciati a metà, anteprima e capitolo finito; 0.49.0: leggere mentre scarica e capitolo successivo da solo, `test_early.lua` con rete lenta finta; 0.48.0: pagina della serie D, copertina = serie, attese con «Annulla», «⋯» e area toccata davvero, pagine col dito ovunque; 0.47.0: testata bassa di LibriMela 4.16 nelle pagine di Tascabile, «Altre impostazioni: LibriMela › · KOReader ›», ogni modulo si carica prima di un aggiornamento, «Annulla» col foglio vero; 0.46.1: moduli caricati prima di un aggiornamento, «Annulla» e AniList, «Riprova»; 0.46.0: niente righe doppie e primo catalogo grande come le tue serie; errori di lettura online con «Riprova» e «Scheda della serie», «No» al Wi-Fi, AniList in sola lettura aprendo da fuori, «Annulla» dopo le azioni in blocco anche per AniList, barra della selezione con i nomi, legenda con il tocco lungo e le icone d'angolo, `collections` per LibriMela con la MINOR 4 e 5, TascabileOpenSeries e current_chapter(), testate G-2/G-5, frecce sul margine, pagina della fonte piena, Trama e dettagli, Novità «Segna tutte come viste», tocco lungo sulle copertine, ripieghi per parte della scheda, cinque mutazioni della scheda, riavvio con l'evento Restart; 0.45.1: il titolo della serie nella barra anche a pagina 1; 0.45.0: scheda della serie a riquadri che riempiono la pagina, loghi delle fonti in Esplora, Ricerca a file di copertine, capsule dei filtri nel Catalogo, dati a coppie in Trama e dettagli; 0.44.5: testata «‹ titolo» con testo grigio e pulsanti insieme, limite del 40%, nomi delle fonti interi nelle schede strette; 0.44.4: dopo un aggiornamento installato lo stato per LibriMela è «restart»; 0.44.3: Esplora dalla revisione della 0.44.1, cartella delle copertine anche dopo un avvio non riuscito; 0.44.2: dentro LibriMela 4.11+ gruppi piatti, testata «‹ titolo» e margini della pagina di LibriMela; 0.44.1: sul Kindle, con la cartella impostazioni relativa, le copertine delle serie arrivano alla Home e alla Libreria di LibriMela; 0.44.0: Esplora con le fonti in cima, le tue serie e i cataloghi, piena fino in fondo in ogni altezza; 0.43.5: spazio tra il titolo con la riga nera e i pulsanti di un'intestazione grande; 0.43.4: l'opzione `new_badge` di LibriMela passa dal provider registrato; 0.43.3: copertine di Atsumaru e di LibriMela senza aprire le schede, novità in fondo alla didascalia, pagine parziali nell'avviso, controllo automatico secondo LibriMela, conferme di «Svuota la coda» e del file importato; 0.43.2: la casetta di LibriMela non riapre la scheda; 0.43.1: copertine medie di Atsumaru col nome che il CDN ha; 0.43.0: scelte S-06, S-07, S-11 e S-12 dell'analisi dell'interfaccia; 0.42.0: scelte S-03, S-05, S-07 e S-09 dell'analisi dell'interfaccia; 0.41.0: scelte S-01, S-08, S-14…S-18 dell'analisi dell'interfaccia, un lampo solo chiudendo un capitolo, byte non validi contati come caratteri nei nomi delle raccolte, «riavvia KOReader» se LibriMela rifiuta con la UI API giusta; 0.40.4: «Aggiorna LibriMela» con un'altra UI API o un attach rifiutato, nomi delle raccolte contati in caratteri; 0.40.3: loghi disegnati con un buffer, rinomina verso un nome già usato, bordi dei fogli e del segno offline; 0.40.2: dimensione del quadratino dei loghi; 0.40.1: loghi leggibili in notte, Novità sopra Esplora, raccolte rinominate ed eliminate, colonne dei cataloghi, «Continua a leggere» con una fonte non caricata; 0.40.0: solo Mela, Esplora come base senza LibriMela, impostazioni vecchie lette come Mela, fonte «non caricata», download che ripartono, opere sistemate una per una, file dei capitoli riparato una volta; 0.39.4: fonte rotta saltata, riapertura senza salvataggi, libreria in sola lettura; 0.39.3: ripresa che non torna indietro, capitolo più vicino, opere già collegate, registro, Libreria di LibriMela, tracking_off, scollegamento, numeri ripetuti; 0.39.2: collegamento a una serie MangaDot, «Continua a leggere», moved_to, copertine e menu delle fonti tolte, estratto delle novità); `luacheck` dà 0 avvisi. Nei file ci sono 486 `T.test`,
tutti eseguiti. Con `lupa` su Windows alcuni test di
`test_storage` e `test_downloads` falliscono per percorsi e rinomine di Windows: fa fede la CI.
Gli esiti versione per versione fino alla 0.25.0 sono in
[`docs/archivio/TEST-esiti.md`](archivio/TEST-esiti.md).

## Dispositivi

Gli script degli emulatori leggono le misure da `scripts/devices.sh`; il test «UI: Mela × Colorsoft
e Paperwhite…» le prova tutte. Tutti a 300 dpi. LibriMela usa la stessa misura per il Colorsoft.

| Dispositivo | Nome negli script | Schermo | Colore |
|---|---|---|---|
| Colorsoft | `colorsoft` | 1272×1696, letto da KOReader sul Kindle vero (`crash.log`); il pannello è dichiarato 1264×1680 | sì |
| Paperwhite 2024 | `paperwhite2024` | 1264×1680, dichiarato: KOReader potrebbe leggere un valore diverso | no |
| Paperwhite 5 | `paperwhite5` (`paperwhite` in `emu-iso.sh`) | 1236×1648 | no |
| Paperwhite 3 e 4 | `paperwhite3` (`paperwhite` in `emulatore.sh`) | 1072×1448 | no |

## Prove nell'emulatore

Uso, tocchi e screenshot nell'intestazione di `scripts/emu-iso.sh`. Cartelle e display sono
sempre propri: `~/koreader-dev` è dell'utente e non si tocca. Per esempio:

```bash
KODEV=~/tasc-dev ISO=~/tasc-dev/emu-iso/koreader OUT=~/tasc-dev/out DISP=:77 \
    scripts/emu-iso.sh start colorsoft prova
```

Procedure e insidie:

- **Prova E-3, dopo ogni release.** Nell'emulatore, su una copia del profilo del Kindle che resta
  sul PC (mai nei repository, su GitHub o nelle release), con le versioni di Tascabile e LibriMela
  installate nella copia. Aggiornare Tascabile dal menu Aggiornamenti alla nuova release (SHA-256
  verificato) e riavviare: nessun errore nel registro. Confrontare i dati prima e dopo (serie,
  stati, letture, file dei capitoli, CBZ) e controllare che non resti nessuna `.old`. AniList resta
  in sola lettura. Uscire dal menu di KOReader e non con un segnale, che chiude prima dei
  salvataggi. Nel CHECKPOINT l'esito si registra come «emulatore con copia del Kindle». La prova
  nei due ordini con LibriMela (prima l'uno, poi l'altro) è stata fatta per la 0.36.3 e non si
  ripete a ogni release.
- Copiare un profilo riscrive i percorsi: le serie locali chiedono «Ricontrolla» una volta e
  compaiono 4 file dei capitoli vuoti. È un effetto della copia, non un difetto.
- Dopo l'OTA «Riavvia» chiude KOReader senza riaprirlo nell'emulatore (sul Kindle riparte da solo):
  riaprirlo a mano.
- Riposo: tasto F2. Rete che cade: fermare il gateway di prova. Orizzontale: `fm_rotation_mode = 1`
  nel profilo.
- Aggiornamento interrotto: creare a mano `tascabile.koplugin.old` e `.update`; all'avvio il registro
  dice «rimossi i resti… 2». Con la sola `.old` Tascabile non viene caricato (limite noto).
- Controllo DNS: `127.0.0.1.nip.io` e `192.168.1.1.nip.io` devono risultare rete locale.
- «Licenza» in Informazioni si apre solo se `LICENSE` è nella cartella del plugin (pacchetto della
  release); con il plugin copiato dal repository la riga è senza freccia.

## Tre categorie, distinte

### 1. Test eseguiti realmente (codice vero, dati reali)

| File | Cosa verifica |
| --- | --- |
| `test_util.lua` | serializzazione sicura (rifiuta codice), entità HTML anche doppie, URL (query, join, **validazione**: solo https, host consentiti, IP privati, credenziali, porte), numeri di capitolo, date IT/EN/ISO, **nomi di file e path traversal**, CRC-32 (anche variante FFI), JSON, normalizzazione capitoli |
| `test_http.lua` | redirect validati, blocco di redirect verso altri host o `http`, **rilevamento Cloudflare**, retry su 503/429, errori di rete e timeout, 404/403 come errori (mai liste vuote), **limite di dimensione**, controllo che il file sia un'immagine, intervallo tra richieste |
| `test_storage.lua` | scrittura atomica e backup, **ripristino da file corrotto**, **migrazioni** e blocco dei downgrade, impostazioni, libreria (stati, preferiti, raccolte), **progressi**/letti/non letti, nuovi capitoli, ordinamenti, persistenza, **progressi conservati dopo l'eliminazione del CBZ**, backup/ripristino, esportazione JSON, importazione cartelle locali |
| `test_sources.lua` | **parser su pagine reali**: MangaWorld (ricerca, archivio, Home, scheda, 403 capitoli con volumi, 24 pagine del lettore), WeebCentral (ricerca, popolari, ultimi aggiornamenti, scheda, 403 capitoli, 24 pagine), Read Comics Online (elenco, ricerca, titoli doppiamente codificati, scheda, issue/annual, 45 pagine); parametri di rete (esclusione 18+, paginazione); Cloudflare → errore esplicito; contratto del registro |
| `test_atsu.lua` | Atsumaru su **risposte sintetiche** (`fixtures/atsu/*-sintetico.json`): ricerca e elenchi solo fumetti, copertine mai AVIF, scheda con id AniList, **id del capitolo = numero** anche quando cambia il gruppo (T-01), versione da scaricare per numero, pagine solo dal CDN, rete con trasporto finto, importazione AniList |
| `test_downloads.lua` | ZIP: scrittura, elenco, **verifica CRC** e rilevamento di un byte corrotto, nomi pericolosi, file troncati; download di un capitolo completo in CBZ verificato con `ComicInfo.xml`; **ripresa dopo interruzione** senza riscaricare; immagini non valide, troppo grandi, capitolo oltre il limite, **spazio insufficiente**, host non consentito, percorsi sicuri |

Le fixture sono pagine reali: MangaWorld e WeebCentral catturate il 28/11/2026,
Read Comics Online il 27/10/2026 (dal repository Tascabile). Le immagini nei test sono
JPEG sintetici minimi: nessuna tavola reale è inclusa.

### 2. Test simulati (UI con stub di KOReader)

`test_ui_smoke.lua` sostituisce i widget di KOReader con stub
(`tests/stubs/koreader.lua`) che calcolano misure plausibili per lo schermo del
Colorsoft (1272×1696, `scaleBySize` reale) e attraversano l'albero come `paintTo`.
Verifica: costruzione di Home, Libreria, Esplora, pagina fonte, catalogo, ricerca
globale, scheda serie, Download, Altro, Fonti; che **ogni schermata entri nell'altezza
disponibile**; navigazione con tocchi simulati; flusso **lettura online → CBZ in cache
→ `ReaderUI:showReader`** con `inverse_reading_order` per i manga; **salvataggio dei
progressi dagli eventi del lettore** e ritorno a Tascabile; coda download con pausa e
ripresa; temi; contrasto WCAG delle palette.

Questi test **non** provano l'aspetto reale, il rendering dei font, le prestazioni né il
comportamento dei veri widget KOReader.

### 3. Prove sul Kindle

Cosa guardare quando si prova sul Kindle: `docs/development/KNOWN_LIMITATIONS.md`, sezione «Da
guardare nelle prove sul Kindle»; gli esiti si registrano in `docs/development/CHECKPOINT.md`.
