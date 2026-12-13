# Design system

Ispirazione: la calma di Apple Books (copertine protagoniste, gerarchia tipografica,
spazi generosi) e la praticità di Paperback (libreria, aggiornamenti, download),
riprogettate per l'E-Ink. Nessun asset, logo o font Apple.

## Stili dell'interfaccia (dalla v0.8.0)

Tre forme tra cui sceglie l'utente in *Altro → Aspetto → Stile* (`ui/style.lua`),
dai mockup del 30/11/2026. Lo stile decide caratteri dei titoli, pulsanti, barra
in basso, copertine e impaginazione di Home e scheda della serie; il tema decide i
colori. Scegliere uno stile applica anche il tema e la vista della libreria
proposti (poi modificabili).

| Stile | Titoli | Pulsanti | Barra in basso | Home | Scheda della serie | Tema proposto |
| --- | --- | --- | --- | --- | --- | --- |
| **A · Mela** (id `libreria`, predefinito) | Noto Serif | arrotondati a pillola | icone ed etichette | "Continua a leggere" a copertine grandi + novità della libreria (o accessi alle fonti) | copertina centrata, un pulsante grande, "Scarica…" e libreria | Mela |
| **B · Scaffale** | Noto Sans Bold | angoli da 8 px | icona su pillola chiara contornata | schede In lettura / Novità / Tutte su griglia a 4 colonne, numero di capitoli nuovi sull'angolo | copertina piccola, etichette, "Continua" + tasti quadrati, capitoli più fitti | Bianco |
| **C · Indice** | Noto Serif, etichette in Droid Sans Mono maiuscolo | squadrati con bordo da 2 px | solo testo sottolineato | blocco "Riprendi", elenchi numerati In lettura / Usciti da poco / Esplora | titolo grande, tabella dei dati (Trama compresa), pulsante nero e due collegamenti | High Contrast |

*Altro → Aspetto → Colori*: **A colori** o **Bianco e nero**. In bianco e nero tutti
i colori dell'interfaccia diventano grigi e anche le copertine vengono convertite in
grigio; sul Paperwhite è l'unica modalità (la voce lo dice). Il test
`tests/test_ui_smoke.lua` controlla che Home, Libreria, Esplora, Altro e scheda della
serie entrino nello schermo per 3 stili × Colorsoft (1264×1680) e Paperwhite
(1072×1448) × colori e bianco e nero, con almeno 3 capitoli nella prima pagina della
scheda.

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

| Ruolo | Mela (predefinito) | Paper | Bianco | High Contrast | Scuro |
| --- | --- | --- | --- | --- | --- |
| Sfondo | `#FFFFFF` | `#EDEDED` | `#FAFAFA` | `#FFFFFF` | `#1E1E1E` |
| Superficie | `#EFEFEF` | `#E0E0E0` | `#ECECEC` | `#EDEDED` | `#2C2C2C` |
| Testo | `#000000` | `#262626` | `#111111` | `#000000` | `#F2F2F2` |
| Testo secondario | `#555555` | `#5C5C5C` | `#4D4D4D` | `#333333` | `#B5B5B5` |
| Accento | `#000000` | `#6F7B62` | `#111111` | `#000000` | `#A7B394` |
| Separatori | `#E2E2E2` | `#BDBDBD` | `#C8C8C8` | `#000000` | `#555555` |

Mela (dalla v0.12.0) usa i colori di LibriMela 4 (`UI.COLOR`), con bordi `#BDBDBD`. Dentro
LibriMela si usa la palette interna `librimela`, aggiornata dai suoi token (`ui/theme.lua`).
**Colore di richiamo** (capitoli nuovi, percentuali, link):
l'arancione di LibriMela `#E8590C` con Mela e Bianco, solo con il rendering a colori; in bianco e
nero resta l'**inchiostro nero** in grassetto. Paper e Scuro usano il loro verde, High Contrast
nessun colore (`Theme.HIGHLIGHTS`).

Dalla v0.8.2 niente tinte calde: il tema Sepia è stato tolto (richiesta dell'utente) e
sfondi, superfici, testi e separatori sono grigi neutri; un test lo controlla.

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

Barra superiore (indietro · titolo · azioni) · barra di navigazione inferiore a 4
sezioni con indicatore dell'attiva · copertina proporzionata 2:3 con segnaposto ·
griglia ed elenco paginati · riga con titolo/sottotitolo/valore/freccia · titolo di
sezione con collegamento · pulsante principale/secondario · etichetta (chip) ·
barra di avanzamento · paginatore · stato vuoto con azione.

## Wireframe

### Home
```text
┌──────────────────────────────────────────┐
│ Tascabile                         🔍   ⚙ │
├──────────────────────────────────────────┤
│ Continua a leggere           Cronologia ›│
│ ┌──────┐   ┌──────┐   ┌──────┐           │
│ │cover │   │cover │   │cover │           │
│ └──────┘   └──────┘   └──────┘           │
│ Berserk    One Piece  Batman             │
│ Capitolo 24 Capitolo 12 Issue 4          │
│ ██████░░   ███░░░░░   ████░░░            │
├──────────────────────────────────────────┤
│ Esplora                                  │
│ Manga in italiano          MangaWorld ›  │
│ Manga in inglese          WeebCentral ›  │
│ Comics in inglese   Read Comics Online ›  │
│ Ultimi aggiornamenti           3 serie ›  │
│ Download                     2 in coda ›  │
│ Gestione delle fonti                   › │
├──────────────────────────────────────────┤
│   ⌂ Home   ▥ Libreria   ◎ Esplora   ⋯ Altro │
└──────────────────────────────────────────┘
```
Tocco su una copertina = riprende il capitolo alla pagina salvata;
pressione lunga = scheda della serie.

### Libreria
```text
│ Libreria                          🔍   ☰ │
│ [Tutti ▾] [Ultima lettura ▾]   12 serie  │
│ ┌────┐ ┌────┐ ┌────┐                     │
│ │    │ │ 3  │ │ +2 │   ← non letti / nuovi │
│ └────┘ └────┘ └────┘                     │
│ Titolo Titolo Titolo                     │
│ Cap. 4 Cap. 9 Issue 2  ████░             │
│ ……                                       │
│            ‹   1 / 3   ›                 │
```
Filtri: tutti, preferiti, in lettura, da leggere, completati, abbandonati, manga,
comics, scaricati, raccolte, fonte. Ordinamenti: titolo, ultima lettura, ultimo
aggiornamento, data di aggiunta, capitoli non letti, fonte. 2 o 3 colonne, griglia o
elenco. Pressione lunga = azioni rapide.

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
│ ‹ Berserk                         ⬇   ⋯ │
│ ┌──────┐ Berserk                         │
│ │cover │ Berserk Max                     │
│ │      │ MIURA Kentaro · Disegni: …      │
│ │      │ In corso · Italiano · MangaWorld│
│ └──────┘ 403 capitoli · agg. 25/07/2026  │
│          [ Continua: Capitolo 24      ]  │
│          [ ✓ In lettura               ]  │
│ Berserk è la storia di Gatsu… (tocca)    │
│ Azione · Avventura · Fantasy · …         │
├──────────────────────────────────────────┤
│ ● Capitolo 386        25/07/2026  In coda│
│ ◐ Capitolo 385        11/07/2026     42% │
│ ✓ Capitolo 384                  Scaricato│
│              ‹  1 / 40  ›                │
```
Stati: ● non letto · ◐ parziale (con %) · ✓ letto · "Scaricato" · "In coda" /
"↓ 12/24" in download · ☐/☑ in selezione multipla. Pagine successive: solo elenco
(più capitoli per pagina). Ordine crescente/decrescente da ⋯.

**Fonte non più disponibile** (MangaDot, tolta il 12/12/2026; nome in `FORMER_NAMES` di
`sources/registry.lua`, e lo stesso vale per una fonte sconosciuta): la riga della fonte dice «MangaDot · non più disponibile», anche in
Home e in Gestisci fonti (il menu del filtro della Libreria elenca solo le fonti attive: il nome
compare solo se quel filtro era già scelto; nel filtro «Fonte» di LibriMela c'è); collegando
un'altra fonte da Gestisci fonti quella diventa la principale e prende il capitolo in corso
(0.39.2; mai indietro, e se il numero manca il capitolo più vicino prima, 0.39.3). Una fonte
tolta non ha «Rendi principale» e non torna principale finché c'è una fonte attiva; le opere
collegate prima si sistemano all'apertura (`settle_gone_works`). «Tolta» per queste regole
vuol dire solo in `FORMER_NAMES` (`Registry.retired`), non «manca per un errore»; quando il capitolo da leggere non è
scaricato il pulsante grande è «Collega una fonte» (corto: in orizzontale sta nella colonna) (apre Gestisci fonti); i capitoli
non scaricati dicono «Non scaricato» (non «Nessun file»: non è una cartella locale);
«Scarica…» non c'è (spento nei pulsanti quadrati di Scaffale); in orizzontale la
riga «MangaDot · non più disponibile» va a capo. Capitoli letti, progressi e capitoli
scaricati restano e si aprono. Aggiornamenti non le salta: una riga «N serie da fonti non
più disponibili» con «Apri».
Il messaggio di «Scarica…» dice di collegare la serie a un'altra fonte da Gestisci fonti
oppure di toglierla dalla Libreria. Dalla 0.39.0 nessuna domanda all'apertura: lo
spostamento automatico su Atsumaru (0.31–0.38) è stato tolto.

### Lettura
Il lettore è quello di KOReader (barre nascoste, menu con tap in alto). Nel menu ☰
compare **Tascabile**: apri Tascabile, capitolo successivo/precedente, conserva il
capitolo nei download, inverti la direzione. "Tascabile: capitolo successivo" è
anche un'azione assegnabile a una gesture (Impostazioni → Gesture).
