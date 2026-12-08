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
4. LibriMela: l'utente ha detto sì al tag? Tascabile: la regola «meno release» resta valida anche
   se `AGENTS.md` ti lascia l'autonomia.

Punto di controllo: sai dire in una frase quali correzioni porta la release e perché ora.

## 2. Release di LibriMela

1. Controlli e test, come nella CI: skill `koreader-emulator-testing`, procedura §1. Tutto verde.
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
   dell'artefatto della CI. Costruiscilo da un clone con fine riga LF (per esempio in WSL): una
   copia di lavoro Windows con `core.autocrlf=true` dà un altro SHA-256.
9. Tag `vX.Y.Z` sul commit e push del tag. `release.yml` parte solo per i tag `v*.*.*`.
10. Punto di controllo su GitHub: il job `build` è verde (controlli, test, tag uguale a `VERSION`
    di `build.py`, pacchetto, note). Anche il job `publish` è verde (`sha256sum -c` dei due file).
    La release ha quattro asset e non è prerelease. Elenco: `gh release list` (`CHECKPOINT.md`).
11. Aggiornamento dall'app e conservazione dei dati (E-3): §4. `CONTRIBUTING.md` la mette fra i
    controlli «prima di un tag», ma l'updater trova solo release pubblicate. La E-3 della 4.10.13
    è stata fatta dopo la pubblicazione (`CHECKPOINT.md`).
12. Aggiorna `CHECKPOINT.md`: «Ultima release», la riga E-3 nella tabella «Test». Poi chiedi
    all'utente di provare sul Kindle.

## 3. Release di Tascabile

1. Controlli e test, come nella CI: skill `koreader-emulator-testing`, procedura §2. Tutto verde
   su LuaJIT (WSL o CI).
2. Versione: `Context.VERSION` in `tascabile.koplugin/tascabile/core/context.lua`.
3. `CHANGELOG.md`: le voci di «## [Non rilasciato]» vanno in una sezione `## [X.Y.Z] — AAAA-MM-GG`,
   con le sottosezioni di Keep a Changelog (`### Aggiunto`, `### Migliorato`…). Lascia sopra
   «## [Non rilasciato]» vuota. Questa sezione diventa il testo della release. Se il titolo non
   corrisponde, il workflow pubblica come note **l'intero** CHANGELOG: controlla le parentesi
   quadre.
4. Pacchetto in locale, facoltativo:
   ```text
   python3 scripts/package.py
   ```
   Punto di controllo: `dist/tascabile-e-ink-vX.Y.Z.zip` e `.sha256`; lo script verifica da solo
   che lo ZIP si apra e contenga `main.lua`, `_meta.lua` e `LICENSE`. Su Windows l'hash può
   differire da quello della CI: fa fede quello pubblicato (`CONTRIBUTING.md`).
5. Commit su `main`, poi tag `vX.Y.Z` sullo stesso commit e push del tag.
6. Punto di controllo su GitHub: il job `check` è verde, compreso il controllo che il tag sia
   `v` + `Context.VERSION`. Il job `release` è verde, con `sha256sum -c`. La release non è bozza
   né prerelease e ha i due file `tascabile-e-ink-vX.Y.Z.zip` e `.zip.sha256`.
7. Aggiornamento nei due ordini con LibriMela: §4.
8. Aggiorna `CHECKPOINT.md` con una voce per la versione, che dica dove è stata provata. Poi chiedi
   all'utente di provare sul Kindle (cosa guardare: `KNOWN_LIMITATIONS.md`, K1).

## 4. Prova dell'aggiornamento nei due ordini

Fonte: `docs/TEST.md` di Tascabile («Prove nell'emulatore»), intestazione di `scripts/emu-iso.sh`,
`CONTRIBUTING.md` di LibriMela (E-3). Uso dell'emulatore e stato di WSL: skill
`koreader-emulator-testing`. La prova scarica la release vera da GitHub, quindi si fa dopo la
pubblicazione.

1. Prepara un profilo di base con dati di prova: serie con stati e letture, capitoli e CBZ di
   Tascabile (dal gateway di prova, `FAKEGW=1`), libri con avanzamento e statistiche per LibriMela.
2. Copia il profilo di base in due profili, uno per ordine. Copiare un profilo riscrive i percorsi:
   le serie locali chiedono «Ricontrolla» una volta e compaiono 4 file dei capitoli vuoti. È un
   effetto della copia (`docs/TEST.md`). Controlla `home_dir` nel profilo copiato.
3. Installa le release **precedenti** dei due plugin, con i pacchetti controllati con
   `sha256sum -c`. Per LibriMela esiste `scripts/emu-iso.sh librimela vPRECEDENTE`, che però prende
   il plugin dal tag del clone, non dallo ZIP della release. Come scaricare e copiare gli ZIP nella
   copia di KOReader dell'emulatore è **da verificare**.
4. Prima dell'aggiornamento, registra lo stato dei dati: serie, stati, letture, file dei capitoli,
   CBZ; per LibriMela gli MD5 di `settings/`, `history.lua`, `data/` e delle cartelle `.sdr`, più
   righe per tabella e somma delle durate di `statistics.sqlite3` (`CONTRIBUTING.md`, E-3).
5. Avvia senza copiare il plugin del repository:
   ```text
   NOSYNC=1 scripts/emu-iso.sh start colorsoft PROFILO
   ```
6. **Ordine A:** aggiorna prima LibriMela dal suo aggiornamento, poi Tascabile da Altro ›
   Aggiornamenti. **Ordine B**, nell'altro profilo: il contrario. Dopo «Riavvia», nell'emulatore
   KOReader si chiude senza riaprirsi: riavvialo con lo stesso comando del passo 5.
7. Confronta i dati con il passo 4: devono essere identici. In LibriMela cambiano solo l'ultimo
   avvio e lo stato del controllo degli aggiornamenti (`CHECKPOINT.md`, E-3).
8. Controlla le cartelle dei plugin: nessuna `tascabile.koplugin.old` né `.update`. La
   `librimela.koplugin.old` resta di proposito fino all'aggiornamento successivo.
9. Cancella i profili usati.
10. Registra l'esito: in `CHECKPOINT.md` di Tascabile la voce della versione, che dice «nei due
    ordini» e quali versioni. In LibriMela la riga E-3 della tabella «Test» e, se cambia
    l'integrazione, la riga di Tascabile in `docs/08-matrice-compatibilita.md`.

Punto di controllo: per ciascun ordine sai dire versioni di partenza e di arrivo, esito del
confronto dei dati e cartelle rimaste.

## 5. Se qualcosa va storto

| Caso | Cosa fare |
|---|---|
| Il job che costruisce fallisce (test, tag diverso dalla versione, note mancanti) | Niente è pubblicato. Correggi con un commit nuovo; per il tag già spinto chiedi all'utente (**da verificare**: nessun documento descrive il caso) |
| `sha256sum -c` fallisce nel job che pubblica | Niente è pubblicato: l'artefatto non corrisponde. Cerca la causa nel job di build; non saltare il controllo |
| Una release pubblicata ha un difetto | Versione nuova con la correzione. La release vecchia resta com'è |
| Un tag con «-» va reso «Latest» (LibriMela) | `gh release edit vX.Y.Z --prerelease=false --latest` (`CONTRIBUTING.md`) |
| L'aggiornamento dal Kindle non trova la release | Controlla che non sia bozza né prerelease, che sia l'ultima pubblicata e che abbia gli asset con i nomi attesi (`references/riferimenti.md`) |
| Tascabile non parte dopo un aggiornamento interrotto | Resta solo `tascabile.koplugin.old`: l'utente chiude KOReader e la rinomina in `tascabile.koplugin` (`KNOWN_LIMITATIONS.md`) |
