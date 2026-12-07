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

Un solo file: `TASCABILE_TEST=test_sources luajit tests/run.lua`. La CI usa
`luajit tests/run.lua . "$RUNNER_TEMP/tascabile-tests"` (secondo argomento: cartella
temporanea). Regole per test e fixture: `CONTRIBUTING.md`.

## Esito al 07/12/2026 (v0.25.0)

**Test automatici:** 254 superati, 0 falliti con LuaJIT nella CI («CI e release», run
47910439870 sul tag `v0.25.0`); luacheck 0 avvisi; sintassi di 87 file Lua senza errori. Con
lupa su Windows 248 superati e 6 falliti: 4 in `test_storage.lua` (backup e importazione, che
vogliono percorsi assoluti Unix) e i 2 già noti di `test_downloads.lua` (rinomina). Sulla CI
gli stessi casi passano.

Casi nuovi delle release 0.23.0–0.25.0 (da 240 della 0.22.1 a 254), con il nome del test:
- 0.23.0: «coda §8: …» (una fonte irraggiungibile ferma solo i suoi capitoli; un gateway che
  non risponde ferma solo le fonti che lo usano; centinaia di capitoli senza tentativi a
  raffica; la lettura subito ignora le attese), «coda §9: lo stato del gateway letto con la
  configurazione vecchia…», «LibriMela: «Riprendi» apre il file della serie indicata anche con
  id di capitolo uguali», «testo: stato della fonte ed etichette generiche in italiano…».
- 0.24.0: «coda: la promozione non cancella un CBZ fuori dalla cache online (SEC-002)»,
  «zip: una directory centrale oltre il limite viene rifiutata (SEC-003)», «library: un backup
  con percorsi relativi o con «..» viene rifiutato (SEC-002)»; controlli aggiunti per gli
  indirizzi numerici insoliti e per il token nella copia `.corrupt`.
- 0.25.0: «trasporto KOReader: HTTPS sempre con verifica del certificato…», «gateway:
  certificato non valido o assente…», «gateway: protocollo facoltativo, stato di un'altra
  configurazione ignorato», «UI: la verifica del Network Gateway dice quale passo non è
  riuscito, senza token».

**Emulatore e Kindle:** per la 0.23.0–0.25.0 nessuna prova nuova registrata in
`docs/development/TEST_RESULTS.md` (l'ultima è la 0.22.1). La verifica dei certificati è stata
provata nel runtime di KOReader (CHANGELOG 0.25.0). **Kindle vero: non provato.**

## Esito al 07/12/2026 (v0.12.0-alpha.4, unita a `main`)

**Test automatici:** 174 superati, 0 falliti con LuaJIT in WSL
(`MSYS_NO_PATHCONV=1 wsl luajit tests/run.lua . /tmp/tasc-tests` da Git Bash); con lupa su
Windows 172 superati più i 2 di `test_downloads.lua` già noti (rinomina). Sono gli stessi
174 casi: i 2 falliscono solo su Windows. La alpha.4 aggiunge a `test_simpleui_library.lua`
i controlli su `source` e `new_count`. Sintassi: 77 file, 0 errori.

**Emulatore Colorsoft (1264×1680), profilo `ko_home_tascabile_colorsoft`:** Tascabile
alpha.4 e LibriMela 4.0.0-alpha.12 si caricano senza errori Lua; Tascabile si apre dal menu
☰ con «Continua a leggere» (One Piece, Capes), Esplora e Altro. Prova di avvio, non di
ricerca o download. Non provati: Paperwhite, Kindle reale.

## Esito al 06/12/2026 (ramo `feature/librimela-content`: aspetto di LibriMela)

**Test automatici (lupa su Windows):** 171 superati, più i 2 di `test_downloads.lua` già noti
su Windows (rinomina fallita). Sintassi: 77 file, 0 errori.

Nuovo caso in `test_ui_smoke.lua`, con un'API di LibriMela finta:
- senza LibriMela, o con un'API di versione diversa, spenta o in errore, nulla cambia;
- con LibriMela: barre, sezione d'ingresso, stile e tema `librimela`, titoli serif;
- menu come foglio d'azioni; se il foglio non si apre, menu nativo;
- «Esplora» gestita da Tascabile; la scheda accesa chiude Tascabile;
- `host_origin`; «Stile senza LibriMela».

Revisione visiva D4.6 (stesso giorno): 172 superati più i 2 noti. Nuovi casi:
- icone con il tema chiaro invertito dallo schermo;
- `on_refresh` passato a LibriMela, con il tema che segue la modalità notte.

Nell'emulatore (D4.6.7, D4.6.9 nel repository LibriMela):
- capitolo chiuso: torna la scheda della serie con «Libreria» accesa;
- di notte, icone senza quadrato chiaro, anche cambiando la modalità a finestra aperta.

**Emulatore (profilo LibriMela 4, Kindle 1272×1696):** prove D4.5.1–D4.5.11 in
`docs/development/TEST_RESULTS.md` del repository LibriMela, con gli screenshot prima/dopo.
Non provati: Paperwhite, Kindle reale, ricerca e download.

## Esito al 05/12/2026 (v0.11.0: Home e Library di SimpleUI)

**Test automatici (LuaJIT su Linux/WSL):** 170 superati, 0 falliti con l'estensione reale
di SimpleUI (`TASCABILE_SUI_DIR=…/simpleui.koplugin luajit tests/run.lua`); senza
`TASCABILE_SUI_DIR` il caso che carica SimpleUI viene saltato. Sintassi: 133 file, 0
errori. luacheck di KOReader: Tascabile 0 errori (i 2 avvisi di `util/html.lua` già
noti); `sui_external_content.lua` 0 avvisi; gli altri file di SimpleUI toccati hanno gli
stessi avvisi di `main` (45 = 45).

Nuovi casi:
- `test_simpleui_library.lua`: niente registrazione senza SimpleUI o con un'API diversa;
  una voce per serie (anche senza download); «offline» solo con file veri; didascalie
  con la % del capitolo; un CBZ è di Tascabile solo se il percorso è registrato e la serie
  è in libreria (stesso titolo da fonti diverse, file spostato, serie tolta); apertura,
  azioni, menu e ricerca nelle fonti con provenienza e stato della Library; «Continua a
  leggere» con libri e serie in ordine, senza doppioni, senza libri finiti o cancellati;
  il modulo entra in altezza (1216, 600, 300). Con l'estensione reale: unione nella
  Library, filtri per tipo e offline, file dei capitoli nascosti, bookinfo sintetico,
  ricerca, validazione dei fornitori.
- `test_ui_smoke.lua`: Novità in elenco e tocco → scheda filtrata sui nuovi (il filtro
  vale una volta).
- `test_util.lua`: `html.squish` non spezza più le lettere accentate. **Bug trovato
  nell'emulatore:** la classe `[%s\194\160]` toglieva i byte A0/C2 anche da «à» (C3 A0),
  da qui «capacit�» nelle trame. Le trame già salvate restano rovinate finché la serie
  non viene riletta dalla fonte.

**Emulatore Colorsoft (1264×1680) con SimpleUI 3.1.1 + patch, profilo di prova con due
EPUB, un CBZ locale e le serie di Tascabile:**
- Library: cartella, EPUB, CBZ locale e One Piece («Cap. 181 · 30%», poi «3 nuovi · …»);
  niente nastro «New» sulle serie già lette (corretto durante la prova).
- Foglio della Library: Tutti/Libri/Manga/Comics, «Disponibili offline», voci di
  Tascabile. Manga → solo One Piece; Comics → solo il CBZ locale. Scegliendo una voce di
  Tascabile il foglio si chiude (corretto durante la prova).
- Serie dalla Library: scheda Library accesa; filtro «Scaricati» (2 di 1203), Dettagli;
  «indietro» → Library (prima andava alla Libreria interna di Tascabile: corretto, con
  `keepLibrary` di SimpleUI).
- Riprendi → lettore a pagina 6/20 (30%) → Esci → scheda → indietro → Library.
- Ricerca «pie»: riga «Cerca «pie» nelle fonti di Tascabile» e One Piece.
- Home: modulo aggiunto dal configuratore (categoria Books); One Piece, Capes e un libro
  in ordine di lettura; pressione lunga su una serie; scheda aperta dalla Home con la
  scheda Home accesa e ritorno alla Home (corretto durante la prova); tocco su One Piece
  → lettore → Esci → Home.
- Novità dal foglio della Library: elenco con copertina, fonte e «3 nuovi» (capitoli
  segnati come nuovi a mano nel profilo di prova); tocco → scheda con «Nuovi», 3 di 1203.
- Nessun errore Lua nel log.

**Emulatore Paperwhite (1072×1448):** Home con il modulo, Library, scheda della serie.

**Emulatore con SimpleUI ufficiale (3.1.1 senza patch):** il modulo «Continua a leggere»
funziona; la Library resta quella di SimpleUI (nessuna serie, nessun errore). Anche i
test automatici con `TASCABILE_SUI_DIR` su SimpleUI senza patch: 169 superati, nessuna
registrazione.

**Non provato:** Kindle reale (né Colorsoft né Paperwhite); vista piatta con capitoli
scaricati dentro la cartella home (coperto solo dai test automatici); modalità notte e
scala dei caratteri di SimpleUI con la Library unificata.

## Esito al 05/12/2026 (v0.10.0)

**161 test automatici superati, 0 falliti con LuaJIT su Linux**; luacheck di KOReader:
0 errori (2 avvisi già presenti in `util/html.lua`). Nuovi casi della v0.10.0:

- `test_resume.lua`: «Continua» dal 181 al successivo per ID e ordine senza segnare i
  precedenti; in pari / serie completata; capitolo tolto dalla fonte (per numero e per
  posizione); serie completate e abbandonate fuori da Continua ma in cronologia; novità
  non azzerate da un capitolo vecchio, niente doppi conteggi; migrazione schema 1 → 2.
- `test_ui_smoke.lua`: apertura e chiusura di Serie e Download senza listener in più né
  salvataggi doppi (anche chiusura esterna e cambio di scheda); nessun ridisegno dopo
  la chiusura; stessa proposta di Continua in Home, scheda e modulo; colonne scelte
  anche dentro SimpleUI; barra delle pagine solo con più pagine; didascalie e segni
  sulle copertine; Altro senza titoli isolati (3 altezze × con e senza SimpleUI);
  pagine dei capitoli senza salti né doppioni dopo aggiornamento, cambio di ordine e di
  altezza, «Vai al capitolo» e «In lettura»; moduli a 5 larghezze, colori come l'app e
  modalità notte.

**Emulatore (05/12/2026):**
- Colorsoft con SimpleUI 3.1.1: Home con il modulo («Cap. 181 · 10%»), Libreria a 4
  colonne senza barra delle pagine, scheda della serie, «In lettura» (pagina 129, ▶ sul
  181).
- Paperwhite (1072×1448) con SimpleUI: Libreria, Altro in 4 pagine senza titoli isolati,
  «Colori» → Bianco e nero e il modulo diventa grigio; capitolo 181 aperto dal modulo,
  letto fino al 30%, uscita: la scheda dice «Riprendi · Cap. 181 · 30%» e il modulo
  «30%».
- Paperwhite senza SimpleUI (grigi, stile C): Home con «Riprendi · Cap. 180», capitolo
  aperto e chiuso, scheda con «NUOVO» migrato dalla v0.9 e menu «…».
- Colorsoft senza SimpleUI (stile A): Home con «Cap. 181 · 10%» e segni offline.

**Kindle vero:** non ancora provato.

## Esito al 05/12/2026 (v0.9.0)

**148 test automatici superati, 0 falliti con LuaJIT su Linux** (v0.9.0: integrazione con un SimpleUI simulato: barre, schede, altezze, moduli) (come la CI; con lupa su Windows due test di `test_downloads.lua` che simulano una rinomina fallita non passano, anche sulla v0.8.1 senza modifiche) (v0.8.2: temi in grigi neutri, niente Sepia; v0.8.0: in `test_ui_smoke.lua` tre stili × Colorsoft e Paperwhite × colori e bianco e nero, e l'icona per SimpleUI; v0.7.0: `test_update.lua` con 7 test
su SHA-256, release di GitHub, download verificato e installazione con ripristino; v0.6.0: `test_batcave.lua` con 9 test, di
cui 3 sulla rotta immagini del gateway: pagine di un capitolo, errori senza nuovi
tentativi, copertine; v0.4.0: test del Network Gateway in `test_gateway.lua`; prove
dal vero in `docs/GATEWAY.md`) (PC Windows 11, LuaJIT 2.1 via lupa);
luacheck con la configurazione di KOReader: 0 errori (2 avvisi già presenti in
`util/html.lua`).

### Prove nell'emulatore di KOReader (WSL, 30/11/2026)

Nuova categoria, tra i test simulati e il Kindle: **KOReader vero** (commit
`f748eaa96`, emulatore SDL in `~/koreader-dev`), widget, eventi, rete, TLS,
sottoprocessi, decodifica immagini e lettore reali; schermo e tocchi emulati
(`scripts/emulatore.sh`, Xvfb + xdotool + screenshot). Dati reali di MangaWorld.

| Prova | Colorsoft 1264×1680 colori | Paperwhite 1072×1448 B/N |
| --- | --- | --- |
| Apertura dal menu ☰, Home, Esplora, barra in basso | ✔ | ✔ |
| "Cerca titoli": finestra + ricerca "one piece" (MangaWorld 7, WeebCentral 5 risultati) | ✔ (prima: nulla) | ✔ |
| MangaWorld → Più letti (copertine reali) → One Piece (1202 capitoli, 135 pagine) | ✔ | ✔ |
| Vai al capitolo 1050 → pagina 18/135 con ▶ | ✔ | ✔ |
| Menu download e cestino | ✔ (prima: nulla) | ✔ |
| "5 da Capitolo 1050": 5 CBZ reali (18–21 pagine, ~25 MB ciascuno) | — | ✔ |
| Capitolo 180: 10 doppie pagine → 20 pagine 902×1385, ordine destra→sinistra verificato a occhio | ✔ (lettura online) | ✔ (download) |
| Lettore: pagina intera, una per schermata, tocco a sinistra = avanti (62 → 63) | ✔ | parziale (prima del fix zoom) |
| Fine capitolo → "Capitolo successivo" → 181 scaricato e aperto nello stesso lettore | ✔ | — |
| Chiusura del lettore → Tascabile riaperto con "Continua: Capitolo 181", 180 letto | ✔ | — |

Limiti dell'emulatore: tastiera fisica del PC (la tastiera a schermo del Kindle non
compare), il Paperwhite emulato mostra le copertine a colori (lo schermo SDL è a
colori; l'interfaccia di Tascabile invece usa i grigi), nessuna misura di tempi o
memoria del Kindle, nessun refresh e-ink reale.

### Storico

Aggiornamento 29/11/2026 (v0.2.2): **79 test superati, 0 falliti** (v0.2.2: modalità pagina, impostazioni KOReader azzerate per i file nuovi, convivenza con SimpleUI; v0.2.1: uscita con la X ed eliminazione rapida; v0.2.0, nuovi:
`test_spreads.lua` con 5 test, più 2 in `test_ui_smoke.lua`: fine del capitolo con
`switchDocument`, modalità notte). Il backend immagini reale di KOReader
(`downloads/image_koreader.lua`) non si può eseguire sul PC: nei test è sostituito da
uno finto, quindi decodifica e JPEG reali vanno provati sul Kindle.

v0.1.0: **68 test superati, 0 falliti** · 54 file Lua compilati senza errori · ZIP
verificato (apertura del plugin estratto dallo ZIP, 4 sezioni costruite).

La pipeline GitHub Actions del repository pubblico (`.github/workflows/ci.yml`)
configura su `main` e nelle pull request il controllo sintattico, il test offline
e la creazione del pacchetto. Il job di pubblicazione richiede un tag di versione.

## Tre categorie, distinte

### 1. Test eseguiti realmente (codice vero, dati reali)

| File | Cosa verifica |
| --- | --- |
| `test_util.lua` (11) | serializzazione sicura (rifiuta codice), entità HTML anche doppie, URL (query, join, **validazione**: solo https, host consentiti, IP privati, credenziali, porte), numeri di capitolo, date IT/EN/ISO, **nomi di file e path traversal**, CRC-32 (anche variante FFI), JSON, normalizzazione capitoli |
| `test_http.lua` (10) | redirect validati, blocco di redirect verso altri host o `http`, **rilevamento Cloudflare**, retry su 503/429, errori di rete e timeout, 404/403 come errori (mai liste vuote), **limite di dimensione**, controllo che il file sia un'immagine, intervallo tra richieste |
| `test_storage.lua` (10) | scrittura atomica e backup, **ripristino da file corrotto**, **migrazioni** e blocco dei downgrade, impostazioni, libreria (stati, preferiti, raccolte), **progressi**/letti/non letti, nuovi capitoli, ordinamenti, persistenza, **progressi conservati dopo l'eliminazione del CBZ**, backup/ripristino, esportazione JSON, importazione cartelle locali |
| `test_sources.lua` (16) | **parser su pagine reali**: MangaWorld (ricerca, archivio, Home, scheda, 403 capitoli con volumi, 24 pagine del lettore), WeebCentral (ricerca, popolari, ultimi aggiornamenti, scheda, 403 capitoli, 24 pagine), Read Comics Online (elenco, ricerca, titoli doppiamente codificati, scheda, issue/annual, 45 pagine); parametri di rete (esclusione 18+, paginazione); Cloudflare → errore esplicito; contratto del registro |
| `test_downloads.lua` (7) | ZIP: scrittura, elenco, **verifica CRC** e rilevamento di un byte corrotto, nomi pericolosi, file troncati; download di un capitolo completo in CBZ verificato con `ComicInfo.xml`; **ripresa dopo interruzione** senza riscaricare; immagini non valide, troppo grandi, capitolo oltre il limite, **spazio insufficiente**, host non consentito, percorsi sicuri |

Le fixture sono pagine reali: MangaWorld e WeebCentral catturate il 28/11/2026,
Read Comics Online il 27/10/2026 (dal repository Tascabile). Le immagini nei test sono
JPEG sintetici minimi: nessuna tavola reale è inclusa.

### 2. Test simulati (UI con stub di KOReader)

`test_ui_smoke.lua` (14) sostituisce i widget di KOReader con stub
(`tests/stubs/koreader.lua`) che calcolano misure plausibili per lo schermo del
Colorsoft (1264×1680, `scaleBySize` reale) e attraversano l'albero come `paintTo`.
Verifica: costruzione di Home, Libreria, Esplora, pagina fonte, catalogo, ricerca
globale, scheda serie, Download, Altro, Fonti; che **ogni schermata entri nell'altezza
disponibile**; navigazione con tocchi simulati; flusso **lettura online → CBZ in cache
→ `ReaderUI:showReader`** con `inverse_reading_order` per i manga; **salvataggio dei
progressi dagli eventi del lettore** e ritorno a Tascabile; coda download con pausa e
ripresa; temi; contrasto WCAG delle palette.

Questi test **non** provano l'aspetto reale, il rendering dei font, le prestazioni né il
comportamento dei veri widget KOReader.

### 3. Verifiche che richiedono il Kindle fisico (non eseguite)

- installazione dal menu Plugin di KOReader v2026.07.1 (kindlehf) e apertura dal menu ☰;
- resa di palette, icone SVG e simboli (✓ ● ◐ ☐ ☑) sul Kaleido, ghosting e frequenza del
  refresh completo;
- sottoprocessi reali (`runInSubProcess`), Wi-Fi, TLS con il bundle CA di KOReader;
- download reale di capitoli MangaWorld e WeebCentral, tempi e memoria;
- lettore: direzione RTL, doppia pagina in orizzontale, zoom, ritaglio, webtoon in
  scorrimento continuo, ripresa della pagina, capitolo successivo dal menu;
- gesture (swipe tra pagine, pressione lunga), tasti pagina;
- consumo di batteria (nessuna misura dichiarata).

Procedura consigliata per la Fase 8: vedi `README.md` → "Prima prova sul Kindle".
