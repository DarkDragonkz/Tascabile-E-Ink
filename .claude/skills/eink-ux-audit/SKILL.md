---
name: eink-ux-audit
description: Analisi dell'utilità di un'interfaccia KOReader su e-ink (LibriMela, Tascabile E-Ink, o un altro plugin): quanti tocchi servono per i compiti di tutti i giorni, profondità dei menu, voci ripetute o inutili, cose frequenti nascoste, testi poco chiari, passaggi e conferme superflui, modi per tornare indietro, e quanti lampi e ridisegni costa ogni percorso sul Kindle. Usala quando l'utente chiede di «analizzare», «giudicare», «semplificare», «rendere più veloce» o «fare ordine» in menu, schermate o fogli; quando chiede cosa si ripete, cosa è inutile, cosa si può togliere, unire, spostare o accorciare; quando chiede una mappa delle schermate o dei menu; prima di proporre una scorciatoia o un menu nuovo. Per l'aspetto (gerarchia, spazi, colori, giorno e notte) usa insieme `eink-visual-review`; per scrivere il codice delle correzioni usa `eink-ui-engineering`.
---

# Analisi dell'utilità di un'interfaccia KOReader su e-ink

Lo scopo è rispondere a una domanda pratica: **per fare le cose di tutti i giorni, quanti tocchi,
quante attese e quanti lampi servono, e cosa si può togliere, unire, spostare o accorciare?**
Non è una revisione del codice e non è una lista di funzioni nuove. Il risultato è un rapporto
che una persona non programmatrice legge e da cui sceglie.

Su e-ink ogni tocco costa più che su un telefono: il ridisegno è lento, a volte lampeggia, e un
tocco sbagliato si paga con un altro ridisegno. Per questo qui un tocco risparmiato, un lampo
evitato o un «indietro» che porta dove ci si aspetta valgono più di una funzione in più.

## Vincoli che valgono sempre

- **Solo lettura.** Analizzi tag o copie (`git archive`), mai il repository di lavoro: niente
  modifiche, commit o tag. Le correzioni le fanno poi le sessioni dei progetti.
- **Decisioni già prese dall'utente:** leggile prima (note della sessione, `DECISIONS.md`,
  `NEXT_TASKS.md`, `CHECKPOINT.md`) e non proporre il contrario. Se una proposta le tocca, dillo e
  fermati lì: diventa una domanda, non una proposta.
- **Niente funzioni nuove** se l'utente le ha congelate. Scorciatoie, menu che accorciano un
  percorso, voci tolte o unite vanno bene: cambiano la strada, non cosa si può fare.
- **Le scelte di gusto le fa l'utente.** Tu prepari alternative con i tocchi prima e dopo; lui
  sceglie (con AskUserQuestion se disponibile).
- **Contenuti finti** nell'emulatore e negli screenshot del rapporto (skill
  `koreader-emulator-testing`).

## Il metodo in sei passi

### 1. Inventario: ogni schermata, menu, foglio e impostazione

Parti dal codice, poi controlla nell'emulatore. Per ogni elemento annota: nome come lo vede
l'utente, da dove si apre (percorso), quanti tocchi dalla Home o dal lettore, che widget è
(schermata intera, foglio dal basso, menu a tendina, finestra di dialogo, avviso), file e funzione.
Come trovare tutto nel codice di un plugin KOReader: `references/koreader-ui.md`.

Il risultato è la **mappa**: un albero per punto di partenza (Home, lettore, menu in alto di
KOReader, gesti) con il conteggio dei tocchi a fianco. Segna dove la stessa cosa si raggiunge da
più strade: non è per forza un male, ma va visto.

### 2. I compiti tipici

Prendi i compiti dalla richiesta; se mancano, usa questi, che coprono un lettore di libri e fumetti:
riprendere la lettura, continuare una serie e passare al capitolo dopo, trovare e aggiungere un
titolo, scaricare e liberare spazio, cambiare un'impostazione dello schermo, guardare le
statistiche, aggiornare il plugin, tornare indietro da qualsiasi punto.

Per ogni compito scrivi il **percorso più breve che l'utente conosce davvero** (non quello
nascosto in un gesto che nessuno ha impostato), passo per passo, contando tocchi, scorrimenti,
digitazioni, attese di rete e ridisegni. Regole di conteggio: `references/metodo.md` §1.

### 3. Il costo e-ink di ogni percorso

Per ogni passo annota il tipo di ridisegno che il codice chiede (`setDirty`: `ui`, `flashui`,
`full`, `partial`, waveform a colori). Un percorso con tre lampi pieni per arrivare a un capitolo
pesa più di uno con un tocco in più ma nessun lampo. Tabella dei costi e come leggerli nel codice:
`references/metodo.md` §2. I lampi veri si giudicano sul Kindle: nell'emulatore e nel codice
dici solo cosa viene *chiesto*.

### 4. I problemi

Passa ogni schermata e ogni percorso sotto la lista di controllo (`references/metodo.md` §3):
ripetizioni, voci inutili o quasi mai usate in posizione di rilievo, cose frequenti sepolte,
profondità oltre due livelli, testi che non dicono cosa succede, conferme superflue (o mancanti
dove si cancella), passaggi che si potrebbero saltare, «indietro» che porta in un posto inatteso,
stati che si vedono solo col colore, attese senza segno di vita.

Ogni problema ha: dove (schermata e percorso, più `file:funzione`), cosa succede, chi ne soffre e
quanto spesso, **gravità nell'uso quotidiano** (scala in `references/metodo.md` §4). Un problema
senza un posto preciso e un effetto sull'uso non va nel rapporto.

### 5. Le ripetizioni fra plugin

Quando due plugin lavorano insieme (per esempio una scheda di uno dentro l'altro), elenca a parte
ciò che esiste due volte: impostazioni con lo stesso effetto, due strade per la stessa schermata,
due modi diversi per lo stesso gesto, testi diversi per la stessa cosa. Per ognuna di' quale delle
due resterebbe e perché.

### 6. Le proposte

Ogni proposta è una di queste mosse: **togli, unisci, sposta, accorcia, aggiungi una
scorciatoia, rinomina**. Per ognuna: il problema che risolve, i tocchi (e i lampi) prima e dopo
sul compito interessato, il rischio (cosa si può rompere, chi deve abituarsi, quali test o prove
sul Kindle servono), e se tocca una decisione dell'utente. Ordina per beneficio quotidiano diviso
rischio. Modello: `references/metodo.md` §5.

## Il rapporto

Scrivilo per chi non programma: frasi brevi, nomi come li vede l'utente sullo schermo, i file solo
in fondo a ogni voce o in un'appendice. Struttura e modelli di tabella: `references/metodo.md` §6.
Metti gli screenshot accanto al rapporto e richiamali nel testo (prima e dopo, quando servono).

Quando c'è anche l'aspetto da giudicare, il commento estetico segue la skill
`eink-visual-review` e va nello stesso rapporto, in una sezione sua.

Alla fine porta le proposte all'utente a piccoli gruppi, con le domande di gusto separate dalle
correzioni ovvie, e scrivi le scelte in un file a parte, una riga per scelta, con il numero della
proposta.
