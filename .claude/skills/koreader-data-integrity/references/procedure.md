# Procedure: integrità dei dati

Le regole e il loro perché sono in `../SKILL.md`. File, simboli e righe in `riferimenti.md`.
I comandi dei test sono in `CLAUDE.md` di LibriMela («Comandi») e in `docs/TEST.md` di Tascabile;
per il resto vedi skill `koreader-emulator-testing`.

## A. Aggiungere o cambiare un file di dati

1. **Decidi il padrone.** Il dato è di KOReader (sidecar, statistiche, impostazioni di KOReader)
   o del plugin? Se è di KOReader, il plugin lo legge; per scriverlo usa l'API di KOReader che
   già lo scrive (per lo stato del libro, `filemanagerutil.saveSummary`) e solo su richiesta
   dell'utente.
   *Controllo:* sai nominare la funzione di KOReader che scrive quel campo, oppure il dato è del
   plugin.
2. **Scegli il contenitore del plugin.**
   - LibriMela: una chiave in `librimela.lua` (`Settings.save` + `Settings.flush`). Un file a
     parte solo per un registro che non si può ricostruire, aperto con `Settings.openSafe`
     (come `librimela_finished.lua` e `librimela_stats_aliases.lua`).
   - Tascabile: un campo dentro un `Store` esistente (libreria, capitoli, impostazioni, coda).
     Un file nuovo solo con `Store.open` (percorso, `schema`, `migrations`, `defaults`).
3. **Scrivi attraverso il percorso atomico.** Nessun `io.open(…, "w")` diretto su un file di dati.
   *Controllo:* nel diff ogni scrittura su disco passa da `Settings.flush`, `Store:save`,
   `fs.write_atomic` o `fs.copy`.
4. **Collega un punto di salvataggio.** In Tascabile il metodo che cambia il dato chiama
   `store:mark_dirty()`; verifica che un punto di salvataggio esistente (tabella in
   `riferimenti.md`) venga raggiunto dopo la modifica.
   *Controllo:* sai indicare quale chiamata a `save` scrive il dato, anche se KOReader si
   sospende subito dopo.
5. **Fai vedere gli errori.** Il valore restituito da `save` arriva nel registro o all'utente.
6. **Backup e ripristino.** Tascabile: il campo deve sopravvivere a `Library:backup_to` e
   `Library:restore_from`, e `Backup.validate` deve accettarlo (o controllarne il tipo).
   LibriMela: un file nuovo va in `docs/07-disinstallazione-e-ripristino.md`, livello 4.
7. **Test.** Un test di andata e ritorno (scrivi, riapri, rileggi) e un test con guasti simulati
   (procedura E).

## B. Cambiare lo schema di Tascabile

1. **Serve davvero?** Un campo facoltativo letto con un valore predefinito (`x or {}`) non
   richiede uno schema nuovo. Lo schema nuovo serve quando i dati esistenti vanno trasformati.
   *Controllo:* hai scritto in una riga che cosa nei dati vecchi sarebbe letto male senza
   migrazione.
2. **Valuta il prezzo.** Dopo l'aumento, un Tascabile più vecchio apre quel file in sola lettura
   (`Store:_migrate` → `read_only`) e non salva più: un utente che torna indietro di versione
   perde le modifiche fatte da lì in poi. Per le impostazioni preferisci una bandiera una tantum
   (`Settings._mela_once`).
3. **Scrivi il passo.** In `MIGRATIONS` o `CHAPTER_MIGRATIONS` di `storage/library.lua`, aggiungi
   `[n + 1] = function(data) … end` e porta `schema` (o `Library.CHAPTER_SCHEMA`) a `n + 1`. Il
   passo:
   - completa o trasforma, non cancella dati dell'utente;
   - funziona anche su dati parziali (campi assenti);
   - conserva gli ID `fonte:id` e le chiavi dei capitoli.
4. **Backup vecchi.** `Library:restore_from` riapre i capitoli dai file installati, così un backup
   vecchio passa dalle migrazioni. Verifica che `Backup.validate` accetti sia i backup con lo
   schema vecchio sia quelli nuovi.
5. **Test.** In `tests/test_storage.lua`, sul modello di «store: migrazioni in ordine e blocco dei
   downgrade»: un file con lo schema vecchio migra; un file con uno schema più nuovo resta in
   sola lettura; un backup con lo schema vecchio si ripristina.
   *Controllo:* i tre casi passano.
6. **Resoconto.** Scrivi che il cambio di schema rende i file illeggibili in scrittura per le
   versioni precedenti, così l'utente lo sa prima della release.

## C. Cambiare un'impostazione di KOReader da LibriMela

1. **Aggiungi la chiave a un gruppo** di `Backup.KEYS` in `librimela/backup.lua` (o crea un gruppo
   per la funzione nuova).
2. **Istantanea prima della prima scrittura.** Chiama `Backup.snapshotGlobal(gruppo)` prima di
   `G_reader_settings:saveSetting`. L'istantanea si prende una volta sola: conserva i valori
   originali dell'utente, non quelli di LibriMela.
3. **Ripristino.** `Backup.restoreAll` percorre tutti i gruppi: una chiave che non esisteva viene
   cancellata, le altre tornano al valore di prima.
   *Controllo:* dopo «Ripristina tutto» `settings.reader.lua` ha di nuovo il valore originale, o
   non ha la chiave.
4. **Documento.** Aggiungi l'impostazione all'elenco del livello 2 di
   `docs/07-disinstallazione-e-ripristino.md` («Il ripristino rimette i valori originali…»).
5. **Test.** In `tools/test_librimela.lua`, nelle sezioni «Restore everything» e «Restore keeps
   user's own original highlight colours»: valore originale presente, valore originale assente.

## D. Aggiungere un'azione che cancella o sposta

1. **Si può evitare?** Togliere dalla Libreria, dimenticare un file, segnare come letto: sono
   azioni che non cancellano nulla. Preferiscile.
2. **Cosa resta.** Scrivi quali dati sopravvivono (letture, progressi, file importati) e
   verificalo nel codice dell'azione.
3. **Conferma.** Solo per le azioni distruttive, con un testo che dice cosa si perde e cosa resta
   (modello: `x_delete` in `M.item_actions` di `ui/librimela_library.lua`). Le azioni reversibili
   restano senza conferma.
4. **Confini.** In Tascabile ogni percorso da cancellare deve stare dentro la cartella del plugin
   (`text.is_inside`, `fs.remove_tree` con `guard_root`). I file importati non si toccano.
5. **LibriMela.** Nella Libreria l'unica azione che cancella è «Elimina…», con il dialogo di
   KOReader (D87). «Da leggere» cambia solo lo stato. Spostare, rinominare o azzerare le
   impostazioni del libro restano fuori (EX-15): una richiesta contraria va all'utente prima
   di scrivere codice.
6. **Togliere una funzione** (fonte, opzione, schermata) non è un'azione che cancella: i dati
   restano. Una fonte tolta va in `FORMER_NAMES` e le sue serie si mostrano «non più
   disponibili»; un'opzione tolta lascia le sue chiavi nel file, salvo un passo una tantum
   all'avvio quando lasciarle sarebbe sbagliato (`Settings._no_adult`).
   *Controllo:* un test apre dati scritti dalla versione prima e trova letture, progressi e
   download intatti (modelli in `tests/test_works.lua`, test «MangaDot» e «0.39.4»).

## E. Scrivere il test con guasti simulati

1. **Elenca i passi della scrittura** che possono fallire: apertura, scrittura corta, `write`,
   `flush`, `close`, sostituzione, copia di sicurezza.
2. **Sostituisci la funzione che il codice chiama davvero**, e rimettila sempre a posto:
   `tests/test_storage.lua` ha `with_override` e sceglie `fs.replace` invece di `os.rename` quando
   esiste. LibriMela passa la funzione finta come argomento (`Backup.copyChecked(src, dst, copy,
   attr)`).
3. **Per ogni guasto verifica:**
   - il valore restituito è `nil, errore` (o `false`), con un messaggio riconoscibile;
   - il file di prima è intatto, byte per byte;
   - non resta un `.tmp`, un `.restore-new` o una cartella vuota;
   - lo stato in memoria resta «da salvare» (`dirty`), così il tentativo dopo riprova.
4. **Ritenta senza guasto** e verifica che il salvataggio riesca.
   *Controllo:* il test fallisce se togli il controllo dell'errore dal codice.

## F. Diagnosi: dati spariti o corrotti

1. **Chiedi versione e percorso** del plugin e se c'è stato un aggiornamento, un ripristino o uno
   spegnimento improvviso.
2. **Cerca le copie, senza cancellare niente:**

   | Plugin | Dove guardare |
   |---|---|
   | KOReader | `<file>.old` accanto a `settings.reader.lua` e ai sidecar `metadata.*.lua` |
   | LibriMela | `settings/librimela.lua.old`, `settings/librimela.lua.corrupt-*`, `settings/librimela_backup/<data>/` |
   | Tascabile | in `settings/tascabile/`: `*.bak`, `*.corrupt`, `*.corrupt-<data>`, `library/before-restore.lua`, `*.restore-old`, `*.before-restore`; il backup completo nella cartella dei download |

3. **Leggi il registro di KOReader** (`crash.log`): `LuaSettings` scrive «Failed reading» e «read
   from backup file»; LibriMela «file unreadable»; Tascabile «file illeggibile, ripreso dal
   backup», «file di una versione più recente, in sola lettura», «backup senza … riferimenti a
   file non coerenti», «opera con MangaDot non sistemata».
4. **Ricostruisci la sequenza** fino al punto di salvataggio che doveva scrivere il dato. Per
   riprodurla usa una copia in WSL, mai il Kindle: AniList in sola lettura, sincronizzazioni
   spente, `statistics.sqlite3` mai scritto (principio 11 di `../SKILL.md`).
5. **Proponi il recupero** all'utente con passi a KOReader chiuso (modello: livello 5 di
   `docs/07`). Le copie sul Kindle le fa l'utente.
