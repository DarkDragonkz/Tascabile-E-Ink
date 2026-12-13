---
name: koreader-development
description: Regole di base per scrivere codice nei plugin KOReader LibriMela e Tascabile E-Ink. Copre il core di KOReader da lasciare intatto, le API da verificare nel sorgente, la struttura del plugin (`_meta.lua`, `main.lua`, moduli), gli hook e i wrapper sui metodi di KOReader, le versioni di KOReader supportate, luacheck e Lua Language Server, Git (solo da Windows, copie in WSL con git archive) e i documenti di lavoro (CHECKPOINT, NEXT_TASKS, DECISIONS). Usala quando scrivi Lua che chiama KOReader; quando agganci, avvolgi o sostituisci un metodo di una classe di KOReader; quando ti chiedi se un'API esiste e da quale versione; quando esce una nuova stabile di KOReader; quando luacheck o il job di CI `koreader-hooks` falliscono; quando riprendi il lavoro o chiudi un incremento. Vale anche per richieste brevi come «aggancia…», «esiste un metodo per…», «funziona con KOReader 2026.03?».
---

# Sviluppo su KOReader: regole di base

Le regole qui valgono per tutti e due i plugin. Per gli altri temi:
- aspetto, refresh, colori e dispositivi: vedi skill `eink-ui-engineering`;
- memoria, cache, avvio e rete: vedi skill `luajit-performance`;
- chiamate fra i due plugin: vedi skill `koreader-plugin-integration`;
- dati dell'utente: vedi skill `koreader-data-integrity`;
- test ed emulatore: vedi skill `koreader-emulator-testing`;
- tag, release e updater: vedi skill `koreader-release-engineering`.

## Principi

1. **Il core resta intatto.** Firmware, jailbreak e file di KOReader non si toccano. Tutto
   quello che il plugin cambia deve sparire quando il plugin viene disattivato o cancellato.
   Se il plugin si spegne, KOReader torna com'è.
2. **Usa solo API verificate nel sorgente di KOReader.** Prima di citare o chiamare un simbolo,
   trovalo nel sorgente di ogni versione supportata. Se non lo trovi, scrivi «da verificare»
   e lascia il comportamento nativo. I metodi con `_` davanti sono privati e cambiano senza
   avviso: sono il punto più fragile.
3. **Ogni `require` di KOReader non indispensabile sta in `pcall`.** Prima di chiamare un
   metodo, il codice controlla che esista (`type(X.metodo) == "function"`): così un KOReader
   diverso dà l'aspetto nativo invece di un crash.
4. **Nessuna variabile globale.** Si leggono solo `G_reader_settings` e `G_defaults`. Ogni
   modulo ha il prefisso del plugin (`librimela/…`, `tascabile/…`), così non entra in
   conflitto con KOReader o con altri plugin.
5. **Widget nativi di KOReader.** LibriMela non ricostruisce le finestre di KOReader: cambia
   solo il disegno, dopo il metodo nativo. Callback, eventi e salvataggi restano di KOReader.
   Il widget principale non deve avere metodi che si chiamano come i campi che `UIManager`
   legge (`toast`, `modal`, `invisible`…): un metodo `toast` ha già rotto Tascabile.
6. **Priorità dell'utente (08/12/2026):** prima la stabilità sul Kindle, poi l'estetica e un
   codice snello. Niente funzioni nuove se l'utente non le chiede. Se un dubbio va risolto
   dall'utente, fai una domanda diretta invece di un'ipotesi.

## Struttura di un plugin

- **Caricamento.** Il `PluginLoader` di KOReader carica ogni cartella `*.koplugin` che
  contiene `main.lua`, e copia nel modulo i campi di `_meta.lua`.
- **Istanze.** `main.lua` restituisce una classe `WidgetContainer:extend{ name = …,
  is_doc_only = false }`. KOReader ne crea un'istanza nel FileManager e una in ogni ReaderUI,
  con `ui` diverso. Quindi:
  - `init` distingue i due casi con `self.ui.document`;
  - lo stato condiviso fra le istanze va in una tabella del modulo (la `shared` di Tascabile).
- **Errori.** Un errore in `init` impedisce di creare l'istanza. Un errore in un gestore `on…`
  del plugin viene registrato nel log, non fa cadere KOReader: lo intercetta il
  `HandlerSandbox` del PluginLoader.
- **Ordine di caricamento.** Il PluginLoader ordina i plugin per percorso: `librimela`
  si inizializza prima di `tascabile`.

| | LibriMela | Tascabile |
|---|---|---|
| Cartella del plugin | `src/koreader/plugins/librimela.koplugin/` | `tascabile.koplugin/` |
| Moduli | `librimela/…`, `librimela/standalone/…` | `tascabile/<livello>/…` (livelli in `docs/ARCHITETTURA.md`) |
| Interfaccia | Home, Libreria, Cronologia e Altro propri (modo `standalone`) | solo dentro LibriMela 4 (UI API 1), stile Mela; senza LibriMela, Esplora ridotta e Altro. Niente Home, Libreria, Cronologia, stili o temi propri (0.40.0) |
| `name` in `_meta.lua` | sì, uguale alla cartella | no |
| `package.path` | lasciato al PluginLoader | `main.lua` la mette in testa solo se manca; durante il caricamento c'è già, quindi resta al PluginLoader (riferimenti) |
| Hook su KOReader | di classe, solo nel modo `standalone` | solo su un'istanza (`ReaderStatus.onEndOfBook`) |
| Controllo in CI dei metodi agganciati | job `koreader-hooks` | nessuno (`NEXT_TASKS.md` §5: da valutare) |

## Hook su metodi di KOReader

Un aggiornamento di KOReader può rompere un hook senza nessun errore visibile. Ogni hook
segue queste regole:

- **Verificato su tutte le versioni supportate.** Se la classe o il metodo mancano, non si
  installa niente e resta il widget nativo.
- **Tutto o niente.** Se un passo dell'installazione fallisce, si rimettono gli originali e
  il modulo risulta non installato (D71). Meglio KOReader com'è di un aspetto a metà.
- **Idempotente.** Una seconda installazione non aggiunge un secondo wrapper. Il modulo lo
  impedisce con la sua guardia (`if DL._hooks then return true end`).
- **Disinstallazione solo di ciò che è tuo.** L'originale torna solo se lo slot contiene ancora
  il tuo wrapper. Gli hook si sovrappongono: la tendina di `reader_tab` avvolge
  `TouchMenu.updateItems` sopra quello di `touch_menu`.
- **La parte tua sta in `pcall`.** Se fallisce, resta l'aspetto nativo e una riga nel log.
  Il wrapper legge l'interruttore a ogni chiamata (`DL.enabled()`), così un hook installato
  può restare spento.
- **Un solo helper.** `librimela/hooks.lua` (`H.hook`, `H.unhook`) è usato da `dialogs`,
  `touch_menu` e `annotations`. `reader_tab` tiene i suoi originali per classe (`_orig`,
  `_mine`) con le stesse regole.
- **Elencato e controllato.** I test generano `tools/koreader-hooks.txt` dai moduli degli hook,
  e il job `koreader-hooks` controlla quei metodi su ogni tag di `tools/koreader-versions.txt`.
- **Solo nel modo `standalone` di LibriMela.** Nel modo `native` non si installa nessun hook di
  classe.

Un hook su un'istanza (`fm.onHome` di LibriMela, `status.onEndOfBook` di Tascabile) sparisce
con l'istanza. Non è nell'elenco della CI: si controlla a mano, come un'API qualsiasi.

## Versioni di KOReader

L'utente supporta le release stabili degli ultimi 12 mesi (D83), con un controllo in CI. In
LibriMela l'elenco è `tools/koreader-versions.txt`. Tascabile ha preso la stessa decisione,
ma non ha né l'elenco né il job. Sul PC i sorgenti locali sono solo quelli di v2026.07.2: per
le altre versioni segui la procedura.

## luacheck e Lua Language Server

- **luacheck: 0 avvisi** in tutti e due i repository. La CI fallisce al primo avviso. Le regole
  stanno nei `.luacheckrc`: leggile lì, non copiarle. I comandi da lanciare: vedi skill
  `koreader-emulator-testing`.
- **Lua Language Server.** Ha una configurazione locale del PC, fuori dai repository. Serve per
  trovare definizioni e riferimenti nelle API di KOReader e i globali creati per sbaglio. Gli
  avvisi sui tipi sono abbassati di proposito: il codice non ha annotazioni e `Blitbuffer` è
  definito via FFI.

## Git e documenti di lavoro

- **Git.** Si lavora solo su `main`, con commit piccoli e push senza chiedere. Niente force
  push, e release o tag pubblicati non si riscrivono: la cronologia pubblicata resta com'è.
  Dal repository dell'altro plugin si legge soltanto.
- **Git solo da Windows.** I repository stanno su `D:\`: `git` si lancia da Windows
  (`git -C D:\Documents\GitHub\... log`), mai dentro WSL su `/mnt/c` o `/mnt/d` (lento). In WSL
  `git` va bene solo su cartelle Linux (`~/koreader`, `~/revX`). Le copie per test ed emulatore si
  fanno con `git archive` da Windows e `tar` in WSL (procedura G). Dal 13/12/2026 il disco di WSL
  è su un HDD: confronta i tempi solo con misure fatte dopo lo spostamento.
- **Ripresa del lavoro.** LibriMela (`CLAUDE.md`): `docs/development/CHECKPOINT.md`, poi
  `NEXT_TASKS.md`, poi `git log -5`. Tascabile (`AGENTS.md` §4): `AGENTS.md`,
  `docs/ARCHITETTURA.md` e i moduli coinvolti; stato in `CHECKPOINT.md`.
- **`CHECKPOINT.md`:** dove siamo. Si aggiorna dopo ogni incremento. Le prove sul Kindle: vedi
  skill `koreader-emulator-testing`.
- **`NEXT_TASKS.md`:** i lavori decisi e non ancora fatti. Una decisione nuova dell'utente va
  qui oppure fra le decisioni.
- **Decisioni:**
  - LibriMela: `docs/development/DECISIONS.md`, con i numeri D;
  - Tascabile non ha un `DECISIONS.md`: le decisioni stanno nella sezione «Decisioni di
    design» di `CHECKPOINT.md` e negli ADR di `docs/ARCHITETTURA.md`.
- **Storia, non stato attuale:** `docs/archivio/`, i rapporti di finalizzazione e `dist/`.
- **Scrittura.** I documenti per gli assistenti si scrivono con la skill `writing-for-agents`:
  ogni fatto sta in un posto solo, e non si copia ciò che codice e configurazione dicono già.

## Dove leggere il resto

- `references/procedure.md`: cercare un'API nei sorgenti, aggiungere o cambiare un hook,
  aggiungere una versione di KOReader, usare luacheck e Lua Language Server, chiudere un
  incremento, copiare un commit in WSL.
- `references/riferimenti.md`: file e simboli dei due repository e di KOReader con i numeri di
  riga, metodi privati agganciati, configurazioni, differenze fra le versioni di KOReader.
