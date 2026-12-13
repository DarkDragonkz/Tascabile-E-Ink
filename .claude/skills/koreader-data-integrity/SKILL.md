---
name: koreader-data-integrity
description: I dati dell'utente in LibriMela e Tascabile E-Ink (plugin KOReader) non si perdono mai - libri, avanzamento, note, segnalibri, statistiche, libreria e capitoli di Tascabile. Usala quando una modifica scrive, sposta, rinomina o cancella un file; quando tocchi impostazioni, sidecar `.sdr`, `statistics.sqlite3` o la libreria di Tascabile; quando cambi uno schema o aggiungi una migrazione, un backup, un ripristino o un'azione «Elimina»; quando togli una fonte, un'opzione o una schermata che aveva dati; quando lavori su una copia dei dati dell'utente; quando l'utente disinstalla, torna a una versione precedente o trova dati spariti o corrotti.
---

# Integrità dei dati: niente si perde

Regola permanente (`CLAUDE.md` di LibriMela, «Regole permanenti»): libri, avanzamento, note,
segnalibri, statistiche e la libreria di Tascabile si conservano **sempre**. Tascabile ha la sua
regola di persistenza in `AGENTS.md`, «Insidie note» (schema, migrazioni, ID `fonte:id`). Qui la
regola vale anche dopo un errore, uno spegnimento, un aggiornamento o una disinstallazione.

## Principi

### 1. Ogni dato ha un padrone

| Dato | Padrone | Dove |
|---|---|---|
| avanzamento, evidenziazioni, note, segnalibri, stato del libro | KOReader | sidecar `<libro>.sdr/metadata.<est>.lua` (o le cartelle `docsettings`, `hashdocsettings`) |
| statistiche di lettura | KOReader | `settings/statistics.sqlite3` |
| impostazioni di KOReader | KOReader | `settings.reader.lua`, `settings/gestures.lua`, `settings/profiles.lua` |
| dati di LibriMela | LibriMela | `settings/librimela*.lua`, `settings/librimela_backup/` |
| libreria, impostazioni, coda di Tascabile | Tascabile | `settings/tascabile/` |
| capitoli scaricati | Tascabile | cartella dei download (sul Kindle `/mnt/us/Tascabile`) |

Sui dati di KOReader i plugin **leggono**. Scrivono solo con le API di KOReader, solo i campi
che l'utente ha chiesto di cambiare o che sono ancora vuoti. Esempi nel codice: «Stato…» della
Libreria di LibriMela scrive solo `summary.status` con `filemanagerutil.saveSummary`
(`Data.setBookStatus`, D76); Tascabile prepara il sidecar di un suo capitolo solo per le chiavi
ancora `nil` (`seed_doc_settings` in `reader/bridge.lua`). `statistics.sqlite3` si apre in sola
lettura (`"ro"` in `standalone/data.lua`). LibriMela scrive nel sidecar anche alcune chiavi sue
(`abx_…`, `librimela_color_…`): l'elenco sta nel commento in testa a `librimela/backup.lua`, e
una chiave nuova va aggiunta lì e in `docs/07`.

### 2. Scrittura atomica: il file vecchio resta finché il nuovo è completo

Un file di dati si scrive per intero in un file accanto, poi lo sostituisce. Un errore a metà
lascia il file di prima.

| | LibriMela | Tascabile |
|---|---|---|
| Come scrive | `LuaSettings:flush` di KOReader: sposta il file in `.old` (solo se non è stato modificato negli ultimi 60 s), poi riscrive **sul posto** con `fsync` | `fs.write_atomic`: scrive `<file>.tmp`, controlla ogni `write`, `flush` e `close`, fa `fsync` del file, poi `fs.replace`; se qualcosa fallisce cancella il `.tmp` (dalla 0.34.0) |
| Costo degli `fsync` | — | un `fsync` del file prima della rinomina (senza, su vfat il file può restare vuoto); quello della **cartella** una volta per gruppo (`fs.sync_dirs` alla fine di `Library:save`, 0.35.1); `{ sync = false }` per i file che si possono perdere (avanzamento del worker, orari, copia `.bak`). Una serie senza novità non si riscrive. Mai un `fsync` per voce in un ciclo |
| File nuovo di dati | aprilo con `Settings.openSafe` | usa `Store.open`, o almeno `fs.write_atomic` |
| Copia di un file | conta solo se riuscita **e** della stessa dimensione (`Backup.copyChecked`): `copyFile` di KOReader non segnala gli errori di scrittura | `fs.copy` passa dalla stessa scrittura atomica |

Un file di dati non si apre mai con `io.open(percorso, "w")`: la troncatura avviene prima della
scrittura, e uno spegnimento in mezzo lascia un file vuoto. Per questo LibriMela è più esposta:
se il file è cambiato negli ultimi 60 s non nasce il `.old`, e `util.writeToFile` lo tronca.

### 3. Un errore di salvataggio si vede

`Store:save` restituisce `nil, errore` oppure `true, avviso`. Chi chiama lo scrive nel registro
o lo mostra, come `App:close` e `Tascabile:save_progress`. Un backup giornaliero fallito è un
**avviso**, distinto dal salvataggio fallito: il file principale si salva comunque e il backup si
ritenta al salvataggio dopo.

### 4. Si segna in memoria, si scrive agli eventi

Le scritture continue consumano la memoria flash del Kindle. I due plugin separano «cambiare» da
«scrivere»:

| | LibriMela | Tascabile |
|---|---|---|
| Cambiare | `Settings.save(chiave, valore)` (segna `dirty`) | metodo di `Library`, che chiama `store:mark_dirty()` |
| Scrivere | `Settings.flush()` subito dopo l'azione dell'utente | `Context:save()` o `library:save()` ai punti di salvataggio |
| Punti di salvataggio | dopo le scelte dell'utente; evento `FlushSettings` di KOReader (`LibriMela:onFlushSettings`) | chiusura della finestra (`App:close`, `App:onCloseWidget`), apertura di un capitolo (`bridge.lua`), chiusura del documento, sospensione, fine capitolo, capitolo vicino (`main.lua`) |

Un dato nuovo segue lo stesso schema: si segna, e un punto di salvataggio esistente lo copre.
Mai una scrittura a ogni pagina (ADR-002 di `docs/ARCHITETTURA.md`).

### 5. Migrazioni: in avanti con ordine, indietro in sola lettura

| | LibriMela | Tascabile |
|---|---|---|
| Versione | nessuno schema: chiavi nuove facoltative; una versione vecchia ignora quelle che non conosce (`docs/07`) | `_schema` in ogni file, `schema` e `migrations` passati a `Store.open` |
| Migrazione | nessuna migrazione attiva: quella dalla 2.x è tolta dalla 4.10.24 (D89). Le forme vecchie si leggono come sono: istantanee versionate (`v = 2`, che legge anche la forma senza `v`), nomi dei temi 2.x (`Themes.LEGACY`) | passi numerati `[n] = function(data)`, eseguiti in ordine fino a `schema` |
| File di una versione più nuova | ignorato senza danni | `read_only`: niente salvataggi, niente ripristini |

Per Tascabile: per cambiare la forma dei dati aumenta `schema` e aggiungi il passo; i dati
esistenti cambiano solo dentro una migrazione; gli ID `fonte:id` restano gli stessi (`AGENTS.md`).
Ricorda il prezzo: dopo l'aumento, un Tascabile più vecchio apre quel file in sola lettura. Per
questo le impostazioni usano una bandiera una tantum invece di un passo di schema
(`Settings._mela_once`).

Togliere una funzione non toglie i dati. Modelli in Tascabile:
- **Fonte tolta** (MangaDot, 12/12/2026): le sue serie restano con letture, progressi, download
  e AniList, come fonte «non più disponibile» (`Registry.gone`, `Registry.retired`,
  `FORMER_NAMES`). Lo spostamento automatico su Atsumaru è tolto (0.39.0). All'apertura
  `settle_gone_works` sistema le opere con più fonti, una per una e tutto o niente; non tocca
  una libreria in sola lettura. Una fonte che non si carica per un errore non è «tolta»
  (`Registry.unloaded`): niente si sposta.
- **Opzione tolta:** le chiavi restano nel file e si ignorano (stile e tema dalla 0.40.0: si
  leggono come Mela, e chi torna a una versione vecchia ritrova la sua scelta). Si tolgono solo
  se lasciarle sarebbe sbagliato, una volta all'avvio (18+ dalla 0.36.2, `Settings._no_adult`).

### 6. Un file illeggibile si mette da parte, non si sovrascrive

| | LibriMela | Tascabile |
|---|---|---|
| Copia del file guasto | `librimela.lua.corrupt-<data>` (`Settings.openSafe`); se la copia non si scrive, il file si sposta (`moveCorrupt`) | `<file>.corrupt`, o `.corrupt-<data>` se ce n'è già una (`Store:_set_aside`) |
| Da dove riparte | `.old` di KOReader (`LuaSettings:open`), poi vuoto | `<file>.bak` del giorno, poi i valori predefiniti |

Prima di riscrivere un file che non si legge, conserva la sua copia: dentro ci possono essere i
valori originali dell'utente.

### 7. Backup e ripristino

| | LibriMela | Tascabile |
|---|---|---|
| Copie di file | al primo avvio, `settings.reader.lua`, `gestures.lua` e `profiles.lua` in `librimela_backup/<data>/` (`Backup.fileBackup`) | `.bak` giornaliero di ogni file (`Store:save`) |
| Istantanee | prima di cambiare un'impostazione di KOReader, la prima volta soltanto: tiene i valori **originali** (`Backup.snapshotGlobal`) | backup completo in un solo file, convalidato prima di scrivere (`Library:backup_to`, `Backup.validate`) |
| Ripristino | rimette i valori, cancella le chiavi che non c'erano (`Backup.restoreGlobal`, `restoreAll`) | scrive insieme ai file ripristinati `before-restore.lua` con lo stato attuale; prepara tutti i file accanto, poi li installa con rollback (`Library:restore_from`, `Backup.install`) |

### 8. Reversibile senza conferma, distruttivo con conferma

- «Segna tutto come letto» e «come non letto» sono reversibili: **mai** una conferma (decisione
  dell'utente, `AGENTS.md`).
- «Togli dalla Libreria» di Tascabile (nella scheda della serie e nel menu della Libreria di
  LibriMela) tiene progressi e capitoli (`Library:remove`): **niente conferma**, solo un avviso
  che dice cosa resta (decisione dell'utente del 12/12/2026). Per la Content API l'azione
  `library_remove` va dichiarata `destructive = false`, altrimenti LibriMela aggiunge la sua
  conferma generica. Se toglie anche i file scaricati, allora conferma.
  Dimenticare un file non lo cancella (`Library:forget_file`). Eliminare una raccolta toglie solo
  il nome: le serie restano in Libreria (`Library:delete_collection`, 0.40.1).
- Regola generale dei due plugin: chiede conferma **solo** chi cancella file dal Kindle; un'azione
  che non ha nulla da fare non chiede nulla.
- Cancellare file scaricati è distruttivo: conferma, e il testo dice cosa resta («Letture e
  progressi restano salvati»).
- La Libreria di LibriMela (D87): «Elimina…» cancella il file con il dialogo di KOReader, che
  chiede conferma. «Da leggere» è uno stato (`summary.status = "new"`): non cancella nulla e non
  chiede conferma. Non usare mai il Reset di KOReader per uno stato. Rinomina, sposta e azzera
  impostazioni restano fuori (EX-15 di `KNOWN_LIMITATIONS.md`).

### 9. Si esce puliti

La disinstallazione di LibriMela ha cinque livelli in `docs/07-disinstallazione-e-ripristino.md`;
quella di Tascabile è in `README.md`, «Disinstallazione». Un file nuovo nelle impostazioni va
nell'elenco del livello 4 di `docs/07` (o nel README di Tascabile). Un'impostazione di KOReader
che LibriMela cambia va in `Backup.KEYS`, con l'istantanea prima della prima scrittura.

### 10. Ogni scrittura ha il suo test con guasti simulati

Il test sostituisce la funzione che fallisce (`io.open`, `fs.replace`, `fs.copy`,
`fs.write_atomic`, `copyFile`) e verifica tre cose: il file di prima è intatto, non resta un
`.tmp`, l'errore arriva a chi chiama. Sostituisci la funzione che il codice chiama davvero: su
Windows `fs.replace` usa `MoveFileExA`, non `os.rename`, e `tests/test_storage.lua` sceglie il
bersaglio giusto (`replace_target`). I test che sostituiscono solo `os.rename` falliscono su
Windows con lupa.

### 11. Copie e prove: mai sui dati veri

- Mai scrivere su `statistics.sqlite3` né sul Kindle: le copie sul Kindle le fa l'utente.
- Una prova con i dati dell'utente usa una copia in WSL, mai dentro i repository, con AniList in
  sola lettura (nessuna `mutation`) e le sincronizzazioni spente.
- Non toccare `~/koreader-dev/emu-iso` e i profili `ko_home_iso_*` (emulatore isolato di
  Tascabile).
- Niente force push, niente riscrittura di release o tag pubblicati: la storia resta com'è.

## Fuori da questa skill

- Aggiornamento del plugin, cartella `.old`, verifica SHA-256: skill
  `koreader-release-engineering`.
- Comandi dei test ed emulatori: skill `koreader-emulator-testing`.
- Dati che un plugin passa all'altro (voci, `changed`, azioni): skill
  `koreader-plugin-integration`.
- Cache delle copertine e memoria: skill `luajit-performance`.

## Dove leggere il resto

- `references/procedure.md`: le procedure passo per passo. (A) Aggiungere o cambiare un file di
  dati; (B) cambiare lo schema di Tascabile; (C) cambiare un'impostazione di KOReader da
  LibriMela; (D) aggiungere un'azione che cancella; (E) scrivere il test con guasti simulati;
  (F) diagnosi di dati spariti o corrotti.
- `references/riferimenti.md`: mappa dei file, simboli con le righe, comportamento di
  `LuaSettings` e `DocSettings`, test esistenti, punti in cui i documenti non coincidono con il
  codice.
