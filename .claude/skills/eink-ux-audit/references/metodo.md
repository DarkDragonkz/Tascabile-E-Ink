# Metodo: conteggi, costi, lista di controllo, gravità, modelli

## §1. Come si contano i tocchi

- **Punto di partenza dichiarato.** Ogni percorso parte da un posto preciso: «Home aperta»,
  «dentro un libro, pagina qualsiasi», «schermata del capitolo». Non sommare percorsi con
  partenze diverse.
- **Un tocco** = un'azione volontaria: tocco, tocco lungo, scorrimento che cambia pagina,
  pulsante fisico. Il tasto «indietro» o la X contano come tocchi.
- **Scorrimento per cercare** (pagine di un elenco prima di trovare la voce): contalo a parte
  come «+N pagine», con N tipico per una libreria normale (dichiara quanti elementi supponi).
- **Digitazione** = una voce a parte («digita il titolo»), non un tocco per lettera.
- **Attese:** segna «rete» (download, ricerca online) e «disco» (apertura libro, scansione) dove
  ci sono. Non inventare tempi: dici solo che c'è un'attesa e se si vede un segno di vita.
- **Gesti non predefiniti** (scorciatoie che l'utente deve impostare da solo) non valgono come
  percorso normale: indicali come «possibile, se impostato».
- Il **percorso conosciuto** è quello che si vede sullo schermo senza leggere la documentazione.
  Se una strada più breve esiste solo nascosta, è un problema (cosa utile nascosta), non il
  percorso di riferimento.

## §2. Costo dei ridisegni e dei lampi

Leggi nel codice cosa chiede ogni passo: `UIManager:setDirty(widget, tipo, regione, dither)` e
gli helper del plugin che lo avvolgono (in LibriMela `UI.refresh`, in Tascabile `App:refresh`).

| Tipo chiesto | Cosa vede l'utente (Kindle) | Peso nel conteggio |
|---|---|---|
| `ui`, `fast`, `a2` | ridisegno senza lampo, a volte un po' di ombra residua | 0 lampi |
| `partial` | come `ui`; conta verso il «pieno» periodico di KOReader | 0 lampi, ma avvicina un pieno |
| `flashui` | un lampo breve sulla zona ridisegnata | 1 lampo |
| `full` | un lampo su tutto lo schermo | 1 lampo pieno |
| waveform a colori (Colorsoft) | lampo più lungo e visibile | 1 lampo a colori |

Per ogni compito riporta: tocchi, lampi (e di che tipo), attese. Un lampo all'apertura di una
schermata nuova è normale (toglie l'ombra residua); un lampo a ogni cambio di filtro, a ogni
spunta o a ogni cambio pagina di un elenco va segnalato.

Quello che leggi nel codice è ciò che viene *chiesto*: KOReader e il driver del Kindle possono
promuovere o unire i ridisegni. Scrivi «il codice chiede un `full`» e lascia il giudizio finale al
Kindle. Nell'emulatore i lampi non si vedono.

## §3. Lista di controllo dei problemi

Passa ogni schermata e ogni percorso sotto queste domande. Nota solo quelle che trovano un
problema reale, con il posto preciso.

**Ripetizioni**
- La stessa impostazione o azione è in due posti con nomi diversi?
- Due schermate mostrano quasi le stesse cose (stessi titoli, stessi dati) con piccole
  differenze che l'utente deve ricordare?
- Un'informazione è ripetuta sulla stessa schermata (titolo in alto e di nuovo nella riga)?

**Cose inutili o fuori posto**
- Una voce in posizione di rilievo (prima riga, pulsante grande, Home) che si usa di rado?
- Un'impostazione che non cambia niente di visibile, o che ha un solo valore sensato?
- Spiegazioni che occupano spazio a ogni apertura e servono una volta sola?

**Cose frequenti nascoste**
- Un compito quotidiano sta a tre o più tocchi, o dentro un menu «Altro», o solo in un tocco
  lungo o in un gesto?
- Un pulsante esiste ma non sembra toccabile (niente bordo, niente freccia, testo grigio)?

**Profondità e strade**
- Più di due livelli di menu per una cosa che si fa ogni settimana?
- Un foglio che apre un altro foglio che apre una finestra?
- «Indietro» porta dove ci si aspetta (la schermata da cui si è venuti)? La X e il tasto
  indietro fanno la stessa cosa? Si può perdere il punto nell'elenco tornando indietro?

**Testi**
- Il nome della voce dice cosa succede quando la tocchi (verbo, oggetto)?
- Lo stesso concetto ha due nomi (es. «Scaricati» e «Sul dispositivo»)?
- Messaggi di errore che non dicono cosa fare dopo?
- Parole tecniche o in inglese dove c'è una parola comune?

**Passaggi e conferme**
- Una conferma dove l'azione è innocua e si può annullare? (Su e-ink ogni finestra in più
  costa un ridisegno.)
- Manca una conferma dove si cancellano file dal dispositivo?
- Un passaggio intermedio che ha una sola scelta sensata, che si potrebbe saltare?
- Dopo un'azione, l'utente deve tornare indietro a mano per vedere il risultato?

**Stato e attese**
- Si capisce cosa è scaricato, letto, nuovo, in corso, anche in bianco e nero (segno o parola,
  non solo colore)?
- Durante un'attesa di rete c'è un segno di vita? Se la rete manca, il messaggio lo dice?

**Tocco su e-ink**
- Aree di tocco piccole o troppo vicine (pulsanti sotto ~44 unità, righe sotto ~48)?
- Azioni distruttive vicine ad azioni frequenti?

## §4. Gravità nell'uso quotidiano

| Gravità | Significato | Esempio |
|---|---|---|
| **Alta** | rallenta o confonde un compito di ogni giorno, o rischia di perdere dati | riprendere la lettura richiede 4 tocchi e un lampo pieno |
| **Media** | rallenta un compito settimanale, o confonde una volta e poi si impara | liberare spazio sta in un sottomenu di «Altro» |
| **Bassa** | fastidio raro, testo poco chiaro, coerenza | due nomi per la stessa cosa in schermate diverse |
| **Nota** | non è un problema oggi, ma va tenuto d'occhio | voce che diventerà inutile se si toglie un'altra |

La gravità dipende da quanto spesso si fa il compito: se non lo sai, scrivi l'ipotesi
(«se aggiorni ogni settimana…») e mettila fra le domande.

## §5. Modello di proposta

```
### P-07 · Accorcia: «Capitolo dopo» dalla fine del capitolo
Problema: U-12 (fine capitolo → indietro → serie → riga del capitolo).
Mossa: aggiungi una scorciatoia nella pagina di fine capitolo.
Tocchi: prima 4 (+1 lampo pieno) → dopo 1 (+1 lampo all'apertura).
Rischio: basso. Tocca solo la fine capitolo; da provare sul Kindle con capitoli non scaricati.
Decisioni toccate: nessuna. / Tocca D-xx: chiedere.
Dove: plugin X, `file.lua:funzione`.
```

Numera problemi (U-…) e proposte (P-…) in modo stabile: l'utente sceglierà per numero.

## §6. Struttura del rapporto

1. **In breve** (5–8 righe): le tre cose che più rallentano l'uso di ogni giorno e le tre
   proposte che più aiutano, con i tocchi risparmiati.
2. **Mappa** di schermate e menu (albero con tocchi), con rimando agli screenshot.
3. **Compiti tipici**: tabella «compito · partenza · tocchi · lampi · attese · note».
4. **Problemi** divisi per gravità.
5. **Ripetizioni fra i plugin** (se più di uno).
6. **Proposte** con prima/dopo e rischio, ordinate.
7. **Aspetto** (dalla skill `eink-visual-review`).
8. **Domande di gusto** per l'utente: solo quelle che non hanno una risposta tecnica.
9. **Appendice**: file e funzioni, livello delle prove (codice, emulatore, Kindle).
