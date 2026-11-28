# Test

## Come eseguirli

```text
luajit tests/run.lua                  # Linux/macOS/CI
python scripts/lua.py tests/run.lua   # Windows (pip install lupa: LuaJIT 2.1 incorporato)
luajit scripts/check_syntax.lua .     # compila tutti i file Lua
python scripts/package.py             # crea dist/tascabile-e-ink-v<versione>.zip (+ .sha256)
```

Un solo file: `TASCABILE_TEST=test_sources luajit tests/run.lua`.

## Esito al 28/11/2026 (eseguiti sul PC Windows 11 con LuaJIT 2.1 via lupa)

**68 test superati, 0 falliti** · 54 file Lua compilati senza errori · ZIP
verificato (apertura del plugin estratto dallo ZIP, 4 sezioni costruite).

La pipeline GitHub Actions (`.github/workflows/ci.yml`) è scritta ma **non è ancora
stata eseguita**: il repository esiste solo in locale.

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
