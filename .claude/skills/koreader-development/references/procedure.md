# Procedure: koreader-development

I comandi sono copiati dai documenti e dagli script dei repository, che sono indicati accanto.
`$LUPA` è la cartella di `lupa`, come in `CLAUDE.md` di LibriMela.

## A. Cercare un'API nei sorgenti di KOReader

1. **Cerca nel sorgente locale.** È KOReader v2026.07.2, in
   `%USERPROFILE%\.koreader-luals\api\v2026.07.2\` (`frontend/`, `plugins/`, `base/ffi/`).
   Cerca la definizione `function NomeClasse:metodo(` oppure `metodo = function`.
   - Fatto quando: hai il percorso relativo all'albero di KOReader e il nome del simbolo, per
     esempio `frontend/ui/uimanager.lua`, `UIManager:show`.
2. **Se il modulo non lo definisce, risali al genitore.** Cerca `local Genitore =
   require("…")` e `Genitore:extend`, poi ripeti il passo 1 sul genitore. È la stessa regola di
   `has_method` in `tools/check_koreader_hooks.py` di LibriMela.
   - Fatto quando: hai trovato la definizione, oppure sei arrivato a `Widget` senza trovarla.
3. **Controlla le altre versioni supportate** (elenco: `tools/koreader-versions.txt` di
   LibriMela).
   - In WSL, nel clone `~/koreader` da cui vengono i sorgenti locali (README di
     `.koreader-luals`), leggi lo stesso file al tag voluto con `git show`. È una cartella
     Linux, quindi lì `git` in WSL va bene.
   - In alternativa, usa il clone parziale del job `koreader-hooks` (`.github/workflows/ci.yml`
     di LibriMela). Scarica il sorgente da GitHub:

     ```bash
     git clone -q --depth 1 --branch "$tag" --filter=blob:none --sparse \
       https://github.com/koreader/koreader.git "$dir"
     git -C "$dir" sparse-checkout set frontend plugins
     ```
   - Fatto quando: per ogni tag sai se il simbolo c'è e se la firma è uguale.
4. **Per definizioni e riferimenti**, usa la prova LSP (README di `.koreader-luals`, in
   PowerShell). `query.json` è descritto nel README.

   ```powershell
   node "$HOME\.koreader-luals\lsp-probe.js" "D:\Documents\GitHub\Tascabile-E-Ink" query.json
   ```
5. **Se manca in una versione supportata**, non usarlo. Oppure usalo dietro un controllo di
   esistenza, con il comportamento nativo come ripiego. Nel resoconto scrivi «da verificare»
   per quello che non hai trovato.

## B. Aggiungere o cambiare un hook di classe (LibriMela)

1. **Leggi le regole del bersaglio.** In `docs/development/ARCHITECTURE.md` (sezione «Hook») e
   in `NATIVE_MENUS.md` (riga della schermata, «Regole per ogni adattamento») c'è chi aggancia
   già quella classe. In `KNOWN_LIMITATIONS.md` §1 ci sono le parti lasciate native di
   proposito: si riaprono solo su richiesta dell'utente.
2. **Verifica il metodo in tutte le versioni supportate** (procedura A). Se è privato (`_…`),
   dillo nel resoconto.
3. **Scrivi l'hook nel modulo giusto, con lo schema di `librimela/dialogs.lua`:**
   - `install()` esce subito se già installato (`if DL._hooks then return true end`);
   - chiama `installAll` in `pcall`; se fallisce, `uninstall()` e `false`;
   - ogni metodo passa da `H.hook` di `librimela/hooks.lua`;
   - il codice di LibriMela gira dopo l'originale, in `pcall`, solo se l'interruttore è acceso;
   - `uninstall()` chiama `H.unhook` e azzera la tabella; `installed()` dice lo stato.
   - Fatto quando: un errore nel tuo codice lascia il widget nativo, e una seconda
     installazione non cambia niente.
4. **Se il modulo è nuovo**, collegalo in tre punti:
   - all'elenco di `LibriMela:installClassHooks` (`main.lua`), così si installa solo nel modo
     autonomo;
   - a `LibriMela.HOOK_MODULES`, così lo stato compare nella Diagnostica;
   - all'elenco `mods` del blocco «Metodi di KOReader agganciati» in `tools/test_librimela.lua`.
     Senza questo, i suoi metodi non entrano in `tools/koreader-hooks.txt` e la CI non li
     controlla.
5. **Rigenera l'elenco dei metodi agganciati.** È la suite 3.x di `CLAUDE.md` con la variabile
   `LM_WRITE_HOOKS=1`, letta da `tools/test_librimela.lua`. Questa combinazione non è scritta
   per intero nei documenti: da verificare la prima volta che la usi.

   ```bash
   LM_WRITE_HOOKS=1 python -I tools/run_tests.py "$LUPA" src/koreader/plugins/librimela.koplugin
   ```
   - Fatto quando: l'output dice `written: tools/koreader-hooks.txt (N methods)`, e la suite
     rilanciata senza la variabile passa il controllo «hook list: tools/koreader-hooks.txt
     matches the hook modules».
6. **Controlla l'elenco su un sorgente di KOReader** (docstring di
   `tools/check_koreader_hooks.py`):

   ```bash
   python -I tools/check_koreader_hooks.py <koreader source dir> [hooks file]
   ```
   - Fatto quando: stampa `N/N hooked methods found` per ogni tag di
     `tools/koreader-versions.txt`. L'elenco ha 44 metodi (14/12/2026); con i sorgenti locali
     v2026.07.2 l'08/12/2026 dava `44/44`.
7. **Prove e documenti.** Aggiorna la riga della matrice in `NATIVE_MENUS.md` e l'elenco in
   `ARCHITECTURE.md`. Per test ed emulatore vedi skill `koreader-emulator-testing`.

## C. Hook su un'istanza (tutti e due i plugin)

1. Avvolgi il metodo dell'istanza solo se esiste (`type(obj.metodo) == "function"`). Segna
   l'istanza per non avvolgerla due volte: Tascabile usa `rawget(status, "_tascabile_end")`
   in `Tascabile:install_chapter_end`.
2. Nel wrapper, la parte tua sta in `pcall`. Se fallisce o non gestisce il caso, chiama
   l'originale.
3. Fatto quando: il metodo è verificato nel sorgente (procedura A) e scritto nel resoconto. Non
   c'è un controllo in CI per gli hook su istanza.

## D. Una nuova versione stabile di KOReader

1. **LibriMela** (`CONTRIBUTING.md`, «Prima di un tag»):
   - aggiungi il tag a `tools/koreader-versions.txt` e togli quelli oltre i 12 mesi;
   - aggiorna il minimo in `main.lua`, `README.md`, `docs/06-installazione.md` e
     `docs/08-matrice-compatibilita.md`.
   - Fatto quando: il job `koreader-hooks` della CI passa su tutti i tag dell'elenco.
2. **Tascabile:** non ha elenco né job. Il lavoro aperto è `NEXT_TASKS.md` §5: scrivere la
   regola dei 12 mesi dove oggi c'è solo v2026.07.1 (`README.md`) e valutare un job di CI.
   Proponilo, ma non farlo senza che l'utente lo chieda.
3. **Sorgenti locali e Lua Language Server:** segui «Aggiornare la versione di KOReader» nel
   README di `.koreader-luals`, poi aggiorna i percorsi in `koreader.luarc.json`.

## E. luacheck e Lua Language Server

1. **Sintassi e globali, poi luacheck.** I comandi, uguali a quelli della CI, e i punti di
   controllo: vedi skill `koreader-emulator-testing` (procedure §1 e §2).
   - Fatto quando: 0 errori e 0 avvisi. Correggi il codice. Tocca `.luacheckrc` solo per un
     caso voluto, con il commento del perché, come le eccezioni già presenti.
2. **Diagnostica del Lua Language Server** (README di `.koreader-luals`, PowerShell). Il
   risultato va fuori dal repository:

   ```powershell
   lua-language-server --check="D:\Documents\GitHub\LibriMela" --configpath="$HOME\.koreader-luals\koreader.luarc.json" --checklevel=Warning --logpath="$env:TEMP\luals" --check_out_path="$env:TEMP\luals\check.json"
   ```
   - Fatto quando: non ci sono avvisi `lowercase-global` nuovi. Per vedere anche gli avvisi sui
     tipi usa `--checklevel=Information`.

## F. Riprendere il lavoro e chiudere un incremento

1. **Ripresa.** LibriMela (`CLAUDE.md`, «Ripresa del lavoro»): leggi
   `docs/development/CHECKPOINT.md` e `NEXT_TASKS.md`, poi `git log -5`. Tascabile (`AGENTS.md`
   §4, «Come lavorare»): leggi `AGENTS.md`, `docs/ARCHITETTURA.md` e i moduli coinvolti; lo stato
   è in `docs/development/CHECKPOINT.md`.
2. **Controlli.** Fai la procedura E. Per i test vedi skill `koreader-emulator-testing`.
3. **`CHECKPOINT.md`.** Aggiorna lo stato.
4. **`NEXT_TASKS.md`.** Togli ciò che è fatto e aggiungi ciò che è stato deciso e non fatto.
5. **Decisione nuova dell'utente.** In LibriMela aggiungi una riga con il numero D seguente in
   `DECISIONS.md`. In Tascabile scrivila in «Decisioni di design» di `CHECKPOINT.md`, oppure
   come ADR in `docs/ARCHITETTURA.md` se riguarda l'architettura.
6. **Commit piccolo e push su `main`,** senza chiedere e senza force push. `git` da Windows
   (`git -C D:\Documents\GitHub\<repository> …`), mai in WSL su `/mnt/d`.
   - Fatto quando: `git status` è pulito e il push è riuscito. Il resoconto dice i file
     cambiati, i controlli eseguiti e cosa resta da guardare sul Kindle.

## G. Copiare un commit in WSL per test ed emulatore

Regola completa nelle note della sessione «Sistemare il WSL» (`wsl/regola-git-fuori-da-wsl.md`).

1. **Copia da Windows** (PowerShell 7.4 o successivo, oppure Git Bash: Windows PowerShell 5.1
   altera i byte nella pipe fra due programmi e il `tar` arriva rovinato), con il tag o il
   commit voluto:

   ```powershell
   git -C D:\Documents\GitHub\Tascabile-E-Ink archive v0.40.4 | wsl -d Ubuntu-24.04 -- bash -c 'mkdir -p ~/revX && tar -x -C ~/revX'
   ```
2. **Lavora in WSL su `~/revX`**: luajit, test, emulatore. Niente `git` su `/mnt/c` o `/mnt/d`.
3. **Pulisci.** Le cartelle `~/rev…` le toglie la sessione che le ha create, quando non servono
   più. Non toccare `~/koreader-dev/emu-iso` né i profili `ko_home_iso_*`.
   - Fatto quando: la copia ha i file del commit voluto e nessun comando `git` è partito in WSL
     su un disco di Windows.
