---
name: eink-visual-review
description: Giudizio sull'aspetto di un'interfaccia KOReader su e-ink, guardando schermate vere dell'emulatore: gerarchia (cosa si nota per primo), spazi e allineamenti, coerenza fra schermate e fra plugin, tipografia, leggibilità sul Kindle Colorsoft e sul Paperwhite, giorno e notte, bianco e nero, densità, aree di tocco e lampi visibili. Usala quando l'utente chiede un commento, un parere o una critica sull'aspetto («com'è», «è bella?», «cosa stona», «è ordinata?», «si legge bene?»), quando confronta due versioni di una schermata, quando prepara alternative di gusto da mostrare, o insieme a `eink-ux-audit` in un'analisi completa. Non serve per scrivere il codice di colori, misure o refresh: per quello c'è `eink-ui-engineering`.
---

# Giudizio sull'aspetto di un'interfaccia e-ink

Un giudizio estetico utile dice **cosa si vede, perché funziona o stona, e cosa si potrebbe fare**,
con lo screenshot davanti. Su e-ink la bellezza passa dalla leggibilità: testo nero pieno, pochi
elementi, gerarchia chiara, niente che lampeggi senza motivo. Il gusto finale è dell'utente: tu
separi i difetti (si legge male, è incoerente, si tocca male) dalle preferenze (più arioso o più
compatto, più o meno colore) e sulle preferenze fai domande con alternative affiancate.

## Prima di guardare

- **Leggi le decisioni di gusto già prese** (note della sessione, `DECISIONS.md`,
  `docs/03-design-system.md` di LibriMela, `docs/DESIGN.md` di Tascabile, memoria). Non proporre
  il contrario: per esempio uno stile che l'utente ha già visto e scartato.
- **Lavora su schermate vere**, mai su mockup HTML: emulatore con contenuti finti (skill
  `koreader-emulator-testing`), risoluzione del dispositivo dell'utente. Se il plugin ha una
  simulazione del pannello a colori (LibriMela: `COLORSOFT_SIM=1`), usala per le schermate con
  copertine e colori, e dichiara che resta una prova da emulatore.
- **Le serie di screenshot** che servono: ogni schermata principale di giorno; le stesse di notte
  (inversione di KOReader); una versione in grigi per il Paperwhite o per «Resa dei colori» spenta,
  se l'utente ne ha uno o se il plugin la supporta; un foglio o menu aperto sopra una schermata;
  uno stato vuoto (libreria vuota, nessun risultato) e uno pieno (molti titoli, titoli lunghi).

## La rubrica

Per ogni schermata passa queste voci. Scrivi solo quelle dove c'è qualcosa da dire, con lo
screenshot e la zona precisa («riga 2 della griglia», «intestazione»). Dettaglio e domande per
ogni voce: `references/rubrica.md`.

1. **Gerarchia:** in un colpo d'occhio, cosa si nota per primo? È la cosa più importante della
   schermata (di solito: continuare a leggere)? Ci sono due cose che gridano allo stesso volume?
2. **Spazi e allineamenti:** margini uguali ai lati, ritmo verticale regolare, elementi allineati
   a una griglia, niente righe schiacciate o vuoti senza motivo, niente testo tagliato.
3. **Coerenza:** stessa intestazione, stessi pulsanti, stesse icone, stesso modo di dire «indietro»
   e «altro» in tutte le schermate; fra due plugin che convivono, una sola lingua visiva.
4. **Tipografia:** pochi corpi e pesi, con un ruolo ciascuno; titoli lunghi gestiti (a capo o
   puntini, non tagliati a metà parola); numeri allineati; testi secondari ancora leggibili.
5. **Leggibilità e-ink:** testo in nero pieno o grigi scuri, non grigi chiari sottili; colore solo
   dove porta un'informazione; stati con segno e parola, non solo col colore; grigi nella scala a
   16 livelli; niente fondi colorati sotto il testo sul Colorsoft.
6. **Giorno e notte:** di notte l'inversione tiene la gerarchia? Copertine e colori restano
   naturali? Qualche elemento sparisce o diventa troppo forte?
7. **Densità:** quanti elementi per schermata e per riga; si vede abbastanza senza affollare?
   Le copertine hanno dimensioni che si leggono?
8. **Tocco:** si capisce cosa si tocca (bordo, freccia, posizione)? Aree grandi a sufficienza e
   distanti fra loro? Le azioni distruttive sono lontane da quelle frequenti?
9. **Lampi visibili:** ci sono elementi che cambiano spesso (contatori, orologi, barre) e
   costringono a ridisegnare? Aperture e chiusure di fogli lasciano ombre?

## Come scrivere il commento

- **Prima cosa funziona**, poi cosa stona: in due righe per schermata il lettore deve capire se è
  a posto o no.
- **Ogni osservazione ha un perché e uno screenshot.** «L'intestazione sembra più importante del
  libro in corso (corpo 28 contro 22)» vale più di «l'intestazione è troppo grande».
- **Difetto o gusto?** Etichetta ogni osservazione: *difetto* (leggibilità, incoerenza, tocco,
  testo tagliato) o *gusto* (preferenza). I difetti diventano proposte; il gusto diventa domanda.
- **Le domande di gusto** sono brevi, con due o tre alternative in screenshot affiancati
  dall'emulatore. Mai più di tre domande alla volta.
- **Livello della prova:** scrivi sempre se hai guardato il codice, l'emulatore, la simulazione
  Colorsoft o il Kindle. Contrasto dei colori, lampi e ombre veri si giudicano solo sul Kindle.

Quando l'analisi comprende anche l'utilità, il commento va nella sezione «Aspetto» del rapporto
della skill `eink-ux-audit`, con gli stessi numeri di problemi e proposte.
