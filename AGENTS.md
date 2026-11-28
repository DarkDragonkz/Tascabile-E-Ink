# Tascabile E-Ink — istruzioni per gli assistenti AI

> Leggere prima di modificare il progetto. Aggiornato al **28/11/2026** (v0.1.0).
> Il codice e lo stato Git restano la fonte di verità: se divergono da questo file,
> mostrare l'evidenza e correggere il file.

## 1. Identità

- **Cosa:** plugin KOReader (`tascabile.koplugin`) per cercare, organizzare, scaricare
  e leggere manga e comics. Interfaccia in italiano.
- **Dispositivo principale:** Kindle Colorsoft (2025) con jailbreak, KOReader
  `kindlehf` (riferimento v2026.07.1), schermo Kaleido 1264×1680.
- **Proprietario:** DarkDragonkz. Progetto **separato** da
  [Tascabile per Paperback](https://github.com/DarkDragonkz/Tascabile): non modificare
  quel repository da qui.
- **Licenza:** AGPL-3.0-or-later.

## 2. Regole del proprietario (vincolanti)

- Nessun repository remoto creato o pubblicato senza autorizzazione esplicita.
- Nessuna nuova fonte senza autorizzazione. Fonti approvate: **MangaWorld**,
  **Read Comics Online**, **WeebCentral** (aggiunta su richiesta il 28/11/2026).
- Non aggirare DRM, paywall, CAPTCHA, verifiche Cloudflare o altri controlli.
  Se una fonte non è accessibile dal Kindle, dirlo in modo esplicito (vedi RCO).
- Non dichiarare funzionante ciò che non è stato verificato; distinguere sempre test
  reali, simulati e su dispositivo (`docs/TEST.md`).
- Nessuna dipendenza non disponibile su KOReader/Kindle; niente Node, Python o binari
  sul dispositivo. Rust/C/WASM solo con necessità dimostrata.
- Nessuna misura di prestazioni o autonomia senza test sul dispositivo.
- Niente segnaposto al posto delle implementazioni; milestone piccole e verificabili.

## 3. Stato al 28/11/2026

- 68 test automatici superati (vedi `docs/TEST.md`), 54 file Lua compilati, ZIP
  `dist/tascabile-e-ink-v0.1.0.zip` verificato. **Mai provato sul Kindle reale.**
- MangaWorld: dominio `www.mangaworld.me`; HTML server-side (il JSON `$MC` di Paperback
  non esiste più). WeebCentral: raggiungibile, ID ULID. Read Comics Online:
  `403 cf-mitigated: challenge` su ogni pagina HTML per client non browser.
- CI scritta, non ancora eseguita (repository solo locale).

## 4. Architettura (dettagli in `docs/ARCHITETTURA.md`)

- `main.lua` aggiunge la cartella del plugin a `package.path` **in modo permanente**
  (il PluginLoader la toglie dopo il caricamento). Tutti i moduli: `tascabile/...`.
- Rete solo in sottoprocessi (`tascabile/network/async`); **solo il processo principale
  modifica libreria e UI**.
- Tutte le richieste passano da `tascabile/network/http` (https, host consentiti,
  limiti, Cloudflare, retry). Mai `verify = "none"`.
- Lettura sempre con il lettore nativo (CBZ), via `tascabile/reader/bridge`.
- Persistenza con `tascabile/storage/store` (atomica, backup, migrazioni). Per cambiare
  lo schema: aumentare `schema` e aggiungere una migrazione, mai riscrivere i dati
  esistenti senza migrazione. Preservare gli ID (`fonte:id`).
- Parser = funzioni pure `Fonte.parse_*` testate su fixture reali.

## 5. Come lavorare

1. Leggere questo file, `README.md`, `docs/ARCHITETTURA.md` e i moduli coinvolti.
2. Per una fonte: catturare pagine reali in `fixtures/<fonte>/<nome>-AAAA-MM.html`
   (client HTTP semplice, mai bypass), scrivere/aggiornare il parser e i test.
3. Per la UI: rispettare `docs/DESIGN.md` (paginazione, niente animazioni, testo in
   grigi, aree di tocco ampie); aggiungere il caso a `tests/test_ui_smoke.lua` e
   verificare che la schermata entri nell'altezza (`assert_fits`).
4. Verificare: `luajit scripts/check_syntax.lua .` e `luajit tests/run.lua`
   (su Windows `python scripts/lua.py …`, con `pip install lupa`).
5. Pacchetto: `python scripts/package.py`. Versione in
   `tascabile/core/context.lua` (`Context.VERSION`) + `CHANGELOG.md`; il tag `vX.Y.Z`
   deve coincidere (la CI lo controlla).
6. Consegna: file cambiati, test eseguiti, cosa resta da provare sul Kindle.

## 6. Prossimi passi suggeriti (non approvati)

1. **Fase 8 — prova sul Kindle Colorsoft** con screenshot e `crash.log`; correggere
   layout, font, refresh e tempi.
2. Mockup visivi delle schermate per validare il design prima delle rifiniture.
3. Rifinitura della resa a colori sul Kaleido (palette, saturazione dell'accento).
4. Integrazioni AniList/MyAnimeList (fase successiva, non bloccante).
