# Contribuire a Tascabile E-Ink

Prima di cambiare qualcosa leggi [`AGENTS.md`](AGENTS.md) (regole del proprietario),
[`docs/ARCHITETTURA.md`](docs/ARCHITETTURA.md) e, per l'interfaccia,
[`docs/DESIGN.md`](docs/DESIGN.md). Per i problemi di sicurezza vedi
[`SECURITY.md`](SECURITY.md).

## Regole

- Si lavora su `main`, con commit piccoli. Niente force push, niente riscrittura della
  storia, niente rami, tag o release cancellati.
- Nessuna nuova fonte senza l'autorizzazione del proprietario (`AGENTS.md`, §2).
- Niente dati personali, token, indirizzi del Network Gateway o contenuti reali nei test,
  nelle fixture, negli screenshot, nei log, negli issue e nelle PR.
- I test usano solo file locali: le fixture in `fixtures/<fonte>/` (pagine pubbliche delle
  fonti, mai tavole dei capitoli), una rete finta e la UI simulata (`tests/stubs/`). Nessun
  test fa richieste a Internet.
- Le prove nell'emulatore con download veri usano il Network Gateway di prova
  (`FAKEGW=1 scripts/emu-iso.sh …`, `scripts/fake_gateway.py`, serie generate). Mai il gateway
  vero dell'utente, mai contenuti reali.
- Negli screenshot niente pagine di manga o comics e niente percorsi del computer.
- Indirizzo e token del Network Gateway non entrano mai nel repository: vivono solo nelle
  impostazioni del plugin sul dispositivo. L'unico modello versionato è
  [`docs/gateway.txt.esempio`](docs/gateway.txt.esempio), con valori finti.
- Non dichiarare provato ciò che non lo è: distinguere test automatici, emulatore e Kindle
  vero (`docs/TEST.md`).

## Controlli

Gli stessi comandi della CI (`.github/workflows/ci.yml`, LuaJIT come KOReader):

```text
luajit scripts/check_syntax.lua .                    # sintassi di tutti i file Lua
luacheck --no-color tascabile.koplugin tests scripts # regole in .luacheckrc
luajit tests/run.lua . /tmp/tascabile-tests          # test offline
python3 scripts/package.py                           # ZIP installabile in dist/
```

- Un solo file di test: `TASCABILE_TEST=test_sources luajit tests/run.lua`.
- Luacheck deve dare **0 avvisi**: un avviso fa fallire la CI. Su Debian/Ubuntu i pacchetti
  sono `luajit`, `lua-filesystem` e `lua-check`.
- Su Windows: `python -m pip install lupa`, poi `python scripts/lua.py tests/run.lua`. Con lupa
  alcuni test legati ai percorsi e alle rinomine di Windows falliscono: fanno
  fede LuaJIT su Linux o WSL e la CI. In WSL da Git Bash usare `MSYS_NO_PATHCONV=1`.
- Misure del modello (non è un test): `luajit tests/bench.lua`.
- Per l'interfaccia: aggiungere il caso a `tests/test_ui_smoke.lua` e provare nell'emulatore
  (`scripts/emu-iso.sh`, istruzioni nell'intestazione, con `KODEV`, `ISO`, `OUT` e `DISP` propri)
  dentro LibriMela (stile Mela), su Colorsoft e Paperwhite.

## Pubblicare una release

1. Aggiornare `Context.VERSION` in `tascabile.koplugin/tascabile/core/context.lua`.
2. In `CHANGELOG.md` spostare le voci di «Non rilasciato» in una sezione
   `## [X.Y.Z] — AAAA-MM-GG`. Questa sezione diventa il testo della release.
3. Commit «Tascabile X.Y.Z» su `main` e push. Prima del tag: `scripts/check_release.sh X.Y.Z`.
   Si ferma se l'albero di lavoro non è pulito, se il commit di versione non contiene
   `context.lua`, `CHANGELOG.md`, `README.md`, `docs/TEST.md` e `CHECKPOINT.md`, se VERSION,
   CHANGELOG o lo «Stato» del README non dicono X.Y.Z, se il commit non è ancora sul remoto o
   se il tag esiste già, in locale o sul remoto (`git ls-remote --tags`). Solo con «OK»: tag
   `vX.Y.Z` sullo stesso commit e push del tag.
4. Il workflow «CI e release» esegue il job `check` (sintassi, luacheck, test, pacchetto, e per
   un tag il controllo che sia uguale a `v` + `Context.VERSION`), con un token in sola lettura.
   Solo se riesce, il job `release`, che non esegue codice del progetto, scarica lo ZIP costruito
   da `check`, lo verifica con `sha256sum -c` e pubblica la release con
   `tascabile-e-ink-vX.Y.Z.zip` e `.zip.sha256`.
5. Un tag con «-» (per esempio `v0.12.0-alpha.4`) diventa una prerelease: l'aggiornamento dal
   Kindle non la propone.
   Lo ZIP costruito su Windows ha un hash diverso da quello della CI (Linux): fa fede quello
   pubblicato con la release.
6. Dopo la pubblicazione: controllare che la release non sia bozza né prerelease e abbia i due
   file, poi fare la prova E-3 (aggiornamento dal menu su una copia del profilo del Kindle,
   procedura in [`docs/TEST.md`](docs/TEST.md)). L'installazione
   sul Kindle la fa solo l'utente; l'esito che comunica va nella tabella «Prove sul Kindle» di
   [`docs/development/CHECKPOINT.md`](docs/development/CHECKPOINT.md).

## Licenza

Il progetto è distribuito con licenza AGPL-3.0-or-later ([`LICENSE`](LICENSE)). Un contributo
viene distribuito con la stessa licenza.
