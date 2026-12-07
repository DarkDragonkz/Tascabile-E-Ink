# Report finale dei test · Tascabile E-Ink 0.27.0

Data: 07/12/2026. Cosa è stato provato durante la finalizzazione (0.22.1 → 0.27.0), con che cosa e
con quale esito. Le verifiche che richiedono il Kindle sono elencate a parte in
[KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) e **non** sono dichiarate superate.

## Test automatici

**264 test, 0 falliti** (LuaJIT in WSL e in CI su Ubuntu; CI della 0.27.0: run 47924295744). Registro
completo: `Tascabile_Final/evidenze/test-0.27.0.log`. Alla 0.22.1 erano 240.

| File | Test | Cosa copre |
|---|---|---|
| `test_ui_smoke.lua` | 79 | Schermate con gli stub di KOReader: testi, traduzioni, avvisi scorrevoli, diagnostica del gateway, LibriMela 1.3–1.5 |
| `test_downloads.lua` | 39 | Worker, CBZ, coda: interruttori per ambito (anche `UPSTREAM_*`), attese per capitolo, gateway cambiato, promozione, ComicInfo, avanzamento complessivo |
| `test_storage.lua` | 26 | Store, libreria, backup (percorsi), impostazioni |
| `test_sources.lua` | 16 | Analisi delle pagine delle fonti (fixture) |
| `test_simpleui_library.lua` | 15 | Libreria unificata di LibriMela e SimpleUI, «Riprendi» con id uguali (FIN-001) |
| `test_http.lua` | 18 | Client HTTP, trasporto KOReader, verifica TLS (anche senza bundle), nessun nuovo tentativo dopo un errore di certificato, nomi che risolvono verso la rete locale |
| `test_util.lua` | 14 | URL e indirizzi locali, testo, etichette |
| `test_update.lua` | 14 | Aggiornamenti: release, sha256, installazione, resti di un aggiornamento interrotto |
| `test_gateway.lua` | 13 | Client del gateway, token (anche nel file danneggiato), protocollo, configurazione superata, errori TLS |
| `test_batcave.lua` | 9 | BatCave tramite gateway |
| `test_gateway_images.lua` | 8 | Rotta immagini, stato delle capacità, orologio, limite in pixel delle copertine |
| `test_resume.lua` | 6 | Ripresa della lettura |
| `test_spreads.lua` | 6 | Doppie pagine |
| `test_async.lua` | 1 | Sottoprocessi |

Test nuovi della finalizzazione: 24 (3 dopo la revisione indipendente, 5 nella 0.27.0). Tra questi:
- FIN-001;
- 5 test della coda per ambito;
- avvisi scorrevoli;
- traduzioni;
- SEC-001/002/003 e T4;
- verifica TLS;
- diagnostica e protocollo del gateway;
- ComicInfo;
- orologio;
- 0.27.0: HTTPS senza bundle, DNS verso la rete locale, copertine in pixel, resti di un
  aggiornamento, avanzamento complessivo della coda.

**Stabilità.** Due test confrontavano con l'ora vera e fallivano di rado, quando l'orologio di WSL tornava
indietro. Ora usano un orologio fisso. Prova dopo la correzione: 15 esecuzioni complete di seguito,
0 errori.

**Qualità del codice.** luacheck in CI: 0 avvisi, 0 errori su 87 file (codice, test, script).

**Prestazioni.** `tests/bench.lua`, vedi [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md).

## Runtime di KOReader (WSL, v2026.07.2-363)

| Prova | Esito |
|---|---|
| Trasporto di Tascabile verso GitHub con `verified` | 200 |
| Certificato autofirmato, scaduto, host sbagliato | Rifiutati con il messaggio di LuaSec |
| Gateway di prova con la sua CA / senza | 200 / rifiutato |
| Risolutore DNS di Tascabile (0.27.0): `127.0.0.1.nip.io`, `192.168.1.1.nip.io` | Riconosciuti come rete locale |
| Risolutore DNS: `github.com`, `api.github.com` | Pubblici |
| Bundle `data/ca-bundle.crt` nel pacchetto di KOReader v2026.07.2 | Presente |

## Emulatore

Copia isolata di KOReader in WSL, gateway di prova (`scripts/fake_gateway.py`), solo contenuti di prova
(nessuna copertina o pagina reale). Screenshot in `Tascabile_Final/`.

| Cartella | Ambiente | Cosa mostra | Esito |
|---|---|---|---|
| `p0/a00–a19`, `b01–b05`, `c01` | Colorsoft, LibriMela 4.10.5 | P0 Alfa/Beta: «Riprendi» e scheda della serie giusta, coda con fonte e gateway fermi, avvisi lunghi | Superata |
| `auto/d01–d13` | Colorsoft, senza LibriMela né SimpleUI | Tascabile autonomo: Home, Libreria, scheda, lettore, ritorno al 50%, Download | Superata |
| `compat/e01–e05` | Paperwhite 1236×1648, «Colori: bianco e nero», LibriMela 4.10.6 | Home, Libreria, scheda, Esplora, Download | Superata |
| `compat/n01–n02` | Colorsoft, notte | Scheda della serie, Download | Superata |
| `compat/l01–l03` | Colorsoft in orizzontale 1696×1272 | Home, Libreria di LibriMela, scheda di Tascabile | Scheda corretta; Libreria di LibriMela con «Pagina 1 di 2» sovrapposto (segnalazione 14, lato LibriMela) |
| `compat/s01–s03` | Colorsoft, SimpleUI 3.1.1 senza LibriMela | Home e Libreria di SimpleUI, scheda di Tascabile | Superata. «Issue 3» nella Home di SimpleUI veniva dal ComicInfo: corretto nella 0.26.0 per i download nuovi |
| `compat/o01–o03` | Colorsoft, LibriMela 4.1.2 (API 1.3) | Home, Esplora, scheda | Superata |
| `final27/t05–t07`, `t09–t11` | Colorsoft in orizzontale, LibriMela 4.10.6, 0.27.0 | «Trama e dettagli»: dettagli su 3 pagine; trama lunga di prova su 5 pagine | Superata: testo continuo, nessuna riga persa o tagliata |
| `final27/u01–u09` | LibriMela 4.10.8 già aggiornata, Tascabile 0.26.0 dalla release | OTA dall'app (Altro › Aggiornamenti) alla 0.27.0, riavvio, Libreria, impostazioni | Superata: SHA-256 verificato, dati identici prima e dopo (`evidenze/ota-upd27a-*`), nessuna `.old` |
| `final27/v01–v07` | Tascabile 0.26.0 e LibriMela 4.10.7 | OTA di Tascabile alla 0.27.0, poi LibriMela 4.10.8 dal suo aggiornamento | Superata: entrambe aggiornate, dati identici (`evidenze/ota-upd27b-*`) |
| `final27/w05–w07` | Gateway di prova, 0.27.0 | Download di 2 numeri: «capitolo 2 di 2» nella scheda Download | Superata |
| Registro dell'emulatore | 0.27.0 | `tascabile.koplugin.old` e `.update` creati a mano → all'avvio «rimossi i resti… 2»; solo `.old` → Tascabile non caricato, rinominato → di nuovo caricato | Superata |

Nota sulle prove `compat`: i profili sono copie di `p0`. La copia riscrive i percorsi, quindi le serie
locali chiedono «Ricontrolla» una volta. Dopo il controllo numeri e progressi tornano (`compat/e05`).
È un effetto della copia, non dell'uso normale. Vedi KNOWN_LIMITATIONS, «Serie locali legate al percorso».

## Revisione indipendente

Una revisione del diff `v0.22.1..HEAD` è stata fatta da un agente separato, che non aveva visto il
lavoro. Esito e correzioni sono in [FINAL_AUDIT.md](FINAL_AUDIT.md).

## Release e CI

| Release | Tag | CI | Pacchetto |
|---|---|---|---|
| 0.23.0 | v0.23.0 | Riuscita (run 47907799661) | ZIP + sha256, Latest al momento |
| 0.24.0 | v0.24.0 | Riuscita (run 47908876959) | ZIP + sha256 |
| 0.25.0 | v0.25.0 | Riuscita (run 47910439870) | ZIP + sha256 |
| 0.26.0 | v0.26.0 | Riuscita (run 47916773113) | ZIP + sha256 |
| 0.27.0 | v0.27.0 | Riuscita (run 47924295744) | ZIP + sha256, Latest |
