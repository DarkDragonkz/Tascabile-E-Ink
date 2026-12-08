# Matrice di finalizzazione · Tascabile E-Ink

Data: 07/12/2026, riconciliazione finale l'08/12/2026. Dalla 0.22.1 alla 0.28.0. Fonte delle voci: inventario dei requisiti non chiusi
(89 voci, di cui 22 solo verificabili sul Kindle), revisione di sicurezza, prove della finalizzazione.

Legenda dello stato:
- **Chiuso**: implementato, provato con test automatici e, se tocca l'interfaccia, nell'emulatore.
- **Chiuso (doc)**: era solo un documento non aggiornato.
- **Scelta**: comportamento voluto, motivato.
- **Limite**: resta così, scritto in [KNOWN_LIMITATIONS.md](../development/KNOWN_LIMITATIONS.md).
- **Kindle**: si può chiudere solo sul dispositivo; non è dichiarato superato.

Abbreviazioni dell'evidenza:
- **T**: test automatico.
- **E**: emulatore.
- **R**: runtime di KOReader in WSL.

Gli screenshot stanno in `Tascabile_Final/` (`p0`, `auto`, `compat`, `final27`); registri dei test, del
benchmark e delle prove OTA in `Tascabile_Final/evidenze`. I nomi tra «» sono i test della suite.

## Funzionale, coda e download

| ID | Origine | Pr. | Stato | Causa | Implementazione | Test | Evidenza | Commit | Release | Limiti |
|---|---|---|---|---|---|---|---|---|---|---|
| FIN-001 | P0 Alfa/Beta (`p46`) | P0 | Chiuso | Nessun difetto: la griglia di LibriMela, ordinata per lettura, aveva Beta nella posizione toccata | Test che apre i file per chiave e capitolo anche con id uguali | T «Riprendi apre il file della serie indicata…» | E `p0/a00–a19`, `b01–b05` | f3fa133 | 0.23.0 | — |
| Q-01 | §7–8 | P0 | Chiuso | Un'attesa fermava tutta la coda, anche per una sola fonte giù | Interruttori per ambito: `network`, `gateway`, `source:<id>`; tentativi dopo 1, 2, 5, 10 min, poi ogni 30 | T 5 test nuovi (fonte, gateway, 300 capitoli, lettura e pausa, stato vecchio) | E `p0/b04` («In attesa della fonte»); coda con il gateway di prova già nella 0.22 | a447467 | 0.23.0 | — |
| Q-02 / INV-013 | §8 | P0 | Chiuso | Il contatore delle attese era della coda: altri capitoli lo azzeravano o lo facevano crescere | `job.waits` per capitolo, azzerato da pausa, ripresa e «Riprova» | T «coda §8: la lettura subito ignora le attese; pausa e ripresa ripartono da zero» | — | a447467 | 0.23.0 | — |
| Q-03 | §8 | P1 | Chiuso | «Non riattivare una coda sospesa aprendo un capitolo» | La lettura richiesta parte da sola (interattiva); la coda in pausa resta in pausa | T «coda N-07: una coda in pausa resta in pausa mentre si legge un capitolo online» | — | a447467 | 0.23.0 | — |
| Q-04 | §9 | P1 | Chiuso | Lo stato di un download partito con un altro gateway sovrascriveva quello nuovo | `gateway_at_start`; `remember_gateway_status(status, now, from)` ignora una configurazione superata | T «coda §9: lo stato del gateway letto con la configurazione vecchia non sovrascrive quella nuova» | — | a447467, e0e0595 | 0.23.0, 0.25.0 | — |
| LM-055-a | §6 | P1 | Chiuso | La Libreria contava «1 numero scaricato» per una serie con il solo capitolo in cache | Conteggio dal dispositivo (`Library.on_device`), «N in cache» a parte | T | E `auto/d01–d13`, `compat/e04` | bef46ed | 0.23.0 | — |
| CI-01 | Prove della finalizzazione | P2 | Chiuso | Due test confrontavano con `os.time()`: l'orologio di WSL a volte torna indietro | Orologio fisso nei test | T, 15 esecuzioni ripetute senza errori | — | e7015a1 | 0.26.0 | — |
| GW-05 | Prove della finalizzazione | P2 | Chiuso | Un passo indietro dell'orologio di 1 s faceva rileggere `/v1/status` | Tolleranza di 60 s (`Gateway.CLOCK_SLACK`); oltre si rilegge | T «gateway immagini: un piccolo passo indietro dell'orologio non fa rileggere lo stato» | — | e7015a1 | 0.26.0 | — |
| UI-CI | Compatibilità SimpleUI | P2 | Chiuso | Il ComicInfo aveva «Issue 3», mostrato da SimpleUI e dalla cronologia | Titolo del ComicInfo da `text.chapter_label` se il capitolo non ha un titolo vero | T «worker: nel ComicInfo «Issue 6» diventa «Numero 6»…» | E `compat/s01` (prima) | e7015a1 | 0.26.0 | Solo per i download nuovi |
| §36-E2 | CM:81 | — | Limite | Scelta del progetto: niente download dalle fonti reali nelle prove | Gateway di prova e fixture | — | — | — | — | Download reali mai provati dalla 0.13 |

## Network Gateway (§9)

| ID | Origine | Pr. | Stato | Causa | Implementazione | Test | Evidenza | Commit | Release | Limiti |
|---|---|---|---|---|---|---|---|---|---|---|
| GW-01 | §9 | P1 | Chiuso | Una verifica partita prima di cambiare indirizzo o token aggiornava lo stato delle immagini | Controllo dell'oggetto gateway in «Verifica» e «Verifica connessione» | T «gateway: protocollo facoltativo, stato di un'altra configurazione ignorato» (stato); il confronto `ctx.gateway ~= gateway` nella schermata è verificato a lettura del codice | — | e0e0595 | 0.25.0 | — |
| GW-02 | §9 | P2 | Chiuso | Diagnostica senza il passo che falliva | `More.gateway_failure`: passo (server o token), messaggio, codice, HTTP; mai il token | T «UI: la verifica del Network Gateway dice quale passo non è riuscito, senza token» | — | e0e0595 | 0.25.0 | — |
| GW-03 | §9 | P2 | Chiuso | Nessuna versione del protocollo | Campo facoltativo `protocol` (1–999) in `/v1/status`, mostrato se c'è; contratto proposto in `docs/GATEWAY.md` | T «gateway: protocollo facoltativo, stato di un'altra configurazione ignorato» | — | e0e0595 | 0.25.0 | Il server non lo invia ancora |
| GW-04 / INV-050 | GATEWAY.md:61 | P3 | Chiuso (doc) | Immagini RCO descritte come sempre dirette | Tabella delle rotte corretta | — | — | e0e0595 | 0.25.0 | — |
| INV-014 / INV-009 | TR, GATEWAY | — | Kindle | Gateway vero non provato dopo la 0.12 | — | — | — | — | — | Con il gateway dell'utente e il Kindle |
| UPSTREAM | §9 | P2 | Chiuso | Il codice UPSTREAM_UNAVAILABLE mostrava un errore del gateway | Titolo «Fonte non raggiungibile» e attesa della sola fonte | T «coda: senza rete o senza gateway i capitoli non diventano «non riusciti»…», «coda §8: un Network Gateway che non risponde…» | — | bef46ed | 0.23.0 | — |

## Sicurezza (§17)

| ID | Origine | Pr. | Stato | Causa | Implementazione | Test | Evidenza | Commit | Release | Limiti |
|---|---|---|---|---|---|---|---|---|---|---|
| SEC-001 | Revisione di sicurezza | P2 | Chiuso | Forme numeriche abbreviate, intere, esadecimali e ottali scavalcavano il controllo degli IP locali | `is_private_host`: solo 4 ottetti decimali; rifiuta multicast; toglie il punto finale. CGNAT di nuovo ammessa (Tailscale) | T «url: query, join, validazione» (13 host) | — | 9b4ece2, 0.26.0 | 0.24.0, 0.26.0 | Nomi DNS che puntano alla LAN |
| SEC-002 | Revisione di sicurezza | P2 | Chiuso | Un backup estraneo poteva far cancellare un file fuori dalla cache online alla promozione | Percorsi senza `..` nel backup (relativi ammessi dalla 0.26.0: sul Kindle la cartella dati è «.»); la promozione cancella solo dentro la cache online | T «library: un backup con «..» nei percorsi viene rifiutato…», «coda: la promozione non cancella un CBZ fuori dalla cache online» | R: backup con percorso relativo riuscito | 9b4ece2, 0.26.0 | 0.24.0, 0.26.0 | `is_inside` testuale (link simbolici) |
| SEC-003 | Revisione di sicurezza | P3 | Chiuso | Directory centrale di un CBZ letta tutta in memoria | Limite di 8 MB | T «zip: una directory centrale oltre il limite viene rifiutata (SEC-003)» | — | 9b4ece2 | 0.24.0 | — |
| SEC-T4 | Revisione di sicurezza | P3 | Chiuso | `settings.lua.corrupt` conservava il token dopo «Rimuovi indirizzo e token» | La copia danneggiata viene tolta se contiene quel token | T «gateway: «Rimuovi indirizzo e token» toglie anche una copia danneggiata…» | — | 9b4ece2 | 0.24.0 | — |
| SEC-T1 / INV-038 | Revisione di sicurezza | P1 | Chiuso (PC) · Kindle | KOReader fino alla v2026.07 non verifica i certificati se non lo si chiede | `verify = "peer"` con `data/ca-bundle.crt` o la CA di sistema; senza bundle gateway e aggiornamenti non partono | T «trasporto KOReader: HTTPS sempre con verifica del certificato…», «gateway: certificato non valido o assente…» | R: GitHub 200; autofirmato, scaduto e host sbagliato rifiutati; gateway di prova 200, senza la sua CA rifiutato | d3600f7 | 0.25.0 | Il nome host lo controlla solo il LuaSec delle build recenti; prova sul Kindle da fare |
| REV-1 | Revisione indipendente | P1 | Chiuso | La regola dei percorsi assoluti (SEC-002) bloccava i backup sul Kindle | Percorsi relativi ammessi, `..` no | T «library: un backup con «..» nei percorsi viene rifiutato; i percorsi relativi del Kindle no» | R | 0.26.0 | 0.26.0 | — |
| REV-2 | Revisione indipendente | P2 | Chiuso | Un errore `UPSTREAM_*` sospendeva tutto il gateway invece della sola fonte | Ambito della fonte; `UPSTREAM_TOO_LARGE` e TLS non attendono la rete | T «coda: un errore della fonte dietro il gateway ferma solo quella fonte; nuovo gateway, nuova prova» | R | 0.26.0 | 0.26.0 | — |
| REV-3 | Revisione indipendente | P2 | Chiuso | Lo stato delle copertine poteva sovrascrivere quello di un gateway appena cambiato | `covers.lua` passa il gateway di partenza | La regola `from` è testata in «gateway: protocollo facoltativo, stato di un'altra configurazione ignorato»; il passaggio da `covers.lua` è verificato a lettura del codice | — | 0.26.0 | 0.26.0 | — |
| REV-4 | Revisione indipendente | P3 | Chiuso | `localhost.` e `127.0.0.1.` passavano il controllo | Punto finale tolto prima del controllo | T «url: query, join, validazione» (`localhost.`, `127.0.0.1.`) | — | 0.26.0 | 0.26.0 | — |
| REV-5 | Revisione indipendente | P2 | Chiuso | Il blocco CGNAT scartava un gateway raggiunto via Tailscale | Blocco tolto | T «url: query, join, validazione»; «http: i nomi che risolvono verso la rete locale…» (Tailscale ammessa) | — | 0.26.0 | 0.26.0 | — |
| REV-6 | Revisione indipendente | P2 | Chiuso | Un certificato non valido di una fonte era trattato come rete assente (tentativi e attesa) | Errore `tls`, nessun nuovo tentativo, nessuna attesa | T «http: un certificato rifiutato non si ritenta ed è un errore «tls», non un'attesa della rete» | — | 0.26.0 | 0.26.0 | — |
| REV-7 | Revisione indipendente | P2 | Chiuso | Dopo aver cambiato gateway restava la pausa dovuta a quello vecchio | `Queue:gateway_changed()` da `reload_gateway()` | T «coda: un errore della fonte dietro il gateway ferma solo quella fonte; nuovo gateway, nuova prova» | — | 0.26.0 | 0.26.0 | — |
| REV-8 | Revisione indipendente | P3 | Chiuso | Togliendo il gateway, `settings.lua.corrupt` con un token restava | Rimosso anche in quel caso | T «gateway: «Rimuovi indirizzo e token» toglie anche una copia danneggiata con un token più vecchio» | — | 0.26.0 | 0.26.0 | — |
| SEC-T2 | Revisione di sicurezza | — | Limite | Lo sha256 viene dalla stessa release | — | — | — | — | — | Nessuna firma |
| SEC-T3 | Revisione di sicurezza | — | Limite | Copertine limitate in byte, non in pixel | — | — | — | — | — | Vedi KNOWN_LIMITATIONS |

## Interfaccia (§11)

| ID | Origine | Pr. | Stato | Causa | Implementazione | Test | Evidenza | Commit | Release | Limiti |
|---|---|---|---|---|---|---|---|---|---|---|
| UI-01 | §11 | P1 | Chiuso | Note di rilascio lunghe: pulsanti fuori dallo schermo | Testo scorrevole (`ScrollTextWidget`) nell'avviso Mela, pulsanti sempre visibili | T | E | bef46ed | 0.23.0 | — |
| UI-02 | §11 | P2 | Chiuso | «Ongoing/Completed», «Issue 6» in inglese | `text.status_label`, `text.chapter_label`, `text.units`; i titoli non si traducono | T | E `compat/n01`, `l03`, `s03` | bef46ed | 0.23.0 | — |
| INV-022 / INV-021 | Regola dei due schermi | P2 | Chiuso | Paperwhite, notte, orizzontale e SimpleUI non riprovati dopo la 0.20 | Prove nell'emulatore con la 0.25.0 | — | E `compat/e01–e05` (Paperwhite in grigio), `n01–n02` (notte), `l01–l03` (orizzontale), `s01–s03` (SimpleUI 3.1.1), `o01–o03` (LibriMela 4.1.2) | — | 0.25.0 | Stili Scaffale e Indice non ripresi |
| LM-020 / T-01 | LibriMela | P3 | Chiuso | Titolo del foglio di LibriMela accorciato a 42 caratteri (V-04) | Titolo intero: il foglio di LibriMela tiene in riga quelli corti e manda a capo nella scheda quelli lunghi (`Actions.splitTitle`, dalla 4.0) | T «Fogli: Mela, nativo e LibriMela 1.2 con gli stessi campi…» (titolo lungo intero) | E `final28/r15` | 21eabc5 | 0.28.0 | — |
| INV-017 / INV-018 / M08 | UI_AUDIT | P3 | Limite | Fuori dagli stili Mela e LibriMela restano finestre di KOReader | — | — | — | — | — | Stili alternativi |
| Segn. 14 | Prove di compatibilità | — | Chiuso in LibriMela 4.10.10 | La Libreria di LibriMela 4.10.6–4.10.9 in orizzontale sovrappone «Pagina 1 di 2» ai titoli | Corretta da LibriMela (4.10.10: copertine più piccole in orizzontale) | — | E `compat/l02`, `final28/r02`, `r02z` (4.10.9), `final28/r30` (4.10.10) | e7015a1 | LM 4.10.10 | Kindle |

## Architettura, prestazioni e qualità (§12–16)

| ID | Origine | Pr. | Stato | Causa | Implementazione | Test | Evidenza | Commit | Release | Limiti |
|---|---|---|---|---|---|---|---|---|---|---|
| INV-057 | §13 | P2 | Chiuso | luacheck non era in CI | `.luacheckrc`, passo in `ci.yml`; 0 avvisi su 87 file | CI | Run della CI | 8b25b26 | 0.23.0 | — |
| INV-035 | Inventario | P3 | Chiuso | 8 funzioni mai chiamate | Tolte; `image_source` sostituita nei test dalla stessa logica di `covers.lua` | Suite completa e luacheck dopo la rimozione; nessun chiamante (ricerca nel codice) | — | cddba34 | 0.25.0 | — |
| INV-036 | Inventario | P3 | Chiuso | Errore di `verify_files` scartato senza traccia | Va nel registro di KOReader | Nessun test dedicato: una riga di registro, verificata a lettura del codice | — | 637f307 | 0.26.0 | — |
| PERF-01 | §15–16 | P2 | Chiuso | Ordinare 303 serie normalizzava i titoli a ogni confronto | Chiave di ordinamento in cache | Bench | [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md): da 7,26 a 0,22 ms | b62f063 | 0.23.0 | Misure su PC |
| PERF-02 | §15–16 | P2 | Chiuso | Serializzazione: chiavi dell'array ordinate e controllate a ogni livello | `sorted_keys` solo fuori dalla parte array | T + Bench | Da 62,4 a 43 ms per il salvataggio | b62f063 | 0.23.0 | Misure su PC |
| INV-034 | `ui/present.lua` | — | Scelta | Difesa contro un vecchio difetto di `toast` | Resta, documentata | — | — | — | — | — |

## LibriMela (§6)

Stato con LibriMela **4.10.10** (latest, 08/12/2026), letta in sola lettura. Nessuna voce
realizzabile resta attribuita all'altro progetto senza un responsabile.

| ID | Stato in LibriMela | Stato in Tascabile | Esito |
|---|---|---|---|
| LM-055 / LM-014 | Chiuso (filtro «Scaricati») | `storage = "downloaded"` solo con file veri; conteggi come il Download Manager dalla 0.23.0 | Allineati |
| LM-032 | Chiuso | `LM.tab_for("search")` | Allineati |
| LM-038b | Chiuso | `onTascabileCheckUpdates(done)`, `librimelaUpdateStatus()` | Allineati |
| LM-020 / T-01 | «Lato Tascabile» | Titolo intero dalla 0.28.0 | Chiuso (Tascabile) |
| T-02 | «Lato Tascabile» | `describe` con la stessa regola di `owns` (serie scaricate fuori libreria), 0.28.0 | Chiuso (Tascabile) |
| T-03 | «Lato Tascabile» | Già esportato: `plan` senza letture → `status = "unread"` («Da leggere»); con letture Tascabile stesso passa a «In lettura» | Chiuso (verifica, nessuna modifica) |
| T-04 | «Lato Tascabile» | `mark_read`, `mark_unread` con conferma; `x_delete` distruttiva con conferma (numero e spazio), mai sui file importati, 0.28.0 | Chiuso (Tascabile) |
| T-05 | «Lato Tascabile» → LibriMela 4.10.10 lo usa | `updated_time` = data dell'ultimo capitolo (secondi), 0.28.0; ordine «Aggiornati» di LibriMela 4.10.10 (Content API MINOR 2) | Allineati |
| T-06 | «Lato Tascabile» | `source = "File locali"` per le cartelle importate, 0.28.0 | Chiuso (Tascabile) |
| T-07 / INV-061 | C3 chiuso (E) in 4.10.6; foto p46 di Tascabile da rifare | Prova rifatta: Libreria › Alfa › Riprendi → Alfa n. 3 → scheda di Alfa con «Libreria» accesa → griglia (`final28/r16`–`r23`) | Chiuso (emulatore) · Kindle |
| INV-060 | K-12: due «Esplora», non riprodotto | Due copie di Tascabile caricate insieme: una sola «Esplora», nessun doppione (`final28/r24`, `r25`) | Non riprodotto · Kindle (K-12 di LibriMela) |
| Segn. 13 | Chiusa in 4.10.6 | Altro e Cerca in orizzontale corretti con 4.10.9 (`final28/r26`, `r27`) | Chiuso (emulatore) · Kindle |
| Segn. 14 | Chiusa in 4.10.10 | Riprodotta con 4.10.9 (`r02`), corretta con 4.10.10 (`r30`) | Chiuso (emulatore) · Kindle |

## Documentazione (§21–22)

| ID | Stato | Commit |
|---|---|---|
| INV-044…INV-054 (AGENTS, README, STATO, TEST, ARCHITETTURA, UI_AUDIT, VISUAL_REVIEW, COMPLETION_MATRIX, LIBRIMELA_API_REQUESTS) | Chiuso (doc) | 15d368a, a4bcec0 |
| CONTRIBUTING.md, SECURITY.md, modelli di issue e PR | Chiuso | 15d368a |
| LICENSE (AGPL-3.0), THIRD_PARTY_NOTICES.md | Verificati, invariati | — |

## Verifiche finali dopo la revisione esterna (0.27.0)

| ID | Punto | Stato | Implementazione o esito | Test | Evidenza | Release |
|---|---|---|---|---|---|---|
| FV-01 | HTTPS senza bundle CA | Chiuso | Nessuna richiesta HTTPS senza `data/ca-bundle.crt` né CA di sistema; messaggio che dice cosa manca | T «trasporto KOReader: HTTPS sempre con verifica…», «http: senza certificati l'errore lo dice e non si riprova» | R: il bundle c'è nel pacchetto di KOReader v2026.07.2 dell'emulatore | 0.27.0 |
| FV-02 | DNS verso la rete locale | Chiuso · Limite | `Http:_check_dns` per fonti, immagini e GitHub; gateway escluso, Tailscale ammessa. Rebinding non coperto (KNOWN_LIMITATIONS) | T «http: i nomi che risolvono verso la rete locale sono rifiutati, il gateway no» | R: `127.0.0.1.nip.io` e `192.168.1.1.nip.io` riconosciuti locali, `github.com` pubblico | 0.27.0 |
| FV-03 | Copertine in pixel | Chiuso | 10000 pixel per lato, 16 milioni di pixel, dall'intestazione (`util/imagesize`) | T «copertine: limite in pixel letto dall'intestazione…» | — | 0.27.0 |
| FV-04 | Aggiornamento interrotto | Chiuso · Limite | `.old`/`.update` tolte all'avvio; «solo `.old`» resta manuale: KOReader non carica la cartella | T «aggiornamenti: all'avvio si tolgono i resti…» | E: pulizia nel registro («rimossi i resti… 2»); solo `.old` → Tascabile non caricato, rinomina → di nuovo caricato | 0.27.0 |
| FV-05 | Avanzamento complessivo della coda | Chiuso | `Queue:overall()`, «capitolo N di M» nella scheda Download | T «coda: avanzamento complessivo…», «UI: download in coda, pausa e ripresa» | E `final27/w07` («capitolo 2 di 2» con il gateway di prova) | 0.27.0 |
| FV-06 | «Trama e dettagli» in orizzontale | Chiuso (verifica) | Nessun difetto: trama lunga e dettagli su 3–5 pagine, testo continuo, righe intere | T «UI: in orizzontale Esplora, Download, Libreria, catalogo e scheda serie entrano nello schermo» | E `final27/t05–t07`, `t09–t11` | 0.27.0 |
| FV-07 | OTA con l'ultima release, due ordini con LibriMela 4.10.8 | Chiuso (emulatore) · Kindle | Prima LibriMela: 4.10.8 + Tascabile 0.26.0 → OTA 0.27.0. Prima Tascabile: 0.26.0 + LM 4.10.7 → OTA 0.27.0, poi LM 4.10.8 dal suo aggiornamento. SHA-256 verificato, dati identici prima e dopo | — | E `final27/u01–u09`, `v01–v07`; `evidenze/ota-*.txt` | 0.27.0 |
| FV-08 | NEXT_TASKS consolidato | Chiuso (doc) | Sezioni storiche tolte, restano solo le prove sul Kindle e le richieste a LibriMela | — | — | 0.27.0 |
| FV-09 | Evidenze della matrice | Chiuso (doc) | Ogni riga «Chiuso» nomina il test o dice che è verificata a lettura del codice (GW-01, REV-3, INV-036) | — | Questa matrice | 0.27.0 |
| FV-10 | Pacchetto di revisione | Chiuso | `Tascabile_Final_Review.zip`: sette report, screenshot, benchmark, registri | — | `evidenze/` | 0.27.0 |

## Riconciliazione con LibriMela 4.10.10 (0.28.0)

| ID | Voce | Stato | Correzione o esito | Test | Evidenza | Versione |
|---|---|---|---|---|---|---|
| RC-01 | T-01…T-06 (KNOWN_LIMITATIONS di LibriMela, §5) | Chiuso | Vedi la sezione LibriMela sopra | T «LibriMela 1.1: describe come owns, «Da leggere», azioni con conferma, data, fonte locale» | E `final28/r03`–`r15` | 0.28.0 |
| RC-02 | T-07, INV-061 (C3 con Alfa) | Chiuso (emulatore) · Kindle | Ritorno alla scheda di Alfa | T «LibriMela: «Riprendi» apre il file della serie indicata…» (FIN-001) | E `final28/r16`–`r23` | 0.28.0 |
| RC-03 | INV-060 | Non riprodotto · Kindle | Due copie di Tascabile: una sola «Esplora» | — | E `final28/r24`, `r25` | — |
| RC-04 | Segnalazioni 13 e 14 | Chiuse in LibriMela · Kindle | 13 corretta in 4.10.6, 14 in 4.10.10 | — | E `final28/r02`, `r26`, `r27`, `r30` | LM 4.10.10 |
| RC-05 | Ultime release insieme, OTA nei due ordini | Chiuso (emulatore) · Kindle | Prima LibriMela: 0.27.0 + 4.10.8 → LibriMela 4.10.10 → Tascabile 0.28.0. Prima Tascabile: 0.27.0 + 4.10.8 → 0.28.0 → 4.10.10. SHA-256 verificato, dati identici, nessun resto di aggiornamento | — | E `final28/s01`–`s06`, `t01`–`t06`; `evidenze/ota-upd28{a,b}-*` | 0.28.0 |
| RC-06 | «Aggiornati» con Tascabile | Chiuso (emulatore) | LibriMela 4.10.10 ordina per `updated_time`; senza data, per data di aggiunta | — | E `final28/r31`, `r32` | 0.28.0 + LM 4.10.10 |

## Riepilogo delle evidenze

- Righe «Chiuso» con test automatico nominato: tutte tranne INV-035 (suite e luacheck dopo una
  rimozione), INV-036, GW-01 e REV-3 (verificate a lettura del codice), INV-057 (CI) e i
  documenti.
- Righe che toccano l'interfaccia: tutte con uno screenshot dell'emulatore (`p0`, `auto`,
  `compat`, `final27`, `final28`).
- Righe «Kindle» e «Limite»: non dichiarate superate; motivazioni in KNOWN_LIMITATIONS.

## Solo sul Kindle (non dichiarate superate)

Task 1, §36-E1, §36-E3, INV-001…INV-012, INV-014, INV-037, INV-038 (sul dispositivo), INV-061, §31 (tempi
reali). L'elenco con le verifiche da fare è in [KNOWN_LIMITATIONS.md](../development/KNOWN_LIMITATIONS.md), sezione
«Da verificare sul Kindle».
