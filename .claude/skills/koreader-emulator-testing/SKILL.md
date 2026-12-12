---
name: koreader-emulator-testing
description: Prove di LibriMela e Tascabile E-Ink e dove registrarle. Test automatici su LuaJIT, luacheck, emulatore di KOReader in WSL, Kindle. Usala quando lanci o correggi i test, quando un test o la CI falliscono, quando avvii l'emulatore, fai screenshot o tocchi, quando provi Paperwhite, bianco e nero, offline o il gateway di prova, quando l'utente scrive «l'ho provata sul Kindle», e prima di scrivere in un resoconto che qualcosa funziona.
---

# Prove di LibriMela e Tascabile

Ogni prova ha un **livello**, e ogni affermazione su ciò che funziona dice a quale livello è stata
fatta. È una regola permanente dei due repository (`CLAUDE.md`, `AGENTS.md` §2 «Prove e onestà»):
un livello vale solo per sé, mai per quelli sopra.

## I livelli

| Livello | Sigla | Cosa prova | Cosa non prova |
|---|---|---|---|
| Controlli statici: sintassi, globali, luacheck | — | il codice compila con LuaJIT 2.1, nessuna globale assegnata, 0 avvisi | il comportamento |
| Test automatici (LuaJIT 2.1, KOReader simulato con stub) | T | logica, dati, persistenza, updater, misure con lo stub | disegno vero, font, refresh, tempi |
| Metodi agganciati su ogni KOReader supportato | H | che i metodi degli hook esistano | vedi skill `koreader-development` |
| Emulatore di KOReader (WSL) | E | disegno, misure, flussi, aggiornamento del plugin | bianco e nero vero, sospensione, Wi-Fi e rete lenta veri, OTA di KOReader, prestazioni |
| Kindle | K | tutto | — |

Le sigle sono quelle di `docs/08-matrice-compatibilita.md` di LibriMela, che lo dice in chiaro:
nessuna riga «E» vale come prova sul Kindle. Senza il dispositivo non esistono misure di
prestazioni o di autonomia (`AGENTS.md`): i tempi del PC sono «misure del modello».

## Prima di ogni push: i controlli della CI, in locale

La CI esegue gli stessi comandi della documentazione: un avviso di luacheck o un test rosso
la fanno fallire. Lancia in locale gli stessi controlli prima del push e riporta il numero dei
test superati. Comandi esatti e punti di controllo: `references/procedure.md` §1–§2.

Il giudice finale è LuaJIT su Linux: CI o WSL. Con `lupa` su Windows alcuni test di Tascabile
falliscono per percorsi e rinomine (`docs/TEST.md`). Prima di cercare un difetto, rilancia quei
test su LuaJIT in WSL.

## Emulatore: ognuno il suo

Tre script, tre display, profili separati (tabella in `references/riferimenti.md`). Lavori
**isolati**: usa l'emulatore e il profilo del progetto che stai toccando, e lascia girare
quelli dell'altra sessione.

- **Tascabile:** `scripts/emu-iso.sh`, display :87. È l'emulatore da usare (`CONTRIBUTING.md`).
  Ha una copia propria di KOReader e `stop` chiude solo i propri processi.
- **LibriMela:** `tools/emulatore.sh`, display :78, oppure :79 con `SEP=1`. Senza `SEP=1`,
  `stop` chiude con `pkill -f` **tutti** i processi `luajit.*reader`, compreso l'emulatore di
  Tascabile. Lancialo da solo (`CLAUDE.md`).
- `scripts/emulatore.sh` di Tascabile (display :77) usa le cartelle di plugin condivise
  (`~/koplugins`, `~/koreader/plugins`). Serve solo per SimpleUI (`SUI_DIR=…`).

Il profilo di prova contiene libri e dati di prova, mai il profilo del Kindle dell'utente.
Lo script scrive `settings.reader.lua` solo alla prima partenza di un profilo. Quando copi un
profilo, controlla che `home_dir` punti ai libri del profilo nuovo (`CLAUDE.md`).

**Contenuti di prova.** In Tascabile i download veri passano solo dal Network Gateway di prova
(`FAKEGW=1`, `scripts/fake_gateway.py`): mai il gateway vero dell'utente, mai contenuti reali
in test, fixture e screenshot. Negli screenshot niente pagine di manga o comics né percorsi del
computer (`CONTRIBUTING.md` di Tascabile). Per una pagina di LibriMela usa il libro di
calibrazione (`CONTRIBUTING.md` di LibriMela).

**Colore.** L'emulatore disegna sempre a colori. Il bianco e nero si simula: le regole sono
nella skill `eink-ui-engineering`. Una prova «Paperwhite» nell'emulatore copre la risoluzione e
la simulazione dei grigi, non lo schermo vero.

## L'ambiente in WSL: controlla prima di avviare

`~/koreader-dev` è stato cancellato l'08/12/2026 e ricreato il 09/12/2026 con `env.sh`,
`link-plugins.sh` e `~/koplugins` (`NEXT_TASKS.md` di LibriMela, punto 3). `~/koreader` è il
sorgente e la build dell'emulatore.

- `tools/emulatore.sh` di LibriMela e `scripts/emulatore.sh` di Tascabile leggono
  `~/koreader-dev/env.sh` e chiamano `link-plugins.sh`; senza quei file non partono.
- `scripts/emu-iso.sh` non legge `env.sh`: gli basta la build in `~/koreader` e ricrea da solo
  la copia (`setup`) e i profili `ko_home_iso_*`.
- Lo `stop` di `tools/emulatore.sh` (senza `SEP=1`) uccide ogni `luajit.*reader`, anche gli
  emulatori di Tascabile e la shell che l'ha lanciato: usalo con un solo emulatore acceso.

Prima di avviare controlla i percorsi elencati in `references/riferimenti.md`: libri di prova,
copia del Kindle e altri plugin in `~/koplugins` si creano solo quando servono.

## Prove sul Kindle: le fa l'utente

L'utente installa e prova; l'assistente non copia niente sul Kindle se non gli viene chiesto
(insidie di MTP: `AGENTS.md` §3). L'utente comunica l'esito in chat («provata la X, ok» oppure il
problema). Registralo subito come riga della tabella «Prove sul Kindle» di
`docs/development/CHECKPOINT.md` del repository giusto, con versione, data ed esito. Se l'utente
non dice la versione, scrivi «non indicata», come fanno le righe esistenti. Un problema va anche
in `NEXT_TASKS.md`. Cosa chiedere di guardare sul dispositivo è nelle liste «K» di
`KNOWN_LIMITATIONS.md` dei due repository.

## Il resoconto

Per ogni modifica scrivi:

- i controlli e i test eseguiti, con il numero dei superati;
- se e dove è stata vista nell'emulatore: script, dispositivo simulato, colore o bianco e nero,
  stili (quali stili provare: skill `eink-ui-engineering`);
- cosa resta da guardare sul Kindle.

Ciò che non hai eseguito resta «non provato».

## Dove leggere il resto

- `references/procedure.md`: comandi esatti e punti di controllo per i controlli statici e i
  test dei due plugin, i due emulatori, il gateway di prova e la registrazione di una prova sul
  Kindle.
- `references/riferimenti.md`: file e simboli dei test, controlli della CI, tabella degli
  emulatori (display, risoluzioni, profili, cartelle), variabili, stato di `~/koreader-dev`,
  dove si registrano gli esiti.
- La prova dell'aggiornamento nei due ordini (OTA) e la procedura di release: skill
  `koreader-release-engineering`.
