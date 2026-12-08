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
| `tests/stubs/koreader.lua` (`S.SCREEN_W/H`) e `docs/DESIGN.md` (test «tre stili ×») | 1264×1680 | 1072×1448 |
| LibriMela, `tools/emulatore.sh` (valore preso dal `crash.log` del Kindle) | 1272×1696 | — |

Da fare: una tabella sola (nome, risoluzione, colore sì/no, dpi) per PW3/PW4 (1072×1448), PW5
(1236×1648), Paperwhite 2024 e Colorsoft, verificata sulle specifiche o su `frontend/device/kindle`
di KOReader. Poi i due script degli emulatori e lo stub la leggono dalla stessa fonte, e la stessa
tabella va concordata con LibriMela, che ha registrato la stessa incoerenza nel suo
`NEXT_TASKS.md` (punto 4) senza scegliere il valore. Fino ad allora gli script restano come sono.

## 2. Stile «Kindle» (nuovo, in Tascabile e in LibriMela)

Decisione dell'utente (08/12/2026): gli stili attuali restano tutti (Mela, Scaffale, Indice); se ne
aggiunge uno, **«Kindle»**, con i colori dell'interfaccia di sistema Amazon: bianco, nero, pochi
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

Decisione dell'utente (08/12/2026): l'arancio di Mela compare solo sugli schermi a colori; sul
Paperwhite diventa grigio scuro. Serve una regola unica «accento se lo schermo ha i colori». Oggi
il riconoscimento del bianco e nero è ripetuto in `ui/app.lua`, `ui/sheet.lua`, `ui/screens/more.lua`
e `ui/simpleui_modules.lua`, e lo stub dei test risponde sempre «colori»: unificarlo e provarlo con
lo stub in bianco e nero.

## 4. «Segna tutto come letto» senza conferma

Decisione dell'utente (08/12/2026): l'azione è reversibile, quindi **mai** con conferma. La scheda
della serie (`ui/screens/series.lua`) è già così; nella Libreria di LibriMela la conferma aggiunta
nella 0.28.0 (`ui/simpleui_library.lua`, azione `mark_read`) va tolta, aggiornando il test
«LibriMela 1.1» e avvisando LibriMela, che l'aveva chiesta come T-04.

## 5. Versioni di KOReader supportate

Decisione dell'utente (08/12/2026): le **release stabili degli ultimi 12 mesi**. Da fare: scriverlo
dove oggi c'è solo il riferimento v2026.07.1 (`README.md`, `docs/SIMPLEUI.md`). Da valutare un job
di CI che carichi il plugin con KOReader al tag stabile più vecchio e più recente della finestra
(LibriMela ne ha bisogno per i metodi privati che aggancia).

## 6. Altro

- Le segnalazioni private di vulnerabilità sono disattivate nelle impostazioni del repository su
  GitHub: attivarle è una scelta dell'utente (`SECURITY.md` prevede il caso).
- Nei documenti di LibriMela le richieste T-01…T-07 a Tascabile risultavano ancora aperte dopo la
  0.28.0: da verificare con la sessione di LibriMela, insieme all'avviso del §4.

## 7. Limiti accettati

Non pianificati; motivazioni in [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) e `SECURITY.md`:
aggiornamenti senza firma oltre lo sha256, DNS che cambia risposta tra controllo e connessione,
aggiornamento interrotto proprio tra le due rinomine (ripristino a mano), download dalle fonti
reali non provati nello sviluppo per scelta del progetto.
