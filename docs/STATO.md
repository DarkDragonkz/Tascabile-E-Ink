# Stato delle funzionalità — v0.28.0

Aggiornato all'08/12/2026. La v0.28.0 è la release «latest» su GitHub, su `main`. Le release
0.23.0–0.28.0 sono di finalizzazione (coda, sicurezza, pulizia, riconciliazione con LibriMela
4.10.10). Le
versioni dalla 0.14.0 alla 0.22.1 hanno portato redesign, integrazione con LibriMela 4.2–4.10.1
e collaudo nell'emulatore: `docs/development/COMPLETION_MATRIX.md`.

> **Test automatici (07/12/2026, v0.28.0):** 265 superati, 0 falliti con LuaJIT nella CI;
> luacheck 0 avvisi. Con lupa su Windows (prova della 0.25.0) 248 superati e 6 falliti, legati a percorsi e
> rinomine di Windows. Vedi `docs/TEST.md`.

> **Kindle vero:** nessuna versione dalla 0.12.0 alla 0.28.0 è stata provata in uso sul
> dispositivo. Le prove da fare sono in `docs/development/NEXT_TASKS.md`.

> **Prove storiche nell'emulatore KOReader (30/11/2026):** dalla v0.3.0 ricerca, catalogo, scheda serie, vai al
> capitolo, download, doppie pagine divise, lettore, fine capitolo e ritorno provati con
> KOReader vero e dati MangaWorld su schermo Colorsoft e Paperwhite. Nella v0.8.0 sono
> stati provati i tre stili su entrambi i profili e le copertine in bianco e nero sul
> profilo Colorsoft. Dal 05/12 SimpleUI (v0.11.0) e dal 06/12 LibriMela 4 (0.12 alpha)
> sono stati provati nell'emulatore Colorsoft; il Paperwhite non è stato riprovato con le
> integrazioni. Dalla 0.14.0 al 0.22.0 le prove nell'emulatore coprono anche LibriMela
> 4.1.2–4.10.1, Paperwhite, notte, orizzontale e download veri con un Network Gateway di prova
> (`docs/development/TEST_RESULTS.md`). Vedi `docs/TEST.md` e `CHANGELOG.md`.

> **Prova storica sul Kindle (29/11/2026, v0.1.0):** un capitolo di MangaWorld (One Piece 180)
> è stato scaricato, salvato in CBZ e aperto nel lettore nativo. Il 05/12 la v0.11.1 è
> stata installata sul Kindle Colorsoft e il 06/12 la 0.12.0-alpha.3 (con LibriMela
> 4.0.0-alpha.11): file copiati e verificati, **ma non ancora provati in uso**. La resa e il
> comportamento delle versioni successive alla v0.2 sul dispositivo restano da verificare.

Legenda: **✔ testato** (test automatici reali) · **◐ simulato** (UI con stub, logica
reale) · **○ da provare sul Kindle** · **✗ non disponibile** (con motivo).
Le prove nell'emulatore e sul Kindle riportano versione e data.

## Fonti

| Fonte | Catalogo | Ricerca | Scheda | Capitoli | Pagine | Dal Kindle |
| --- | --- | --- | --- | --- | --- | --- |
| MangaWorld (IT) | ✔ ultimi capitoli, più letti, più votati, nuove aggiunte · filtri stato/tipologia/genere/ordine | ✔ | ✔ | ✔ volumi e capitoli | ✔ | ○ (sito raggiungibile da client HTTP semplice il 28/11) |
| WeebCentral (EN) | ✔ ultimi aggiornamenti, popolari, più seguiti, recenti · filtri | ✔ | ✔ | ✔ | ✔ | ○ (raggiungibile il 28/11) |
| Read Comics Online (EN) | ✔ parser | ✔ parser | ✔ parser | ✔ parser (annual, varianti) | ✔ parser | ✗ diretta: **verifica Cloudflare** su ogni pagina HTML (errore esplicito) · tramite il Network Gateway dell'utente (v0.4.0, `docs/GATEWAY.md`): pagine dal gateway; dalla 0.21.0 anche tavole e copertine quando il gateway dichiara `images: true` (confermato dall'utente con il suo gateway) · ○ Kindle vero |
| BatCave (EN) | ✔ ultimi aggiornamenti, più votati (parser su pagine reali 27/10/2026) | ✔ | ✔ editore, anno, autori, generi | ✔ dal JSON `window.__DATA__` | ✔ API del lettore (37 pagine) | elenchi, scheda e capitoli provati nell'emulatore con il gateway reale il 30/11/2026. A partire dalla v0.6.0 anche immagini e copertine passano dal gateway e un capitolo è stato aperto nell'emulatore · ○ Kindle vero |

## Interfaccia

| Funzione | Stato |
| --- | --- |
| Voce "Tascabile" nel menu ☰ (FileManager e lettore), azioni per gesture | ◐ ○ |
| Barra superiore + barra inferiore Home/Libreria/Esplora/Altro, pile indipendenti | ◐ |
| Home: Continua a leggere (dati reali, offline) con copertina, capitolo, avanzamento, ripresa | ◐ |
| Home: accessi a manga IT, manga EN, comics EN, aggiornamenti, download, fonti | ◐ |
| Libreria: griglia da 2 a 4 colonne o elenco, filtri (preferiti, 4 stati, manga, comics, scaricati, raccolte, fonte), 6 ordinamenti | ✔ logica · ◐ UI |
| Raccolte personalizzate (crea, elimina, assegna) | ✔ logica · ◐ UI |
| Esplora: ricerca globale raggruppata per fonte o su una fonte, cataloghi, filtri, paginazione, errori | ◐ |
| Scheda serie: metadati, inizia/continua, libreria, stato, preferiti, raccolte, scarica (5/10/non letti/tutti/selezione), aggiorna, segna letto, ordine, QR del riferimento alla fonte | ◐ |
| Stati dei capitoli: letto, non letto, parziale, scaricato, in coda, in download; selezione multipla | ◐ |
| Stili Mela (A, predefinito dalla v0.12.0), Scaffale, Indice e modalità bianco e nero, anche per le copertine | ◐ misure su Colorsoft e Paperwhite · ○ resa sul Kindle |
| Temi Mela (predefinito), Paper, Bianco, High Contrast, Scuro per l'interfaccia (Sepia tolto nella v0.8.2) | ✔ contrasto · ○ resa |
| Orientamento orizzontale (v0.22.0) | ◐ · emulatore 0.22.0 · ○ Kindle |
| Paginazione senza scorrimento, refresh completo configurabile, copertine raggruppate | ◐ ○ |
| Azione rapida e icona per SimpleUI | ◐ copia dell'icona · ○ Kindle · prova storica nell'emulatore il 30/11/2026 (`docs/SIMPLEUI.md`) |
| «Continua» con una regola sola (Home, scheda, moduli): mai indietro al capitolo 1, mai capitoli segnati letti in automatico (v0.10.0) | ✔ logica · ◐ UI |
| Novità per capitolo (capitoli nuovi rispetto all'ultimo aggiornamento, schema 2 con migrazione) e filtro dei capitoli Tutti / Non letti / Scaricati / Nuovi | ✔ logica · ◐ UI · emulatore 05/12 |

## Integrazioni

Con SimpleUI o LibriMela assenti o spenti Tascabile funziona da solo, come prima. Il
rilevamento usa solo `package.loaded`: nessuna dipendenza in nessuna direzione.

| Funzione | Stato |
| --- | --- |
| **SimpleUI** (v0.9.0): Tascabile dentro le sue barre, stile interno `simpleui`, moduli per la Home | ◐ · emulatore 05/12 (`docs/TEST.md`) · ○ Kindle (SimpleUI non è più installato sul Kindle dell'autore) |
| **Library di SimpleUI** (v0.11.0): una voce per serie, filtri Manga/Comics/offline, ricerca, «Continua a leggere» con libri e serie. Richiede la patch `feat/external-content` di SimpleUI, **non pubblicata** | ✔ logica con l'estensione reale · emulatore 05/12 · ○ Kindle |
| **LibriMela 4 — contenuti** (alpha.1–4): una voce per serie nella Home e nella Libreria di LibriMela, capitoli scaricati e cache online nascosti come file (`owns`), `describe(path)` per la tendina del lettore, fonte e capitoli nuovi (`source`, `new_count`) | ✔ logica con un'API finta · emulatore Colorsoft 06/12 (profilo LibriMela) · ○ Paperwhite · ○ Kindle |
| **LibriMela 4 — aspetto** (alpha.3): barre, stile e tema `librimela`, menu come fogli d'azioni, ritorno alla scheda giusta (`host_origin`), notte con `on_refresh` | ✔ logica con un'API finta · emulatore Colorsoft 06/12 · ○ Kindle |
| **LibriMela 4.2–4.10.1** (0.16.0–0.20.1): azioni della serie dalla Libreria di LibriMela, centro aggiornamenti, tendina, componenti, colori e icone della UI API 1.4–1.5 | ✔ logica con un'API finta · emulatore con LibriMela 4.1.2–4.10.1 · ○ Kindle |
| Ricerca e download dentro LibriMela, «Riprendi» da LibriMela con ritorno | ✔ test (0.23.0: serie giusta anche con id di capitolo uguali) · emulatore 0.16.0 (ricerca) e 0.22.0 (download con il gateway di prova, ritorno dalla lettura) · ○ Kindle |

## Lettura e download

| Funzione | Stato |
| --- | --- |
| Lettura con il motore nativo di KOReader (zoom, ritaglio, adatta, doppia pagina, rotazione, contrasto, colore/grigi, luce, refresh) | ○ — funzioni di KOReader, non reimplementate |
| Manga da destra a sinistra / comics da sinistra a destra (preimpostato per file nuovi) | ◐ ○ |
| Webtoon verticale | ○ modalità "scorrimento continuo" di KOReader (non preimpostata) |
| Lettura "online": capitolo in cache temporanea, poi apertura; cache con limite (100–1000 MB) | ✔ logica · ◐ flusso |
| Progressi: pagina salvata alla chiusura e alla sospensione, segnato letto all'ultima pagina, ripresa | ◐ ○ |
| Capitolo successivo/precedente dal menu del lettore, nello stesso lettore (`switchDocument`) | ◐ ○ |
| Fine del capitolo: *Capitolo successivo / Torna a Tascabile / Resta qui*, segnato letto, indipendente dall'azione di fine documento globale | ◐ ○ |
| Barra di stato nascosta per impostazione predefinita nei capitoli del plugin, anche con Apple Books Experience | ◐ ○ · prova storica nell'emulatore, v0.7.2 |
| Doppie pagine divise al download (manga: prima la destra), con ripiego sull'immagine intera | ✔ logica (backend immagini finto) · ○ decodifica e JPEG reali di KOReader |
| Modalità notte di KOReader: tema Scuro pre-invertito, icone senza riquadri | ✔ colori · ○ resa |
| Download singolo e multiplo, coda persistente, pausa, ripresa (anche dopo riavvio), annullamento, nuovo tentativo | ✔ |
| Coda senza rete, senza gateway o con una fonte giù: attese per ambito (rete, Network Gateway, fonte), tentativi dopo 1, 2, 5, 10 minuti e poi ogni 30, contati per capitolo (0.22.0–0.23.0) | ✔ logica · emulatore 0.22.0 (gateway di prova fermato, riposo con F2) · ○ Wi-Fi e riposo del Kindle vero |
| Verifica d'integrità CBZ (CRC di ogni pagina), limiti di dimensione, spazio libero minimo | ✔ |
| Eliminazione dei CBZ con conservazione dei progressi: singola (pressione lunga), già letti, tutti, selezione (scheda serie), già letti in tutte le serie (Download, Altro) | ✔ logica · ◐ UI |
| Uscita da Tascabile: X nelle schermate principali (il Kindle non ha il tasto Indietro) | ◐ ○ |
| Importazione di CBZ/CBR/PDF locali da una cartella | ✔ |
| Cartella dei download configurabile; per i nuovi CBZ, titolo e capitolo leggibili con suffissi derivati dagli ID. I percorsi già registrati restano validi | ✔ |
| Navigazione per vignette | ○ zoom su una vignetta con pressione lunga, funzione di KOReader (*Panel zoom*); vignetta per vignetta con plugin di terzi (Comic Panel Zoom, Dynamic Panel Zoom), non inclusa in Tascabile |
| Lettura progressiva pagina per pagina nel lettore nativo | ✗ il lettore apre documenti completi (ADR-003) |

## Dati

| Funzione | Stato |
| --- | --- |
| Libreria, progressi, cronologia (200 voci), impostazioni persistenti | ✔ |
| Migrazioni dello schema, backup giornaliero, ripristino da file corrotto | ✔ |
| Backup completo ripristinabile, esportazione JSON | ✔ |
| Aggiornamenti da GitHub Releases, con conferma, SHA-256 e verifica della versione nel pacchetto | ✔ offline · emulatore (aggiornamenti reali da GitHub fino alla 0.22.1, `RELEASE_STATUS.md`) · ○ Kindle |
| Certificati HTTPS verificati (0.25.0), controlli su indirizzi locali, backup, CBZ e token (0.24.0) | ✔ test · certificati provati nel runtime di KOReader sul PC (CHANGELOG 0.25.0) · ○ Kindle (`SECURITY.md`) |
| Versioni di prova (`0.12.0-alpha.N`) riconosciute dall'aggiornamento; la finale viene dopo le prove (dalla 0.12.0-alpha.1) | ✔ offline · la v0.11.1 non le riconosce (vedi sotto) |
| AniList, MyAnimeList, ComicVine, sincronizzazione tra dispositivi | ✗ fase successiva (non richieste per la v1) |

## Limitazioni residue

1. La prova storica sul Colorsoft copre il download e l'apertura di un capitolo con
   la v0.1.0. Layout, font, icone, simboli, refresh, tempi e memoria delle versioni
   successive (fino alla 0.28.0), comprese le integrazioni con SimpleUI e LibriMela, la coda
   con il Wi-Fi e il riposo veri e la verifica dei certificati, richiedono una verifica sui
   Kindle Colorsoft e Paperwhite.
2. Read Comics Online mostra un errore esplicito quando il sito risponde con una
   verifica Cloudflare. Il client usa il gateway personale se questo offre la fonte nel
   suo registro.
3. La CI del repository pubblico `DarkDragonkz/Tascabile-E-Ink` esegue sintassi,
   luacheck, suite offline e build. La pubblicazione è riservata ai tag di versione.
4. Se durante l'aggiornamento manca la cartella `tascabile.koplugin` ma rimane la
   copia `tascabile.koplugin.old`, chiudi KOReader e rinomina la copia con il nome
   originale prima di riavviare.
5. L'aggiornamento della v0.11.1 (e precedenti) accetta solo tag `vX.Y.Z`: non proponeva la
   v0.12.0-alpha.4. Le versioni stabili dalla 0.12.0 in poi (oggi la 0.28.0) le propone.
6. La patch della Library di SimpleUI (`feat/external-content`) esiste solo in locale e
   non è pubblicata: senza di essa la Library di SimpleUI non mostra le serie.
7. Limiti di sicurezza noti (hash senza firma, controllo del nome host legato al LuaSec di
   KOReader, controllo testuale dei percorsi e altri): `SECURITY.md`.
