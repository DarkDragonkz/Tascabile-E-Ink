# Design system

Ispirazione: la calma di Apple Books (copertine protagoniste, gerarchia tipografica,
spazi generosi) e la praticità di Paperback (libreria, aggiornamenti, download),
riprogettate per l'E-Ink. Nessun asset, logo o font Apple.

## Stile dell'interfaccia: Mela (dalla 0.40.0 l'unico)

Tascabile si usa dentro LibriMela 4 e ha il suo aspetto: lo stile **Mela** (`ui/style.lua`,
id `libreria` senza LibriMela e `librimela` dentro, dove i caratteri vengono dai suoi token).
Titoli Noto Serif, pulsanti a pillola, gruppi arrotondati, copertine con un bordo grigio
sottile. Dalla 0.40.0 (decisione dell'utente del 13/12/2026) non ci sono più gli stili
Scaffale e Indice (0.8.0–0.39), né Home, Libreria e Cronologia proprie: sono quelle di
LibriMela. Uno stile o un tema salvati prima restano nelle impostazioni e si leggono come Mela.

Senza LibriMela attivo Tascabile si apre su Esplora e Altro, con la barra in basso a due voci
e la riga «Per Libreria e Cronologia attiva LibriMela».

Esplora (0.44.0, mockup «D2»): in cima le fonti come schede (quella scelta è nera, «+N» i
capitoli nuovi che arrivano da lì; toccando la scheda già scelta si apre la pagina della fonte),
la ricerca in tutte le fonti, «Le tue serie qui» (copertine delle serie che segui in quella
fonte, prima quelle con capitoli nuovi; «Novità ›» a destra) e «Cataloghi di …» a riquadri.
Niente bianco in fondo: l'altezza che avanza va alle copertine (2:3; più basse diventano anche
più strette, e ne stanno di più) e poi ai riquadri. Con 4 o più fonti le schede sono su due
righe, basse, con l'iniziale accanto al nome.

*Altro → Aspetto → Colori*: **A colori** o **Bianco e nero**. In bianco e nero tutti
i colori dell'interfaccia diventano grigi e anche le copertine vengono convertite in
grigio; sul Paperwhite è l'unica modalità (la voce lo dice). Il test
`tests/test_ui_smoke.lua` controlla che Esplora, Altro e scheda della serie entrino nello
schermo su Colorsoft (1264×1680) e Paperwhite (1072×1448) × colori e bianco e nero, con
almeno 3 capitoli nella pagina d'apertura della scheda.

In orizzontale (dalla 0.14–0.19) le schermate hanno un layout proprio: Esplora a due colonne,
scheda della serie affiancata, griglie a 4 colonne (test «UI: in orizzontale…»).

## Principi E-Ink

- **Niente movimento:** nessuna animazione, carosello automatico o scorrimento
  inerziale. Tutto è **paginato** (swipe orizzontale o frecce `‹ 2 / 7 ›`; i tasti
  pagina del dispositivo, se presenti, funzionano allo stesso modo).
- **Refresh controllato:** aggiornamenti parziali ("ui"/"partial"); un refresh completo
  ogni N cambi di pagina (predefinito 6, impostabile 1/3/6/10/mai) per pulire il
  ghosting. Le copertine che arrivano in ritardo producono un solo refresh raggruppato.
- **Niente ombre, trasparenze, sfocature.** Angoli leggermente arrotondati (8 px
  nominali), separatori sottili.
- **Testo sempre in grigi pieni** (anche sul Colorsoft): i glifi colorati sul Kaleido
  perdono nitidezza. Il colore è usato per sfondi, accento, barre di avanzamento e
  copertine.
- **Aree di tocco ampie:** righe da 52–64 dp nominali (≈ 110–135 px sul Colorsoft),
  pulsanti da 44 dp.
- **Le tavole non vengono mai toccate:** i temi riguardano solo l'interfaccia di
  Tascabile; il lettore di KOReader mostra le immagini originali.

## Regole aggiunte nella v0.10.0

- **Una pagina sola, niente barra delle pagine** (`C.paged`): lo spazio va al contenuto.
- **Stati con segno e parola**, mai solo col colore: ✓ letto, ◐ iniziato con %, ● nuovo,
  ○ non letto; a destra «Scaricato», «In coda», «↓ in download», «Errore».
- **Segni sulle copertine** solo per novità (in alto) e disponibilità offline (in basso a
  sinistra): non si sovrappongono. La posizione di lettura è scritta nella didascalia
  («Cap. 181 · 10%»), non mostrata come barra della serie.
- **Un'azione principale per schermata**; le operazioni secondarie e distruttive stanno nel
  menu «…», sempre con conferma.
- **Righe per pagina misurate** sui widget veri; un titolo di sezione non resta mai da solo
  in fondo a una pagina.

## Palette

| Ruolo | Mela |
| --- | --- |
| Sfondo | `#FFFFFF` |
| Superficie | `#EFEFEF` |
| Testo | `#000000` |
| Testo secondario | `#555555` |
| Accento | `#000000` |
| Separatori | `#E2E2E2` |

Mela (dalla v0.12.0) usa i colori di LibriMela 4 (`UI.COLOR`), con bordi `#BDBDBD`. Dentro
LibriMela si usa la palette interna `librimela`, aggiornata dai suoi token (`ui/theme.lua`).
**Colore di richiamo** (capitoli nuovi, percentuali, link): l'arancione di LibriMela
`#C2410C` (dalla 0.48.0; prima `#E8590C`), solo con il rendering a colori; in bianco e nero resta l'**inchiostro nero** in
grassetto (`Theme.HIGHLIGHTS`). I temi Paper, Bianco, High Contrast e Scuro sono stati tolti
nella 0.40.0. In modalità notte lo schermo inverte la palette chiara (l'inversione di
KOReader, come in LibriMela); solo il colore di richiamo si dipinge già invertito.

Su schermi in bianco e nero (o con il rendering a colori disattivato in KOReader)
ogni colore è convertito nella sua luminanza (BT.601), quindi gli stessi temi
funzionano ovunque. I test verificano che il contrasto (WCAG) sia ≥ 7:1 per il testo,
≥ 4,5:1 per il testo secondario, ≥ 3:1 per i pulsanti principali.
La resa reale dei toni sul Kaleido va valutata sul dispositivo (Fase 8).

## Tipografia

Noto Sans di KOReader (con i fallback di KOReader per i simboli). Scala nominale:
titolo schermata 26, titolo sezione 22, titolo serie 22, riga 19, testo 15–17,
didascalie 13–14 (KOReader le scala in base allo schermo).

## Componenti (`tascabile/ui/components.lua`)

Barra superiore (indietro · titolo · azioni) · barra di navigazione inferiore (senza
LibriMela: Esplora e Altro) · copertina proporzionata 2:3 con segnaposto ·
griglia ed elenco paginati · riga con titolo/sottotitolo/valore/freccia · titolo di
sezione con collegamento · pulsante principale/secondario · etichetta (chip) ·
barra di avanzamento · paginatore · stato vuoto con azione.

## Wireframe

### Esplora → fonte → catalogo
```text
│ Esplora                              🔍 │      │ MangaWorld                  🔍 │
│ [🔍 Cerca titoli                     ]  │      │ Italiano · Manga, manhwa…      │
│ Cerca in              Tutte le fonti ›  │ ──►  │ Cataloghi                      │
│ Fonti                                   │      │ Ultimi capitoli              › │
│ MangaWorld                           ›  │      │ Più letti                    › │
│ WeebCentral                          ›  │      │ Più votati                   › │
│ Read Comics Online · ⚠ accesso limitato ›│     │ Cerca in MangaWorld          › │
```
La ricerca globale mostra i risultati raggruppati per fonte; ogni gruppo ha il suo
stato (in corso, errore esplicito, nessun risultato) e "Tutti ›" per la lista completa.

Contenuti per adulti: opzione tolta (decisione dell'utente, 0.36.2). «Gestione delle fonti» non
ha interruttori né conferme per adulti; ogni fonte mostra quello che mostra il suo sito in modalità
normale. Atsumaru
è sempre come «Safe» sul sito (elenchi senza `adult`, ricerca con `isAdult:=false`, nessun filtro
nostro sui tag): un titolo Hentai o Smut che il sito non segna 18+ può comparire, negli elenchi e
nella ricerca. MangaWorld mostra tutto il sito principale, senza filtri nostri: i contenuti per
adulti di MangaWorld sono su un sito a parte che Tascabile non usa (decisione dell'utente,
0.37.1; il genere «Adulti» del sito principale sono manga maturi come Gantz o Elfen Lied). I
Generi dei filtri sono quelli del modulo del sito. WeebCentral chiede sempre `adult=False` (il
filtro del sito stesso), anche per gli «Ultimi aggiornamenti» (dalla ricerca del sito). Le serie
18+ già in Libreria restano.

Copertine: sempre con le loro proporzioni, adattate al riquadro e centrate, mai stirate. Da una
fonte si prende la copertina verticale quando c'è (Atsumaru: `mediumImage`/`posterMedium`, 2:3,
360×540, anche nella scheda, nella Libreria e in «Continua»; la `small` del sito è un quadrato
ritagliato, la grande pesa circa 10 volte tanto). Il «18+» di atsu.moe mostra solo titoli per adulti: per questo non si copia.

### Scheda della serie
```text
│ ‹ Libreria            MANGAWORLD +1 ⌄  ⋯ │
│ ┌──────┐ One Piece                       │
│ │cover │ ODA Eiichiro · In corso · Azione│
│ │      │ 1.204     15%      2            │
│ │      │ CAPITOLI  LETTO    NUOVI        │
│ └──────┘ [ Continua · Cap. 181        ]  │
│ ──────────────────────────────────────── │
│ trama, tre righe…      Trama e dettagli ›│
│ ■ CAPITOLI ⌄    1 errore ›   (Vai al n.…)│
├──────────────────────────────────────────┤
│ 181  Capitolo 181            SCARICATO ⋯ │
│ 180  Capitolo 180               ONLINE ⋯ │
│ Capitoli 181–177 di 1.204    |‹ ‹ › ›|   │
```
Dalla 0.48.0 (T-2, T-3): righe da giornale con lo stato a parole (SCARICATO, ONLINE, IN CODA,
ERRORE, NUOVO, «IN LETTURA · 34%»); si apre alla pagina del capitolo in lettura; la parte alta
solo in quella pagina, nelle altre resta il titolo. «CAPITOLI ⌄»: ordine e filtro; il nome della
fonte: fonti collegate e Tracking; «⋯» della riga: azioni del capitolo, come il tocco lungo.

### Attese, «⋯» e pagine (0.48.0)
- **Attese di rete** (X-2): `C.wait_state` (scheda: che cosa, fonte e pagina, barra se il totale è
  noto, altrimenti «In attesa della rete… da N s») o `C.wait_line` (sopra un contenuto che arriva a
  pezzi), sempre con «Annulla». I secondi: `App:tick_wait`, solo quella riga.
- **Pagina in arrivo** (0.49.0): leggendo mentre scarica, `Sheet.wait` sul segnaposto con pagine
  arrivate e barra; si chiude da sola. «Torna indietro», non «Annulla»: il download prosegue.
- **«⋯»** (X-4): dove c'è un tocco lungo, `C.more_tap` (44) apre le stesse azioni. Un'area dentro
  un'altra risponde solo se il dito è sopra (`Tap:touched`).
- **Pagine** (X-6): `App:turn_page` gira col dito ogni schermata con `page`/`pages`; le frecce restano.

**Fonte non più disponibile** (MangaDot, tolta il 12/12/2026; nome in `FORMER_NAMES` di
`sources/registry.lua`, e lo stesso vale per una fonte sconosciuta): la riga della fonte dice «MangaDot · non più disponibile», anche in
Gestisci fonti (nel filtro «Fonte» della Libreria di LibriMela c'è); collegando
un'altra fonte da Gestisci fonti quella diventa la principale e prende il capitolo in corso
(0.39.2; mai indietro, e se il numero manca il capitolo più vicino prima, 0.39.3). Una fonte
tolta non ha «Rendi principale» e non torna principale finché c'è una fonte attiva; le opere
collegate prima si sistemano all'apertura (`settle_gone_works`). «Tolta» per queste regole
vuol dire solo in `FORMER_NAMES` (`Registry.retired`), non «manca per un errore»; quando il capitolo da leggere non è
scaricato il pulsante grande è «Collega una fonte» (corto: in orizzontale sta nella colonna) (apre Gestisci fonti); i capitoli
non scaricati dicono «Non scaricato» (non «Nessun file»: non è una cartella locale);
«Scarica…» non c'è; in orizzontale la
riga «MangaDot · non più disponibile» va a capo. Capitoli letti, progressi e capitoli
scaricati restano e si aprono. Aggiornamenti non le salta: una riga «N serie da fonti non
più disponibili» con «Apri».

**Fonte non caricata** (0.40.0: il suo file è guasto o non si carica, ma la fonte
esiste): la riga dice «WeebCentral · non caricata» con il nome giusto, il pulsante grande è
«Fonte non caricata» e il messaggio dice di riavviare KOReader (niente invito a scollegare). I
download in coda di quella fonte aspettano e ripartono da soli al riavvio con la fonte di nuovo
caricata; «Continua a leggere» non la sostituisce con un'altra fonte dell'opera.
Il messaggio di «Scarica…» dice di collegare la serie a un'altra fonte da Gestisci fonti
oppure di toglierla dalla Libreria. Dalla 0.39.0 nessuna domanda all'apertura: lo
spostamento automatico su Atsumaru (0.31–0.38) è stato tolto.

### Lettura
Il lettore è quello di KOReader (barre nascoste, menu con tap in alto). Nel menu ☰
compare **Tascabile**: apri Tascabile, capitolo successivo/precedente, conserva il
capitolo nei download, inverti la direzione. "Tascabile: capitolo successivo" è
anche un'azione assegnabile a una gesture (Impostazioni → Gesture).
