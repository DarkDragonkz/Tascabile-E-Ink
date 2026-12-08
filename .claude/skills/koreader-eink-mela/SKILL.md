---
name: koreader-eink-mela
description: Regole condivise di LibriMela e Tascabile E-Ink, i due plugin KOReader per Kindle Colorsoft e Paperwhite. Raccoglie gli stili Mela e Kindle (palette e accento), i dispositivi, il riconoscimento del bianco e nero, il refresh e-ink, gli hook su classi di KOReader e i contratti fra i due plugin. Usala ogni volta che tocchi l'interfaccia, i colori, le spaziature, uno stile, una schermata, il refresh o i widget; quando scrivi o cambi un hook su KOReader; quando un plugin chiama l'altro; quando provi qualcosa su Paperwhite, Colorsoft o in bianco e nero. Vale anche per le richieste brevi come «sistema il colore di…» o «fai entrare la scheda nello schermo».
---

# KOReader e-ink: regole condivise di LibriMela e Tascabile

LibriMela (lettura in stile Apple Books) e Tascabile E-Ink (manga e comics) sono due repository
indipendenti con lo stesso linguaggio visivo. Questa skill contiene ciò che vale per **tutti e due**.
In entrambi i repository ce n'è una copia identica in `.claude/skills/koreader-eink-mela/`: se
cambi qualcosa qui, porta la stessa modifica anche nell'altra copia, oppure dillo all'utente.
Le regole proprie di ogni repository restano in `CLAUDE.md` (LibriMela) e `AGENTS.md` (Tascabile).

## Gusto dell'utente: da tenere presente in ogni scelta visiva

- **Apple Books è l'ispirazione, ma decide la leggibilità e-ink.** Quando i due criteri sono in
  conflitto, vince il contrasto, cioè testo nero pieno e pochi elementi.
- **Restano tutti gli stili:** Mela (predefinito), Scaffale, Indice e il nuovo **Kindle**. Non
  toglierne nessuno per semplificare.
- **Colori «Kindle»:** quelli dell'interfaccia di sistema Amazon, cioè bianco, nero e pochi grigi,
  senza accento.
- **Accento arancio di Mela solo sugli schermi a colori;** sul Paperwhite diventa grigio scuro.
- **Copertine sempre a colori sul Colorsoft,** anche nello stile Kindle: in grigio va solo
  l'interfaccia.
- **Per le scelte di gusto (colori, spazi, cosa mostrare) non decidere da solo:** prepara le
  alternative affiancate, meglio se in foto dall'emulatore, e chiedi.

## Palette

### Stile Kindle, variante B «Kindle morbido»

Decisione D85 dell'utente, 08/12/2026. Non è ancora implementata.

| Ruolo | Valore |
|---|---|
| Sfondo | `#FFFFFF` |
| Superfici e schede | `#EEEEEE` |
| Separatori e bordi | `#AAAAAA` |
| Binario di barre e segmentati | `#DDDDDD` |
| Testo primario / secondario / disabilitato | `#000000` / `#666666` / `#999999` |
| Selezione, elemento attivo | `#333333` con testo bianco |
| Avanzamento | `#333333` su `#DDDDDD` |

### Stile Mela

- La fonte, oggi, è il codice di LibriMela: `UI.COLOR` e `UI.ACCENT` (`#E8590C`) in
  `librimela/ui.lua`.
- Tascabile ne tiene una copia in `Theme.PALETTES.mela` (`ui/theme.lua`).
- I valori di Mela non sono ancora tutti sulla scala a 16 livelli: per esempio `#EFEFEF` e
  `#E2E2E2`.

### Regola dei 16 livelli

Per un grigio nuovo usa la scala a 16 livelli, cioè multipli di `0x11`: `#000000`, `#111111` …
`#EEEEEE`, `#FFFFFF`.

- **Perché:** il Paperwhite mostra 16 livelli di grigio. Un valore fuori dalla scala diventa un
  grigio diverso da quello scelto.
- **Prova nel sorgente:** in KOReader le costanti `BB.COLOR_GRAY_*` e il dithering di
  `base/ffi/blitbuffer.lua` usano questa scala.

### Un solo posto per palette e misure

Oggi in LibriMela le palette sono quattro: `UI.COLOR` (`ui.lua`), `W.C`
(`standalone/widgets.lua`), `TMR.COLOR` (`touch_menu.lua`) e `API.COLORS` (`integration/ui.lua`,
quella che riceve Tascabile). Ci sono anche molti colori e `px(N)` scritti direttamente nel codice.
Il lavoro deciso è un modulo unico di colori e misure, poi lo stile Kindle: vedi `NEXT_TASKS.md`
nei due repository.

Fino ad allora:
- non aggiungere nuovi colori letterali;
- usa la palette già vicina al codice che tocchi;
- scrivi nel resoconto dove hai dovuto duplicare un valore.

## Schermo e refresh e-ink

### Pagina del libro

Solo grigi neutri (r = g = b).

- **Perché:** sul Colorsoft una pagina con qualsiasi sfondo colorato lampeggia a ogni cambio di
  pagina. La misura è stata fatta sul dispositivo dell'utente: `docs/03-design-system.md` di
  LibriMela.
- **Seppia:** è pagina bianca più luce frontale calda.

### Interfaccia

- Niente animazioni, trasparenze, ombre o sfocature.
- Niente ridisegni a tempo (timer). Il `"full"` di Tascabile dopo N cambi di schermata non conta
  come tale: dipende dalle azioni dell'utente.

### Refresh

I due plugin oggi seguono regole diverse. Segui quella del plugin che stai toccando, e non
copiare quella dell'altro senza chiedere.

- **In tutti e due:** i cambi di pagina e di filtro usano un refresh `"ui"`, parziale. Dopo un
  cambio di tema si fa un `"full"`.
- **LibriMela:**
  - ogni schermata si apre con `"flashui"`;
  - un `"full"` arriva solo dopo un cambio di tema e con i fumetti;
  - non c'è nessun ridisegno periodico (`docs/03-design-system.md`).
- **Tascabile:**
  - tutto passa da `App:refresh(mode)` (`ui/app.lua`), con i modi `ui`, `flip` e `full`;
  - ogni N cambi di schermata (`flip`) fa un `"full"` per togliere il ghosting;
  - non chiamare `UIManager:setDirty` altrove senza motivo.

### Misure

- Leggi sempre `Screen:getWidth()` e `Screen:getHeight()` e usa `Screen:scaleBySize` o il `px()`
  del plugin. Non scrivere misure in pixel per un solo dispositivo.
- Ogni schermata deve entrare in altezza su tutti i dispositivi della tabella. Tascabile lo
  controlla nei test con `assert_fits`.

## Dispositivi

Obiettivo dell'utente: **tutti i Kindle Paperwhite e il Colorsoft**, in verticale.

| Dispositivo | Risoluzione | Colore | Stato della misura |
|---|---|---|---|
| Kindle Colorsoft | 1272×1696 (dal `crash.log` del Kindle; usata da LibriMela e da `scripts/emu-iso.sh` di Tascabile) oppure 1264×1680 (`scripts/emulatore.sh` e stub dei test di Tascabile) | sì | **da unificare** |
| Paperwhite 3 e 4 | 1072×1448 | no | solo in `scripts/emulatore.sh` di Tascabile |
| Paperwhite 5 | 1236×1648 | no | negli script dei due repository |
| Paperwhite 2024 (7") | da verificare | no | non ancora negli script |

La tabella unica è un lavoro aperto in tutti e due i `NEXT_TASKS.md`. Finché manca:
- prova almeno la misura più piccola (1072×1448) e quella del Colorsoft;
- non scegliere tu fra 1272×1696 e 1264×1680: segnala la differenza;
- verifica su `frontend/device/kindle` di KOReader o con il log del dispositivo.

## Colore o bianco e nero

KOReader offre due predicati diversi:

- `Screen:isColorScreen()`: lo schermo è a colori (hardware);
- `Screen:isColorEnabled()`: il rendering a colori è acceso. L'utente lo spegne con «Resa dei
  colori» e sul Paperwhite è falso.

### Regola per l'accento e lo stile

Accento e stile seguono **`isColorEnabled()`**, con un controllo che regge se la funzione non
esiste:

```lua
local color = (Screen.isColorEnabled ~= nil and Screen:isColorEnabled()) and true or false
```

### Copie e test

Dove si trova il controllo oggi:
- **Tascabile:** in un solo punto, `Theme.screen_color` e `Theme.use_color` (`ui/theme.lua`),
  che tiene conto anche di `color_mode`. Usa quelli.
- **LibriMela:** è ancora copiato in `ui.lua`, `standalone/widgets.lua`, `standalone/data.lua` e
  `comics.lua`. Se ne tocchi uno, usa o crea l'helper unico invece di aggiungere un'altra copia.

L'emulatore si dichiara sempre a colori. Un cambiamento che dipende dal bianco e nero va provato
così:
- nei test, con lo stub in bianco e nero (in Tascabile `S.COLOR = false`);
- nell'emulatore con «Resa dei colori» spenta. In Tascabile prova anche l'impostazione propria
  «Colori: bianco e nero» (`color_mode = "gray"`), che forza i grigi anche su uno schermo a colori.

È una simulazione: la prova vera la fa l'utente sul Paperwhite.

## Hook su classi di KOReader

LibriMela modifica widget di KOReader (menu, finestre, tendina): elenco e motivi in
`ARCHITECTURE.md` e `NATIVE_MENUS.md` di LibriMela. Un aggiornamento di KOReader può rompere un
hook, soprattutto se aggancia un metodo privato (`_qualcosa`). Per ogni hook nuovo o modificato:

1. **Controlla che metodo e classe esistano** in tutte le versioni di KOReader supportate, cioè le
   stabili degli ultimi 12 mesi: oggi da v2026.03. L'elenco è `tools/koreader-versions.txt` di
   LibriMela. Se mancano, non installare niente e lascia il widget nativo.
2. **Installa tutto o niente.** Se un passo fallisce, chiama `uninstall()` e rimetti gli
   originali. È lo schema di `dialogs.lua` e di `reader_tab.lua`.
3. **Disinstalla solo ciò che è tuo.** Rimetti l'originale solo se lo slot contiene ancora il tuo
   wrapper, così non rompi i plugin che hanno agganciato dopo di te.
4. **Proteggi il corpo del wrapper con `pcall`.** In caso di errore chiama l'originale: l'utente
   deve sempre poter tornare al comportamento nativo.
5. **Installa due volte, ottieni un solo hook.** L'installazione è idempotente: conserva gli
   originali in `_orig` o `_hooks`.
6. **Usa l'helper unico `librimela/hooks.lua`** (`H.hook`, `H.unhook`). Controlla già che classe
   e metodo esistano e disinstalla solo il proprio wrapper. Un metodo agganciato nuovo va
   anche in `tools/koreader-hooks.txt`: i test falliscono se l'elenco non corrisponde agli hook,
   e il job di CI `koreader-hooks` lo verifica su ogni versione di `tools/koreader-versions.txt`.
7. Nel modo `native` di LibriMela non si installa nessun hook di classe.

## Contratti fra i due plugin

- **Riferimenti:** `CONTENT_API.md` (contenuti, `MINOR` attuale: 2) e `UI_API.md` (componenti
  dell'interfaccia), in `docs/development/` di LibriMela.
- **Nessuna dipendenza fra i plugin:** si comunicano attraverso `package.loaded`. Tascabile
  funziona anche senza LibriMela.

### Per chi chiama un'API dell'altro plugin

- Controlla `API_VERSION` **e** che la funzione esista. `MINOR` da solo non basta.
- Metti **ogni** chiamata in `pcall` e, se fallisce, usa il componente proprio. In Tascabile
  passa tutto dall'involucro `M.safe` di `ui/librimela.lua`: le funzioni nuove dell'UI API
  vanno chiamate attraverso di lui.

### Per chi cambia un'API

- Aggiorna il documento del contratto nello stesso commit.
- Mantieni la compatibilità all'indietro: se aggiungi qualcosa, aumenta `MINOR`.
- Avvisa l'utente: l'altro repository va adeguato in una sessione sua.

### Agganci e aggiornamenti

- Gli agganci per gli aggiornamenti (`librimelaUpdateStatus`, `onTascabileCheckUpdates`) e gli
  eventi `TascabileNextChapter`/`TascabilePrevChapter` fanno parte del contratto: sono descritti
  in `UI_API.md` e `CONTENT_API.md`.
- Una release che tocca l'integrazione va provata con l'aggiornamento nei due ordini: prima l'uno,
  poi l'altro.

## Prove: dire sempre dove

| Livello | Cosa prova | Cosa non prova |
|---|---|---|
| Test automatici (LuaJIT 2.1, KOReader simulato con stub) | logica, dati, hook, updater, persistenza | il disegno vero, il refresh, i tempi |
| Emulatore (WSL) | disegno, misure, flussi | bianco e nero vero, sospensione, OTA di KOReader, prestazioni |
| Kindle | tutto | — (le prove le fa l'utente) |

- **Comandi dei test:**
  - LibriMela: `CLAUDE.md`, sezione «Comandi»;
  - Tascabile: `docs/TEST.md` e `CONTRIBUTING.md`.
- **Prima di ogni push:** sintassi, luacheck con 0 avvisi e test, come nella CI.
- **Emulatori:**
  - LibriMela: `tools/emulatore.sh`, display :78 (:79 con `SEP=1`, l'istanza separata).
    L'ambiente `~/koreader-dev` va ricreato (`NEXT_TASKS.md`).
  - Tascabile: `scripts/emu-iso.sh`, display :87 (quello isolato, da usare);
    `scripts/emulatore.sh` usa :77.
  - Non usare l'emulatore o il profilo dell'altro progetto.
- **Prove sul Kindle:** l'utente le comunica in chat. Registrale nella tabella «Prove sul Kindle»
  del `CHECKPOINT.md` del repository, con versione, data ed esito.
- **Nel resoconto,** per ogni modifica visiva scrivi:
  - in quali stili è stata provata;
  - su quali dispositivi;
  - se a colori o in bianco e nero;
  - cosa resta da guardare sul Kindle.
