# Prossimi passi

Lavori decisi ma non ancora fatti. Le regole dell'utente sono in `AGENTS.md`; cosa guardare nelle
prove sul Kindle in [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md); la storia nel `CHANGELOG.md`.
Nessuna richiesta a LibriMela è aperta (lo storico è in `docs/archivio/LIBRIMELA_API_REQUESTS.md`).

## 1. Matrice dei dispositivi unica

Decisione dell'utente (08/12/2026): Tascabile deve funzionare su **tutti i Kindle Paperwhite** e sul
**Colorsoft**. Oggi le misure non concordano:

| Dove | Colorsoft | Paperwhite |
|---|---|---|
| `scripts/emulatore.sh` (`colorsoft`, `paperwhite`, `paperwhite5`) | 1264×1680 | 1072×1448 e 1236×1648 |
| `scripts/emu-iso.sh` (`device_size`) | 1272×1696 | 1236×1648 (chiamato `paperwhite`) |
| `tests/stubs/koreader.lua` (`S.SCREEN_W/H`) e `docs/DESIGN.md` (test delle schermate) | 1264×1680 | 1072×1448 |
| LibriMela, `tools/emulatore.sh` (valore preso dal `crash.log` del Kindle) | 1272×1696 | — |

Da fare: una tabella sola (nome, risoluzione, colore sì/no, dpi) per PW3/PW4 (1072×1448), PW5
(1236×1648), Paperwhite 2024 e Colorsoft, verificata sulle specifiche o su `frontend/device/kindle`
di KOReader. Poi i due script degli emulatori e lo stub la leggono dalla stessa fonte, e la stessa
tabella va concordata con LibriMela, che ha registrato la stessa incoerenza nel suo
`NEXT_TASKS.md` (punto 4) senza scegliere il valore. Fino ad allora gli script restano come sono.

## 2. Stile «Kindle»: lo fa LibriMela (più avanti)

**Stile Kindle: lo fa LibriMela (più avanti); Tascabile lo segue tramite la UI API, nessuno stile
proprio.** Decisione dell'utente del 13/12/2026: si fa in LibriMela, dopo la pulizia. Dentro
LibriMela, Tascabile segue lo stile e la palette di LibriMela tramite la UI API; fuori da LibriMela
resta Mela. Dalla 0.40.0 Tascabile non ha più stili propri (Scaffale, Indice e i temi sono stati tolti).

Decisione precedente (08/12/2026, superata come sopra): gli stili attuali restano tutti (Mela,
Scaffale, Indice); se ne aggiunge uno, **«Kindle»**, con i colori dell'interfaccia di sistema Amazon: bianco, nero, pochi
grigi, **nessun colore d'accento**. Va anche in LibriMela: i due plugin condividono Mela e Kindle,
quindi conviene definirli una volta sola nella UI API di LibriMela.

Palette scelta dall'utente l'08/12/2026 (variante «B, Kindle morbido»), sulla scala a 16 livelli
di grigio dell'E-Ink:

| Ruolo | Valore |
|---|---|
| Sfondo | `#FFFFFF` |
| Superfici e schede | `#EEEEEE` |
| Separatori e bordi | `#AAAAAA` |
| Binario di barre e segmentati | `#DDDDDD` |
| Testo primario | `#000000` |
| Testo secondario | `#666666` |
| Testo disabilitato | `#999999` |
| Selezione / elemento attivo | `#333333`, con testo bianco |
| Avanzamento | `#333333` su `#DDDDDD` |

Nessun colore d'accento. Sul Colorsoft le **copertine restano a colori** (decisione dell'utente):
in grigio va solo l'interfaccia.

## 3. Accento di Mela solo sul Colorsoft

Decisione dell'utente (08/12/2026): l'arancio di Mela compare solo sugli schermi a colori; in
bianco e nero resta l'**inchiostro nero** in grassetto (confermato dall'utente dopo l'analisi delle
skill: non grigio scuro). **Fatto nella 0.28.1:** il bianco e nero si riconosce in
un solo punto (`Theme.screen_color`/`Theme.use_color` in `ui/theme.lua`), con l'impostazione
`color_mode`, e lo stub dei test può rispondere «bianco e nero» (`S.COLOR = false`). Resta da
provare sul Paperwhite.

## 4. «Segna tutto come letto» senza conferma

Decisione dell'utente (08/12/2026): l'azione è reversibile, quindi **mai** con conferma.
**Fatto nella 0.28.1:** tolta la conferma anche nella Libreria di LibriMela
(oggi `ui/librimela_library.lua`); «Elimina capitoli scaricati» la tiene. LibriMela, che
l'aveva chiesta come T-04, è stata avvisata (08/12/2026).

## 5. Versioni di KOReader supportate

Decisione dell'utente (08/12/2026): le **release stabili degli ultimi 12 mesi**. Da fare: scriverlo
dove oggi c'è solo il riferimento v2026.07.1 (`README.md`). Da valutare un job
di CI che carichi il plugin con KOReader al tag stabile più vecchio e più recente della finestra
(LibriMela ne ha bisogno per i metodi privati che aggancia).

## 6. Altro

- Le segnalazioni private di vulnerabilità sono disattivate nelle impostazioni del repository su
  GitHub: attivarle è una scelta dell'utente (`SECURITY.md` prevede il caso).
- ~~**Limite della cache delle copertine**~~ (decisione dell'utente, 08/12/2026): fatto dopo la
  0.31.0. `Context:trim_covers` chiama `Covers:trim` con **60 MB** (`Covers.MAX_MB`) e tiene sempre
  le copertine delle serie in Libreria e in «Continua a leggere»; parte una volta per sessione, due
  minuti dopo il primo FileManager, e alla fine di un giro di «Ultimi aggiornamenti». Il limite che
  resta è in `KNOWN_LIMITATIONS.md`.
- Nei documenti di LibriMela le richieste T-01…T-07 a Tascabile risultavano ancora aperte dopo la
  0.28.0: da verificare con la sessione di LibriMela (l'avviso del §4 è già stato dato).

## 7. AniList e serie con più fonti

Deciso dall'utente l'08/12/2026, con il mockup approvato:
[Tascabile — mockup AniList e serie con più fonti](https://claude.ai/artifact/5pfYVVrw7EnLjHEBskMA7v)
(sei schermate). Arriva in **una sola release**, con pacchetti di prova intermedi (ZIP della CI,
non release) per le parti più pesanti.

**Stato (08/12/2026):** fatti i punti 1–6 della proposta tecnica (commit `09520f9` e
`2594512`): opere con più fonti, client AniList, motore di sincronizzazione, schermate Tracking,
Gestisci fonti e Altro → AniList, importazione con riepilogo in Libreria; 295 test superati.
Restano: AniList finto in `scripts/fake_gateway.py`, prove nell'emulatore (Colorsoft e
Paperwhite) e la release. (Le rotte QR del gateway non servono più: l'accesso con il codice QR è
stato tolto nella 0.37.5.) I loghi sono sigle su un quadrato colorato (niente marchi dei servizi).
Prova nell'emulatore con l'AniList vero dell'utente (08/12/2026, con il suo permesso e
ripristino): accesso con `anilist.txt`, lettura del capitolo, avanti automatico 125 → 126 e
indietro con conferma 126 → 125; AniList riportato allo stato iniziale (Cap. 125, In lettura).
Restano nelle attività del profilo le due voci dei cambi di capitolo. Non è una prova sul Kindle.

### Regole scelte dall'utente

- **Solo manga**, anche quelli letti fuori dalla Libreria. I comics restano come oggi.
- **Due sensi.** Avanzare è automatico: l'invio parte a fine capitolo (o quando lo segni letto);
  offline resta in coda. **Tornare indietro chiede sempre conferma**, da qualunque parte arrivi:
  «Segna come non letto» sul Kindle, numero più basso su AniList (per esempio rimesso a 0 dal
  telefono), stato che torna indietro (Completato → In lettura, In lettura → Da leggere). Senza
  conferma vince il più avanti e viene rimandato all'altra parte.
- **Rileggere** un capitolo vecchio non cambia niente su AniList.
- **Stati** (In lettura, Da leggere, Completato, Abbandonato, In pausa) nei due sensi, con la
  stessa regola.
- **Lettura da AniList** a ogni apertura di Tascabile con il Wi-Fi acceso.
- **Importazione** dalla lista AniList dei manga «In lettura», «Da leggere» e «In pausa»: Tascabile
  li aggiunge da solo, cercandoli **prima in italiano** (MangaWorld) e poi in inglese
  (WeebCentral); quelli solo in inglese sono segnati come tali.
- **Serie unica con più fonti, come Paperback:** sopra i capitoli i pulsanti delle fonti
  collegate e «+ Gestisci» (aggiungi, togli, rendi principale). Le letture valgono **per numero
  di capitolo** su tutte le fonti. Lo stesso manga già presente su due fonti viene **unito da
  solo** quando ha lo stesso titolo AniList, senza perdere letture (si uniscono, vince il più
  avanti).
- **Sezione «Tracking»** nella scheda della serie, come Paperback: stato del collegamento,
  capitolo sul Kindle e su AniList, «+ Aggiungi» per scegliere a mano il titolo giusto.
- **Loghi** delle fonti e di AniList accanto ai nomi (pulsanti delle fonti, «Gestisci fonti»,
  Tracking), per riconoscerle subito.
- **Accesso ad AniList con il file `anilist.txt`**, importato e cancellato come `gateway.txt`.
  L'accesso con codice QR tramite il Network Gateway è stato tolto nella 0.37.5 (nessun
  gateway aveva le rotte).

### Come farlo (proposta tecnica)

1. **Serie con più fonti.** Un'«opera» raggruppa le voci di libreria delle diverse fonti, con una
   fonte principale (Riprendi, download) e l'id AniList. Le letture si propagano per numero di
   capitolo. Migrazione senza cancellare nulla: ogni serie di oggi diventa un'opera con una sola
   fonte; l'unione automatica fa l'unione delle letture e tiene l'avanzamento più avanti.
2. **Client AniList** (GraphQL su HTTPS, `SaveMediaListEntry` per capitolo e stato). Il codice
   vale un anno, non ha ambiti e dà accesso quasi completo all'account: custodito come il token
   del gateway (mai nei registri né nei backup). Rispettare il limite di richieste al minuto.
3. **Motore di sincronizzazione** con coda persistente: invio a fine capitolo, lettura
   all'apertura, regola «vince il più avanti», conferme per ogni passo indietro.
4. **Collegamento delle serie:** MangaWorld ha già il link AniList nella pagina della serie;
   WeebCentral con ricerca per titolo e correzione a mano dalla sezione Tracking.
5. **Importazione** dalla lista con le priorità sopra e l'avviso in Libreria.
6. **Accesso** con `anilist.txt` (l'accesso QR con il gateway come ponte è stato tolto nella 0.37.5).
7. **Prove:** AniList finto nel gateway di prova (`scripts/fake_gateway.py`), test sui due sensi,
   sulle conferme e sulla migrazione; emulatore su Colorsoft e Paperwhite.

Pacchetti di prova intermedi: dopo il punto 1 (migrazione e unione, la parte più delicata per i
dati), dopo i punti 2–3 (sincronizzazione con `anilist.txt`), poi tutto insieme prima della
release.

### Da decidere strada facendo

- **Loghi:** usare quelli veri dei servizi richiede di verificarne le condizioni d'uso; in
  alternativa l'icona del sito scaricata e messa in cache sul Kindle (non nel repository), in
  grigio sul Paperwhite. Nel mockup sono segnaposto.

## 8. Limiti accettati

Non pianificati; motivazioni in [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) e `SECURITY.md`:
aggiornamenti senza firma oltre lo sha256, DNS che cambia risposta tra controllo e connessione,
aggiornamento interrotto proprio tra le due rinomine (ripristino a mano), download dalle fonti
reali non provati nello sviluppo per scelta del progetto.

Contenuti per adulti: opzione tolta (decisione dell'utente, 0.36.2). Non va rimessa: il «18+» di
atsu.moe è «solo adulti» e MangaWorld ha un sito a parte per i contenuti 18+. Dalla 0.37.1
MangaWorld non ha più un filtro nostro: mostra il sito principale (decisione dell'utente). Atsumaru segue il
«Safe» del sito alla lettera, quindi qualche titolo con tag Hentai o Smut che il sito non segna
`isAdult` può comparire nella ricerca e negli elenchi (scelta accettata).
