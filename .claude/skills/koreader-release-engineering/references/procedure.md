# Procedure di release

Fonti: `CONTRIBUTING.md` dei due repository («Rilasci», «Pubblicare una release»), i workflow in
`.github/workflows/`, `docs/TEST.md` di Tascabile. Si lavora su `main`, dalla radice del repository.

## 1. Decidere se pubblicare

Rispondi a tutte e quattro le domande prima di toccare un numero di versione.

1. La sezione «Non rilasciato» del `CHANGELOG.md` contiene modifiche che si vedono sul
   dispositivo? Se le modifiche toccano solo documenti, test o strumenti, **niente tag**: commit e
   push e basta.
2. Quelle voci raccolgono abbastanza da meritare una prova dell'utente sul Kindle, oppure
   correggono un problema che l'utente ha segnalato? Se no, lasciale accumulare (D77).
3. Serve solo un pacchetto da provare? Allora basta l'artefatto della CI del commit: `LibriMela`
   (`ci.yml`) o `tascabile-e-ink` (`ci.yml`). Nessun tag.
4. La CI di `main` è verde sul commit da pubblicare? Una release intermedia non chiede un sì
   all'utente per ogni tag, in tutti e due i plugin: la revisione arriva dopo, dalla sessione
   coordinatrice. La regola «meno release» resta valida anche con questa autonomia.

Punto di controllo: sai dire in una frase quali correzioni porta la release e perché ora.

## 2. Release di LibriMela

1. Controlli e test, come nella CI: skill `koreader-emulator-testing`, procedura §1. La CI esegue
   anche `tools/test_colorsoft_sim.lua` (simulazione Colorsoft, solo sviluppo). Tutto verde.
2. Versioni di KOReader supportate: aggiorna `tools/koreader-versions.txt` e il minimo nei documenti
   come chiede `CONTRIBUTING.md` (skill `koreader-development`).
3. Se è cambiato `librimela/updater.lua`: rifai con il `luajit` di KOReader i casi di regressione
   elencati in `CONTRIBUTING.md` (ZIP con link simbolico, tar rinominato `.zip`, tar «poliglotta»
   che inizia con `PK`, URL con userinfo, limite di dimensione durante il download, pulizia di una
   cartella con un link annidato). Gli script usati finora non sono nel repository: scrivili in una
   cartella temporanea, fuori dal repository.
4. Versione `X.Y.Z` negli stessi tre punti: `version` in `_meta.lua`, `local VERSION` in `main.lua`,
   `VERSION` in `tools/build.py`.
5. `CHANGELOG.md`: le voci di «## Non rilasciato» diventano una sezione `## X.Y.Z — GG/MM/AAAA`.
   La prima riga sotto il titolo riassume la release: il Kindle mostra le prime righe prima di
   aggiornare. Controllo:
   ```bash
   python -I tools/release_notes.py X.Y.Z
   ```
   Punto di controllo: stampa la sezione, non «Nessuna sezione '## X.Y.Z' in CHANGELOG.md».
6. Pacchetto:
   ```bash
   python -I tools/build.py
   ```
   Punto di controllo: righe «ZIP: … sha256 …» e «UPDATE: … sha256 …», nessun «Versione diversa in
   …». In `dist/` ci sono quattro file: i due ZIP e i due `.sha256`.
7. Commit su `main` e push. La CI (`ci.yml`) deve passare.
8. Build riproducibile (`CONTRIBUTING.md`): lo ZIP costruito in locale ha lo stesso SHA-256
   dell'artefatto della CI. Costruiscilo con fine riga LF in WSL, da una copia fatta con
   `git archive` da Windows (mai `git` dentro WSL su `/mnt/d`):
   ```text
   git -C D:\...\LibriMela archive <commit> | wsl -d Ubuntu-24.04 -- bash -c 'mkdir -p ~/revX && tar -x -C ~/revX'
   ```
   Nella copia manca `.git`: `build.py` copia tutti i file con un avviso e, senza
   `SOURCE_DATE_EPOCH`, usa la data fissa 1980-01-01. Passa quindi la data del commit, letta da
   Windows con `git -C D:\...\LibriMela log -1 --format=%ct <commit>`:
   `SOURCE_DATE_EPOCH=<data> python3 -I tools/build.py`. Una copia di lavoro Windows con
   `core.autocrlf=true` dà un altro SHA-256.
9. Tag `vX.Y.Z` sul commit e push del tag. `release.yml` parte solo per i tag `v*.*.*`.
10. Punto di controllo su GitHub: il job `build` è verde (controlli, test, tag uguale a `VERSION`
    di `build.py`, pacchetto, note). Anche il job `publish` è verde (`sha256sum -c` dei due file).
    La release ha quattro asset e non è prerelease. Elenco: `gh release list` (`CHECKPOINT.md`).
11. Aggiornamento dall'app e conservazione dei dati (E-3): §4. `CONTRIBUTING.md` la mette fra i
    controlli «prima di un tag», ma l'updater trova solo release pubblicate: in pratica si fa dopo
    la pubblicazione (`CHECKPOINT.md`, sezioni delle versioni).
12. Aggiorna `CHECKPOINT.md`: una sezione per la versione (test, CI, tag, SHA-256 della build in
    WSL, E-3). Poi chiedi all'utente di provare sul Kindle.

## 3. Release di Tascabile

1. Controlli e test, come nella CI: skill `koreader-emulator-testing`, procedura §2. Tutto verde
   su LuaJIT (WSL o CI).
2. Versione: `Context.VERSION` in `tascabile.koplugin/tascabile/core/context.lua`.
3. `CHANGELOG.md`: le voci di «## [Non rilasciato]» vanno in una sezione `## [X.Y.Z] — AAAA-MM-GG`,
   con le sottosezioni di Keep a Changelog (`### Aggiunto`, `### Migliorato`…). Lascia sopra
   «## [Non rilasciato]» vuota. Questa sezione diventa il testo della release. Se il titolo non
   corrisponde, il workflow pubblica come note **l'intero** CHANGELOG: controlla le parentesi
   quadre (il passo 5 lo controlla).
4. Aggiorna anche lo «Stato» del README (`> **Stato: vX.Y.Z**`), il numero dei test in
   `docs/TEST.md` e la voce della versione in `docs/development/CHECKPOINT.md`.
   Pacchetto in locale, facoltativo:
   ```text
   python3 scripts/package.py
   ```
   Punto di controllo: `dist/tascabile-e-ink-vX.Y.Z.zip` e `.sha256`; lo script verifica da solo
   che lo ZIP si apra e contenga `main.lua`, `_meta.lua` e `LICENSE`. Su Windows l'hash può
   differire da quello della CI: fa fede quello pubblicato (`CONTRIBUTING.md`).
5. Commit «Tascabile X.Y.Z» su `main` con `context.lua`, `CHANGELOG.md`, `README.md`,
   `docs/TEST.md` e `CHECKPOINT.md`, poi push. Prima del tag, da Git Bash su Windows (lo script
   usa `git`, quindi non in WSL):
   ```text
   scripts/check_release.sh X.Y.Z
   ```
   Punto di controllo: «OK: vX.Y.Z pronta per il tag». Con «FERMO: …» correggi e rilancia.
   Solo dopo «OK»: tag `vX.Y.Z` sullo stesso commit e push del tag.
6. Punto di controllo su GitHub: il job `check` è verde, compreso il controllo che il tag sia
   `v` + `Context.VERSION`. Il job `release` è verde, con `sha256sum -c`. La release non è bozza
   né prerelease e ha i due file `tascabile-e-ink-vX.Y.Z.zip` e `.zip.sha256`.
7. Prova E-3 sulla copia del Kindle: §4. La regola di `AGENTS.md` §2 chiede anche i due ordini
   con LibriMela (§4); dalla 0.37.1 `CHECKPOINT.md` registra solo la E-3.
8. Registra l'esito in `CHECKPOINT.md` con un commit a parte («CHECKPOINT: prova E-3 della
   X.Y.Z»), che dica dove è stata provata. Poi chiedi all'utente di provare sul Kindle (cosa
   guardare: `KNOWN_LIMITATIONS.md`, K1).

## 4. Prova dell'aggiornamento (E-3 e due ordini)

Fonte: `CONTRIBUTING.md` di LibriMela (E-3), `docs/TEST.md` di Tascabile («Prove
nell'emulatore»), le voci delle versioni in `CHECKPOINT.md` dei due repository. Uso dell'emulatore,
della copia del Kindle e stato di WSL: skill `koreader-emulator-testing`. La prova scarica la
release vera da GitHub, quindi si fa dopo la pubblicazione.

Regole fisse:
- Solo in WSL, su copie: mai dentro i repository, mai sul Kindle.
- `git` solo da Windows. Una copia di un tag: `git -C D:\... archive <tag> | wsl -d Ubuntu-24.04 --
  bash -c 'mkdir -p ~/revX && tar -x -C ~/revX'`.
- Non toccare `~/koreader-dev/emu-iso` né i profili `ko_home_iso_*`, cioè le cartelle predefinite
  di `scripts/emu-iso.sh`.
- `statistics.sqlite3` si legge e si confronta, mai si scrive. Nella copia del Kindle AniList resta
  in sola lettura e le sincronizzazioni restano spente.

### E-3 sulla copia del Kindle (a ogni release)

1. Fai una tua copia della copia del Kindle e riscrivine i percorsi (istruzioni nelle note della
   sessione, `copia-kindle/LEGGIMI.md`; mai nei repository). Parte dalle versioni installate sul
   Kindle.
2. Prima dell'aggiornamento registra lo stato dei dati: per Tascabile serie, stati, letture, file
   dei capitoli, CBZ, chiavi di `settings.lua`; per LibriMela gli MD5 di `settings/`,
   `history.lua`, `data/` e delle cartelle `.sdr`, più righe per tabella e somma delle durate di
   `statistics.sqlite3` (`CONTRIBUTING.md`, E-3).
3. Aggiorna dal menu (Altro › Aggiornamenti, oppure LibriMela › Avanzate › Aggiornamenti).
   Punto di controllo: SHA-256 verificato, riavvio (nell'emulatore codice di uscita 85), nessun
   ERROR nel log.
4. Apri le schermate toccate dalla release, poi esci dal menu (Exit), non con `stop`: un SIGTERM
   chiude KOReader prima che salvi.
5. Confronta i dati con il passo 2: devono essere identici; le righe di `statistics.sqlite3`
   restano le stesse. Cancella la copia.

LibriMela fa la stessa E-3 anche su un'istanza di prova con libri sintetici (`CHECKPOINT.md`).

### Due ordini con LibriMela (`AGENTS.md` §2 di Tascabile)

1. Prepara un profilo di base con dati di prova: serie con stati e letture, capitoli e CBZ di
   Tascabile (dal gateway di prova, `FAKEGW=1`), libri con avanzamento per LibriMela. Copialo in
   due profili, uno per ordine. Copiare un profilo riscrive i percorsi: le serie locali chiedono
   «Ricontrolla» una volta e compaiono 4 file dei capitoli vuoti (`docs/TEST.md`). Controlla
   `home_dir` nel profilo copiato.
2. Con `scripts/emu-iso.sh` passa `KODEV`, `ISO`, `OUT` e `DISP` tuoi a ogni comando, per non
   toccare le cartelle predefinite (skill `koreader-emulator-testing`, procedure §3). Non usare `emu-iso.sh librimela REF` con il clone su `/mnt/d`: lancia `git`
   dentro WSL. Installa le release **precedenti** dei due plugin dagli ZIP controllati con
   `sha256sum -c`.
3. Registra i dati come nel passo 2 della E-3, poi avvia senza copiare il plugin del repository
   (`NOSYNC=1 … start colorsoft PROFILO`).
4. **Ordine A:** aggiorna prima LibriMela, poi Tascabile. **Ordine B**, nell'altro profilo: il
   contrario. Dopo «Riavvia» l'emulatore non riapre KOReader: riavvialo con lo stesso comando.
5. Confronta i dati: identici. In LibriMela cambiano solo l'ultimo avvio e lo stato del controllo
   degli aggiornamenti. Nessuna `tascabile.koplugin.old` né `.update`; la `librimela.koplugin.old`
   resta di proposito fino all'aggiornamento successivo. Cancella i profili.

### Registrare l'esito

In `CHECKPOINT.md` di Tascabile la voce della versione (versioni di partenza e arrivo, «E-3» o «nei
due ordini»). In LibriMela la sezione della versione e, se cambia l'integrazione, la riga di
Tascabile in `docs/08-matrice-compatibilita.md`.

Punto di controllo: per ogni prova sai dire versioni di partenza e di arrivo, esito del confronto
dei dati e cartelle rimaste.

## 5. Se qualcosa va storto

| Caso | Cosa fare |
|---|---|
| Il job che costruisce fallisce (test, tag diverso dalla versione, note mancanti) | Niente è pubblicato. Il tag già spinto resta com'è, senza release: correggi con un commit nuovo e pubblica la versione successiva (come `v0.37.4` → 0.37.5 in Tascabile) |
| `check_release.sh` dice «FERMO: …» (Tascabile) | Nessun tag. Fai il push mancante, oppure correggi senza riscrivere un commit già spinto; poi rilancia lo script |
| `sha256sum -c` fallisce nel job che pubblica | Niente è pubblicato: l'artefatto non corrisponde. Cerca la causa nel job di build; non saltare il controllo |
| Una release pubblicata ha un difetto | Versione nuova con la correzione. La release vecchia resta com'è |
| Un tag con «-» va reso «Latest» (LibriMela) | `gh release edit vX.Y.Z --prerelease=false --latest` (`CONTRIBUTING.md`) |
| L'aggiornamento dal Kindle non trova la release | Controlla che non sia bozza né prerelease, che sia l'ultima pubblicata e che abbia gli asset con i nomi attesi (`references/riferimenti.md`) |
| Tascabile non parte dopo un aggiornamento interrotto | Resta solo `tascabile.koplugin.old`: l'utente chiude KOReader e la rinomina in `tascabile.koplugin` (`KNOWN_LIMITATIONS.md`) |
