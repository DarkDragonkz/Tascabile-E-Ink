# Rubrica dell'aspetto: domande per voce

Usala come lista da passare schermata per schermata. I numeri sono indicativi per uno schermo
Kindle da 300 ppi (Paperwhite, Colorsoft); le misure nel codice sono in unità logiche
(`Screen:scaleBySize`).

## 1. Gerarchia

- Coprendo tutto tranne il primo elemento che si nota: è quello giusto?
- Quanti livelli di importanza ci sono (titolo, sezione, riga, dettaglio)? Più di quattro
  confondono; meno di tre appiattiscono.
- Il colore (accento) è usato per l'elemento più importante o è sparso un po' ovunque?
- Le etichette di sezione sono più deboli del contenuto che introducono?

## 2. Spazi e allineamenti

- Margini laterali uguali in tutte le schermate dello stesso plugin?
- Lo spazio fra sezioni è maggiore di quello fra righe della stessa sezione (raggruppamento)?
- Bordi sinistri di titoli, righe e pulsanti sulla stessa linea?
- Testi tagliati, sovrapposti o che vanno a capo male con titoli lunghi o in orizzontale?
- La parte bassa dello schermo è usata o resta vuota per una pagina corta?

## 3. Coerenza

- Intestazione: stessa altezza, stessa posizione per titolo, indietro e menu?
- Pulsanti: stessa forma per la stessa importanza (principale, secondario, distruttivo)?
- Icone: stesso stile e stesso significato ovunque (la stessa icona non fa due cose)?
- Righe di elenco: stessa struttura (copertina, titolo, sottotitolo, stato) fra Libreria,
  Cronologia, Esplora, risultati di ricerca?
- Fra plugin che convivono: si capisce di essere ancora nella stessa app?

## 4. Tipografia

- Quanti corpi diversi su una schermata? (Oltre 4–5 è rumore.)
- Il grassetto è riservato a titoli e stato, o è usato anche per riempire?
- Testo secondario: grigio scuro leggibile, non grigio chiaro a corpo piccolo.
- Numeri (pagine, percentuali, capitoli) in cifre allineate e con l'unità chiara.
- Maiuscole: coerenti (frase o titolo) in tutte le etichette.

## 5. Leggibilità e-ink e colore

- Testo sempre nero o grigio scuro, anche sul Colorsoft (i glifi colorati perdono nitidezza).
- Colore solo dove dice qualcosa: avanzamento, novità, stato, grafici, copertine.
- Ogni stato ha anche un segno o una parola (✓, «nuovo», «scaricato»): in bianco e nero il colore
  sparisce.
- Grigi su multipli di `0x11` (scala a 16 livelli): grigi fuori scala si vedono retinati.
- Linee sottili (1 px) grigio chiaro: sul Kindle spariscono o tremano.
- Sul Colorsoft i colori sono spenti e più scuri rispetto al PC: un arancio vivo sul monitor è
  marrone sul pannello. Giudica con la simulazione o chiedi una prova sul Kindle.

## 6. Giorno e notte

- In notte (inversione) le copertine e i colori sono ridipinti in modo da restare naturali?
- I grigi chiari di giorno diventano grigi scuri di notte: la gerarchia resta la stessa?
- Fondi bianchi grandi di giorno diventano neri pieni: ci sono zone che di notte sembrano buchi?

## 7. Densità

- Quanti elementi toccabili per schermata? Una Home con più di ~8 blocchi distinti si legge male.
- Copertine: abbastanza grandi da riconoscerle (indicativamente almeno 1/4–1/5 della larghezza
  in una griglia)?
- Elenchi: righe abbastanza alte per il tocco (~48–64 unità) senza sprecare pagine.

## 8. Tocco

- Cosa è toccabile ha un segno (bordo, freccia, posizione da pulsante)? Cosa non lo è, non lo
  sembra?
- Aree di tocco almeno ~44 unità, con spazio fra l'una e l'altra.
- Le azioni che cancellano sono lontane dal pollice e dalle azioni frequenti.

## 9. Lampi visibili

- Elementi che si aggiornano da soli (orologio, batteria, contatori di download) costringono a
  ridisegnare spesso?
- Un foglio che si chiude lascia l'ombra di sé? (Dal codice: che ridisegno chiede la chiusura.)
- Un cambio pagina di un elenco con copertine lampeggia ogni volta?

## Modello di commento per schermata

```
### Home (giorno) — shot: 01-home-giorno.png
Funziona: il libro in corso è la prima cosa che si vede; margini regolari.
Stona:
- [difetto] Titolo lungo tagliato a metà parola nella riga «Continua» (U-21).
- [gusto] Il blocco statistiche pesa quanto il libro in corso: più piccolo o più in basso? (D-3)
Notte: tiene; l'accento diventa troppo chiaro sul nero (da vedere sul Kindle).
Prova: emulatore 1272×1696, simulazione Colorsoft accesa.
```
