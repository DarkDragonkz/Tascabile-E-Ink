# Revisione visiva · design «Mela»

Data: 07/12/2026. Screenshot dall'emulatore al 50%, in `ui-audit/` (`before/`, `after/`, `comparisons/`).
Esclusi gli screenshot con percorsi del computer (Altro, Download).

## Confronti prima/dopo (dentro LibriMela)

| Schermata | Confronto | Cosa cambia |
|---|---|---|
| Esplora | `comparisons/lm-esplora.png` | Titolo grande serif, sezioni in un controllo segmentato, ricerca a capsula grigia, fonti in un gruppo arrotondato |
| Scheda serie | `comparisons/lm-serie.png` | Copertina con titolo, azione principale nera e tre azioni grigie a fianco; trama in due righe (un tocco la apre); filtri a capsula; 4 capitoli in prima pagina |
| Novità | `comparisons/lm-novita.png` | Stato in grigio sotto il titolo, serie in un gruppo |

## Solo dopo

`after/`: fonte, catalogo, ricerca, Home autonoma, Paperwhite (Home e serie), notte, LibriMela
alpha.11, SimpleUI (stile invariato).

## Coerenza con LibriMela

- Colori: quelli di `UI.COLOR` di LibriMela 4 (nero, #555555, #EFEFEF, #BDBDBD, #E2E2E2).
- Pulsanti tondi da 48 con anello grigio, come in LibriMela; azione principale nera a capsula.
- Gruppi: raggio 12 e filo #E2E2E2. LibriMela usa raggio 22 per le schede grandi: differenza voluta
  per le righe dense di Tascabile, da riallineare se LibriMela espone i suoi widget.

## Resta diverso (vedi `NEXT_TASKS.md`)

- Conferme, campi di testo, trama e QR: widget nativi di KOReader.
- Barra delle pagine con «‹ › « »» testuali.
- Stati dei capitoli come simboli di testo (● ○ ✓).
- Risultati della ricerca: titoli di sezione serif, non gruppi.
