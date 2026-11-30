# Stato delle funzionalità — v0.5.0 (30/11/2026)

> **Emulatore KOReader (30/11/2026, v0.3.0):** ricerca, catalogo, scheda serie, vai al
> capitolo, download, doppie pagine divise, lettore, fine capitolo e ritorno provati con
> KOReader vero e dati MangaWorld su schermo Colorsoft e Paperwhite. Vedi `docs/TEST.md`.

> **Prova sul Kindle (29/11/2026, v0.1.0):** un capitolo di MangaWorld (One Piece 180)
> è stato scaricato, salvato in CBZ e aperto nel lettore nativo. Le voci sotto restano
> "○" finché non vengono provate una per una; le novità della v0.2.0 non sono ancora
> state provate sul dispositivo.

Legenda: **✔ testato** (test automatici reali) · **◐ simulato** (UI con stub, logica
reale) · **○ da provare sul Kindle** · **✗ non disponibile** (con motivo).
Nessuna voce è stata provata sul dispositivo: tutto ciò che riguarda schermo, Wi-Fi e
lettore reale è almeno "○".

## Fonti

| Fonte | Catalogo | Ricerca | Scheda | Capitoli | Pagine | Dal Kindle |
| --- | --- | --- | --- | --- | --- | --- |
| MangaWorld (IT) | ✔ ultimi capitoli, più letti, più votati, nuove aggiunte · filtri stato/tipologia/genere/ordine | ✔ | ✔ | ✔ volumi e capitoli | ✔ | ○ (sito raggiungibile da client HTTP semplice il 28/11) |
| WeebCentral (EN) | ✔ ultimi aggiornamenti, popolari, più seguiti, recenti · filtri | ✔ | ✔ | ✔ | ✔ | ○ (raggiungibile il 28/11) |
| Read Comics Online (EN) | ✔ parser | ✔ parser | ✔ parser | ✔ parser (annual, varianti) | ✔ parser | ✗ diretta: **verifica Cloudflare** su ogni pagina HTML (errore esplicito) · ○ tramite il Network Gateway dell'utente (v0.4.0, `docs/GATEWAY.md`): client pronto, fonte da aggiungere al registro del server |
| BatCave (EN) | ✔ ultimi aggiornamenti, più votati (parser su pagine reali 27/10/2026) | ✔ | ✔ editore, anno, autori, generi | ✔ dal JSON `window.__DATA__` | ✔ API del lettore (37 pagine) | ✔ elenchi, scheda e capitoli tramite il gateway reale (emulatore 30/11/2026) · ✔ immagini e copertine tramite la rotta immagini del gateway (v0.6.0): capitolo aperto nell'emulatore con il gateway reale aggiornato (30/11/2026) · ○ Kindle vero |

## Interfaccia

| Funzione | Stato |
| --- | --- |
| Voce "Tascabile" nel menu ☰ (FileManager e lettore), azioni per gesture | ◐ ○ |
| Barra superiore + barra inferiore Home/Libreria/Esplora/Altro, pile indipendenti | ◐ |
| Home: Continua a leggere (dati reali, offline) con copertina, capitolo, avanzamento, ripresa | ◐ |
| Home: accessi a manga IT, manga EN, comics EN, aggiornamenti, download, fonti | ◐ |
| Libreria: griglia 2/3 colonne o elenco, filtri (preferiti, 4 stati, manga, comics, scaricati, raccolte, fonte), 6 ordinamenti | ✔ logica · ◐ UI |
| Raccolte personalizzate (crea, elimina, assegna) | ✔ logica · ◐ UI |
| Esplora: ricerca globale raggruppata per fonte o su una fonte, cataloghi, filtri, paginazione, errori | ◐ |
| Scheda serie: metadati, inizia/continua, libreria, stato, preferiti, raccolte, scarica (5/10/non letti/tutti/selezione), aggiorna, segna letto, ordine, QR del riferimento alla fonte | ◐ |
| Stati dei capitoli: letto, non letto, parziale, scaricato, in coda, in download; selezione multipla | ◐ |
| Temi Paper, Sepia, High Contrast, Scuro (non toccano le tavole) | ✔ contrasto · ○ resa |
| Paginazione senza scorrimento, refresh completo configurabile, copertine raggruppate | ◐ ○ |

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
| Doppie pagine divise al download (manga: prima la destra), con ripiego sull'immagine intera | ✔ logica (backend immagini finto) · ○ decodifica e JPEG reali di KOReader |
| Modalità notte di KOReader: tema Scuro pre-invertito, icone senza riquadri | ✔ colori · ○ resa |
| Download singolo e multiplo, coda persistente, pausa, ripresa (anche dopo riavvio), annullamento, nuovo tentativo | ✔ |
| Verifica d'integrità CBZ (CRC di ogni pagina), limiti di dimensione, spazio libero minimo | ✔ |
| Eliminazione dei CBZ con conservazione dei progressi: singola (pressione lunga), già letti, tutti, selezione (scheda serie), già letti in tutte le serie (Download, Altro) | ✔ logica · ◐ UI |
| Uscita da Tascabile: X nelle schermate principali (il Kindle non ha il tasto Indietro) | ◐ ○ |
| Importazione di CBZ/CBR/PDF locali da una cartella | ✔ |
| Cartella dei download configurabile; struttura `Manga/<Titolo>/Capitolo 001.cbz` | ✔ |
| Navigazione per vignette | ○ zoom su una vignetta con pressione lunga, funzione di KOReader (*Panel zoom*); vignetta per vignetta con plugin di terzi (Comic Panel Zoom, Dynamic Panel Zoom), non inclusa in Tascabile |
| Lettura progressiva pagina per pagina nel lettore nativo | ✗ il lettore apre documenti completi (ADR-003) |

## Dati

| Funzione | Stato |
| --- | --- |
| Libreria, progressi, cronologia (200 voci), impostazioni persistenti | ✔ |
| Migrazioni dello schema, backup giornaliero, ripristino da file corrotto | ✔ |
| Backup completo ripristinabile, esportazione JSON | ✔ |
| AniList, MyAnimeList, ComicVine, sincronizzazione tra dispositivi | ✗ fase successiva (non richieste per la v1) |

## Limitazioni residue

1. Nessuna prova sul Kindle Colorsoft: layout, font, simboli, tempi e memoria sono
   stimati. È il prossimo passo (Fase 8).
2. Read Comics Online non utilizzabile dal Kindle finché il sito mantiene la verifica
   Cloudflare.
3. CI su GitHub Actions dal 30/11/2026 (repository pubblico `DarkDragonkz/Tascabile-E-Ink`).
4. Le icone SVG e alcuni simboli dipendono dal renderer di KOReader: da verificare.
5. Aggiornamenti dal Kindle da GitHub Releases (v0.7.0): controllo automatico una
   volta al giorno e installazione con conferma, dopo la verifica dello SHA-256.
