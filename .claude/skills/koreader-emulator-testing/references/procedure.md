# Procedure di prova

I comandi sono copiati dai documenti e dagli script dei repository: la fonte è indicata in ogni
sezione. Si lanciano dalla radice del repository.

## 1. LibriMela: controlli e test

Fonte: `CLAUDE.md` («Comandi»), `CONTRIBUTING.md` («Ambiente di sviluppo»), `.github/workflows/ci.yml`.

1. Prerequisiti: Python 3.12 (come la CI) e `lupa`:
   ```bash
   pip install lupa==2.8
   ```
2. Cartella di `lupa`, da passare agli script:
   ```bash
   LUPA=$(python -c "import lupa,os;print(os.path.dirname(os.path.dirname(lupa.__file__)))")
   ```
3. Test 3.x e 4.x:
   ```bash
   python -I tools/run_tests.py "$LUPA" src/koreader/plugins/librimela.koplugin                     # 3.x
   python -I tools/run_tests.py "$LUPA" src/koreader/plugins/librimela.koplugin test_standalone.lua # 4.x
   ```
   Punto di controllo: codice di uscita 0. L'ultima riga dei test 4.x è «N passati, 0 falliti».
   Un controllo fallito chiude il file con `error()`: lo script stampa `LUA ERROR:` ed esce con 1.
4. Sintassi e variabili globali:
   ```bash
   python -I tools/luacheck_syntax.py "$LUPA" src
   ```
   Punto di controllo: l'ultima riga è «N file, 0 errori (sintassi o globali)».
5. Analisi statica:
   ```bash
   luacheck src tools
   ```
   Punto di controllo: 0 avvisi. Se `luacheck` sia installato sul PC dell'utente è **da verificare**;
   in CI c'è (`apt-get install lua-check`).
6. Se tocchi `tools/colorsoft_sim/`: `python -I tools/run_tests.py "$LUPA"
   src/koreader/plugins/librimela.koplugin test_colorsoft_sim.lua` (anche in CI).
7. Confronta i numeri con la tabella «Test» di `docs/development/CHECKPOINT.md`. A fine incremento
   aggiorna quella tabella (`CLAUDE.md`, «Aggiornare `CHECKPOINT.md` dopo ogni incremento»).

Se fallisce il controllo dell'elenco dei metodi agganciati (`tools/koreader-hooks.txt`): vedi skill
`koreader-development`.

## 2. Tascabile: controlli e test

Fonte: `docs/TEST.md`, `CONTRIBUTING.md` («Controlli»), `.github/workflows/ci.yml`.

**Su Linux o in WSL** (fa fede, come la CI). Pacchetti Debian/Ubuntu: `luajit`, `lua-filesystem`,
`lua-check`. In WSL lavora su una copia `~/revX` fatta come in §2 bis, non su `/mnt/d`.

```text
luajit scripts/check_syntax.lua .                    # sintassi di tutti i file Lua
luacheck --no-color tascabile.koplugin tests scripts # regole in .luacheckrc
luajit tests/run.lua . /tmp/tascabile-tests          # test offline
```

Punti di controllo:
- `check_syntax.lua`: «N file Lua compilati, 0 con errori».
- `luacheck`: 0 avvisi.
- `tests/run.lua`: «N test superati, 0 falliti»; i fallimenti sono stampati dopo, ognuno con `---`.

Un solo file: `TASCABILE_TEST=test_sources luajit tests/run.lua` (dalla 0.38.1 vale per ogni file).

**Su Windows**, senza LuaJIT:

```text
python -m pip install lupa
python scripts/lua.py tests/run.lua
```

Se falliscono test di `test_storage` o `test_downloads`, rilanciali in WSL prima di concludere che
c'è un difetto. Da Git Bash verso WSL usa `MSYS_NO_PATHCONV=1`, altrimenti `/tmp/...` diventa un
percorso Windows (`AGENTS.md` §3).

## 2 bis. Copia in WSL per test ed emulatore

Fonte: nota di sessione `wsl/regola-git-fuori-da-wsl.md` (13/12/2026).

1. Da Windows, mai con `git` dentro WSL su `/mnt/c` o `/mnt/d`:
   ```text
   git -C D:\...\<repository> archive <tag o commit> | wsl -d Ubuntu-24.04 -- bash -c 'mkdir -p ~/revX && tar -x -C ~/revX'
   ```
   Punto di controllo: `~/revX` contiene il repository al commit scelto. Le modifiche non
   committate non ci sono.
2. Test, `luajit` ed emulatore girano su `~/revX`, dentro Linux.
3. A fine lavoro togli le `~/rev…` che hai creato.

I tempi misurati in WSL si confrontano solo con misure fatte dopo il 13/12/2026 (disco HDD).

## 3. Tascabile: emulatore isolato (`scripts/emu-iso.sh`)

Fonte: intestazione di `scripts/emu-iso.sh`. Si lancia dentro WSL (`Ubuntu-24.04`, `CLAUDE.md` di
LibriMela), dalla copia `~/revX` di §2 bis. Da Windows, con cartelle e display tuoi (passo 0):
`wsl -d Ubuntu-24.04 -- bash -c 'cd ~/revX && KODEV=~/emu-revX ISO=~/emu-revX/koreader
OUT=~/emu-revX/out DISP=:88 scripts/emu-iso.sh start colorsoft PROFILO'`; lo script attende 3 s
perché `setsid` si stacchi prima che `wsl` finisca. I nomi `~/emu-revX` e `:88` sono esempi.

0. Non toccare `~/koreader-dev/emu-iso` né i profili `ko_home_iso_*` già presenti. I valori
   predefiniti dello script puntano proprio lì (`ISO` = `$KODEV/emu-iso/koreader`, profili in
   `$KODEV`): per **ogni** comando dei passi seguenti, `setup` compreso, imposta `KODEV`, `ISO`,
   `OUT` e `DISP` tuoi, sempre gli stessi (variabili in `references/riferimenti.md`).
1. Controlla che esista la build dell'emulatore:
   `~/koreader/koreader-emulator-x86_64-linux-gnu-debug/koreader` (variabile `SRC_EMU`). Se manca,
   fermati e chiedi all'utente: i repository non documentano come compilarla.
2. Una volta sola per le tue cartelle: `scripts/emu-iso.sh setup` (con le variabili del passo 0).
   Punto di controllo: «copiato in …» con il tuo `ISO`, oppure «esiste già».
3. Se serve LibriMela accanto a Tascabile: `scripts/emu-iso.sh librimela REF` esegue
   `git -C "$LM_REPO" archive REF` dentro WSL (`LM_REPO` = `../LibriMela`). Usalo solo con
   `LM_REPO` su un clone Linux, mai sul clone in `/mnt/d`. Altrimenti estrai LibriMela come in
   §2 bis e copia `src/koreader/plugins/librimela.koplugin` in `$ISO/plugins/` e
   `src/koreader/fonts/` in `$ISO/fonts/`, come fa lo script. `none` lo toglie.
4. Avvio:
   ```text
   scripts/emu-iso.sh start colorsoft PROFILO
   scripts/emu-iso.sh start paperwhite PROFILO
   ```
   Senza `PROFILO` il nome è quello del dispositivo. Usa un profilo per dispositivo: colore, notte
   e lingua si scrivono solo nel profilo nuovo. Variabili: `PLUGINS_OFF`, `NIGHT=1`, `LANG_UI=en`,
   `NOSYNC=1`, `OFFLINE=1`, `FAKEGW=1`, `FAKEGW_SLOW=N` (vedi `references/riferimenti.md`).
   Punto di controllo: «avviato: … display `$DISP` (log …)». Se compare «display … già in uso»,
   l'emulatore che occupa quel display è di qualcun altro: scegli un altro `DISP=:NN` e lascialo
   girare.
5. Tocchi e tasti: `tap X Y`, `hold X Y`, `swipe X1 Y1 X2 Y2`, `key TASTO`, `type TESTO`.
   Screenshot: `shot NOME`, che scrive `$OUT/NOME.png`.
6. Registro: `scripts/emu-iso.sh errors`. Punto di controllo: «(nessun errore)». `log N` mostra le
   ultime N righe.
7. Chiusura: `scripts/emu-iso.sh stop`.

Procedure e insidie dell'emulatore (riposo con F2, rete che cade, orizzontale, riavvio dopo l'OTA,
profili copiati, riga «Licenza»): `docs/TEST.md` di Tascabile, «Prove nell'emulatore».

## 4. Tascabile: gateway di prova

Fonte: intestazioni di `scripts/emu-iso.sh` e `scripts/fake_gateway.py`.

1. `FAKEGW=1 scripts/emu-iso.sh start colorsoft PROFILO`. Lo script avvia
   `scripts/fake_gateway.py` con i dati in `$KODEV/fakegw` e compila `scripts/provagw.c`, che fa
   arrivare `gateway.prova.test` a 127.0.0.1 solo per questo KOReader. Servono `gcc` e `python3`
   in WSL; le immagini le disegna ImageMagick. Se siano installati è **da verificare**.
2. Nelle impostazioni di Tascabile nell'emulatore: indirizzo `https://gateway.prova.test:8443`,
   token nel file `$KODEV/fakegw/token`.
3. Per provare un guasto, crea in `$KODEV/fakegw` uno dei file di controllo: `delay`,
   `images_false`, `down503`, `broken` (significato nella tabella dei riferimenti).
4. Punto di controllo: `$KODEV/fakegw/requests.log` registra le richieste, senza il token.
   Nessuna richiesta esce verso la fonte vera o verso AniList.
5. AniList di prova: il token è in `$KODEV/fakegw/anilist_token`, da scrivere in `anilist.txt`.
   Il gateway di prova risponde a GraphQL al posto di `graphql.anilist.co`.

## 5. LibriMela: emulatore (`tools/emulatore.sh`)

Fonte: intestazione di `tools/emulatore.sh`, `CLAUDE.md`. Lancialo dalla copia `~/revX` (§2 bis).

1. Controlla che esista `~/koreader-dev/env.sh`: lo script lo legge alla riga `source`. Senza
   quel file e senza `$KODEV/link-plugins.sh` lo script non parte (`NEXT_TASKS.md`, punto 3).
   Se mancano, fermati e chiedi all'utente prima di ricrearli.
2. Avvio (resta in primo piano finché l'emulatore gira):
   ```text
   tools/emulatore.sh start               # Colorsoft 1272x1696, 300 dpi, display :78
   W=1236 H=1648 tools/emulatore.sh start # Paperwhite 5
   SEP=1 tools/emulatore.sh start         # istanza separata, display :79, in $KODEV/lm-inst
   COLORSOFT_SIM=1 tools/emulatore.sh start  # simulazione del pannello Colorsoft (tools/colorsoft_sim/)
   ```
   `KINDLE=1` usa una copia del Kindle importata prima con `tools/emulatore.sh kindle DIR`. Per
   le prove E-3 lavora su una copia nuova di quella copia, mai sulla copia di riferimento, con
   AniList in sola lettura; cancellala dopo.
3. Tocchi, tasti e screenshot: `tap`, `hold`, `swipe`, `drag` (selezione di testo), `key`, `type`,
   `shot NOME`. `shot NOME --colorsoft[=colori]` ripassa lo screenshot con il modello del pannello.
   Con `COLORSOFT_SIM=1` il registro conta waveform e lampi nelle righe «ColorsoftSim:».
4. Registro: `tools/emulatore.sh errors`. Punto di controllo: «(nessun errore)».
5. Chiusura: `tools/emulatore.sh stop`. Chiude solo il KOReader del proprio profilo (`KO_HOME`,
   dalla 4.10.30) e lo schermo del proprio display; con `SEP=1` il PID salvato. Attende fino a
   30 s l'uscita normale (SIGTERM) e rimette `history.lua` se è rimasto vuoto (D42, D72 in
   `DECISIONS.md`). Punto di controllo: la riga «statistiche: N → M righe; uscita pulita di
   KOReader: sì» (il conteggio legge `statistics.sqlite3` in sola lettura).
6. `tools/emulatore.sh reset` cancella il profilo di prova.

I plugin di prova `tools/audit/lmprobe.koplugin` e `tools/audit/lmcontent.koplugin` vanno solo
nell'istanza `lm-inst`, e si tolgono dopo l'uso (intestazione dei loro `main.lua`).

## 6. Registrare una prova sul Kindle

Fonte: `CHECKPOINT.md` dei due repository, «Prove sul Kindle»; `DECISIONS.md` D78 di LibriMela.

L'assistente non scrive mai sul Kindle: registra soltanto l'esito che l'utente comunica.

1. Riconosci il repository dal plugin che l'utente nomina. Una prova dell'integrazione va in tutti
   e due.
2. Aggiungi una riga alla tabella: versione (oppure «non indicata»), data `GG/MM/AAAA`, esito con
   le parole dell'utente.
3. Se è un problema: aggiungilo a `NEXT_TASKS.md`. Se l'hai riprodotto o corretto, scrivi nella riga
   dove (emulatore) e in quale versione, come la riga di «Esci da KOReader» in LibriMela.
4. Commit dei soli documenti: niente tag (vedi skill `koreader-release-engineering`).

Punto di controllo: la riga nuova è l'ultima della tabella e cita la versione o «non indicata».
