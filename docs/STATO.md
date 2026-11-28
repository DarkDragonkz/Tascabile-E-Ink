# Stato delle funzionalità — v0.1.0 (28/11/2026)

Legenda: **✔ testato** (test automatici reali) · **◐ simulato** (UI con stub, logica
reale) · **○ da provare sul Kindle** · **✗ non disponibile** (con motivo).
Nessuna voce è stata provata sul dispositivo: tutto ciò che riguarda schermo, Wi-Fi e
lettore reale è almeno "○".

## Fonti

| Fonte | Catalogo | Ricerca | Scheda | Capitoli | Pagine | Dal Kindle |
| --- | --- | --- | --- | --- | --- | --- |
| MangaWorld (IT) | ✔ ultimi capitoli, più letti, più votati, nuove aggiunte · filtri stato/tipologia/genere/ordine | ✔ | ✔ | ✔ volumi e capitoli | ✔ | ○ (sito raggiungibile da client HTTP semplice il 28/11) |
| WeebCentral (EN) | ✔ ultimi aggiornamenti, popolari, più seguiti, recenti · filtri | ✔ | ✔ | ✔ | ✔ | ○ (raggiungibile il 28/11) |
| Read Comics Online (EN) | ✔ parser | ✔ parser | ✔ parser | ✔ parser (annual, varianti) | ✔ parser | ✗ **verifica Cloudflare** su ogni pagina HTML: errore esplicito, nessun aggiramento |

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
| Capitolo successivo/precedente dal menu del lettore | ◐ ○ |
| Download singolo e multiplo, coda persistente, pausa, ripresa (anche dopo riavvio), annullamento, nuovo tentativo | ✔ |
| Verifica d'integrità CBZ (CRC di ogni pagina), limiti di dimensione, spazio libero minimo | ✔ |
| Eliminazione dei CBZ con conservazione dei progressi | ✔ |
| Importazione di CBZ/CBR/PDF locali da una cartella | ✔ |
| Cartella dei download configurabile; struttura `Manga/<Titolo>/Capitolo 001.cbz` | ✔ |
| Navigazione per vignette | ✗ KOReader non la offre per i CBZ |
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
3. La CI non è ancora stata eseguita (repository solo locale).
4. Le icone SVG e alcuni simboli dipendono dal renderer di KOReader: da verificare.
5. Aggiornamenti: solo manuali da GitHub Releases (nessun codice scaricato ed eseguito
   automaticamente).
