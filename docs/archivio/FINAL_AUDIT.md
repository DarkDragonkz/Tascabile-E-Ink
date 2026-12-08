# Audit finale

Tascabile E-Ink è finito sul PC: la 0.28.0 chiude la finalizzazione e la riconciliazione con
LibriMela 4.10.10. Restano le
prove sul Kindle (K1–K13), che **non** sono dichiarate superate.

Data: 08/12/2026. Release finale: **0.28.0**.

## In breve

| Area | Esito | Dove |
|---|---|---|
| Affidabilità della coda | Errori divisi per ambito (rete, gateway, fonte, capitolo); il gateway cambiato riparte da zero | `downloads/queue.lua`, matrice §Funzionale |
| Sicurezza | 3 problemi della revisione di sicurezza, T1 (TLS), 8 della revisione indipendente e 3 della revisione esterna (HTTPS senza bundle, DNS verso la rete locale, copertine in pixel): tutti corretti | [SECURITY_REVIEW.md](SECURITY_REVIEW.md) |
| Network Gateway | Diagnostica per passo (server, token), errori TLS distinti, `protocol` facoltativo proposto. Server non modificato | `docs/GATEWAY.md` |
| Integrità dei dati | Nessun dato utente cancellato o migrato; i backup si leggono senza eseguire codice | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Prestazioni | Misure nell'emulatore; nessuna regressione | [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) |
| Qualità del codice | luacheck 0 avvisi su 87 file; 8 funzioni morte tolte | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Compatibilità | Emulatore: Paperwhite in bianco e nero, notte, orizzontale, SimpleUI 3.1.1, LibriMela 4.1.2, 4.10.6, 4.10.8, 4.10.9 e 4.10.10; OTA alla 0.28.0 nei due ordini con LibriMela 4.10.10 | `Tascabile_Final/compat`, `final27`, `final28` |
| Test | 265 test, 0 falliti; 15 esecuzioni di fila senza errori (0.26.0) | [FINAL_TEST_REPORT.md](FINAL_TEST_REPORT.md) |
| Documentazione | README, AGENTS, STATO, TEST, ARCHITETTURA, CONTRIBUTING, SECURITY, modelli di issue e PR, questi report | [FINALIZATION_MATRIX.md](FINALIZATION_MATRIX.md) |

## Release della finalizzazione

| Release | Contenuto | CI |
|---|---|---|
| 0.23.0 | Coda per ambito, interfaccia, prestazioni, luacheck nella CI | run 47907799661 |
| 0.24.0 | SEC-001, SEC-002, SEC-003, T4 | run 47908876959 |
| 0.25.0 | Verifica dei certificati HTTPS (T1), diagnostica del gateway, codice morto | run 47910439870 |
| 0.26.0 | Correzioni delle prove di compatibilità e della revisione indipendente, report finali | run 47916773113 |
| 0.27.0 | Ultime verifiche dopo la revisione esterna (sotto) | run 47924295744 |
| 0.28.0 | Riconciliazione con LibriMela 4.10.10: T-01…T-06 (sotto) | run 47934388750 |

Ogni release: non bozza, ZIP e `.sha256` costruiti dalla CI sul tag, `Context.VERSION` uguale al tag.

## Revisione indipendente

Dopo la 0.25.0 un revisore separato ha letto il codice cercando regressioni. Ha trovato 8 problemi;
tutti sono corretti nella 0.26.0, sette con un test dedicato (REV-3 è verificato a lettura del codice,
sopra una regola testata).

| # | Problema | Effetto per chi usa Tascabile | Correzione |
|---|---|---|---|
| REV-1 | SEC-002 chiedeva percorsi assoluti nei backup | Sul Kindle la cartella dati di KOReader è «.»: il backup della Libreria con capitoli letti online non partiva (0.24.0–0.25.0). Nessun dato perso | Percorsi relativi ammessi, `..` sempre vietato |
| REV-2 | Gli errori `UPSTREAM_*` del gateway erano trattati come guasti del gateway | Una sola fonte lenta fermava i download di tutte le fonti del gateway | Pausa solo per quella fonte; `UPSTREAM_TOO_LARGE` non attende la rete |
| REV-3 | `covers.lua` non diceva per quale gateway era la risposta | Dopo un cambio di gateway lo stato poteva essere quello vecchio | Il gateway di partenza viene passato e confrontato |
| REV-4 | Il punto finale (`localhost.`) non era tolto | Un URL di un'immagine poteva puntare alla rete locale | Punto finale tolto prima del controllo |
| REV-5 | SEC-001 bloccava la rete CGNAT 100.64/10 | Un gateway raggiunto via Tailscale veniva scartato | Blocco tolto |
| REV-6 | Un certificato non valido di una fonte sembrava una rete assente | Tentativi ripetuti e «In attesa della rete» senza fine | Errore «certificato non valido», subito, senza attesa |
| REV-7 | La pausa del gateway restava dopo averlo cambiato | I download aspettavano il tempo del gateway vecchio | `Queue:gateway_changed()` azzera e riparte |
| REV-8 | Togliendo il gateway, `settings.lua.corrupt` con un token restava | Il token restava sul dispositivo in un file di diagnosi | Il file viene rimosso anche in quel caso |

Prove oltre ai test: backup con percorso relativo riuscito; `UPSTREAM_TIMEOUT` in pausa per la sola
fonte; `UPSTREAM_TOO_LARGE` non in attesa della rete (script `check_backup.lua`, `check_queue.lua`).

## Revisione esterna della 0.26.0 (verifiche finali)

Una verifica esterna della 0.26.0, dei report e della CI ha dato esito positivo e ha chiesto dieci
ultimi controlli, senza refactoring né funzioni nuove. Dettaglio per punto: matrice, sezione
«Verifiche finali» (FV-01…FV-10).

| Punto | Esito |
|---|---|
| HTTPS senza bundle CA | Corretto nella 0.27.0: nessuna richiesta non verificata |
| DNS verso la rete locale | Corretto nella 0.27.0 per fonti, immagini e GitHub; gateway escluso, Tailscale ammessa. Il rebinding resta un limite motivato |
| Copertine in pixel | Corretto nella 0.27.0 |
| Aggiornamento interrotto | Resti dopo il cambio di cartella tolti da soli (0.27.0). Il caso «solo `.old`» resta manuale: KOReader non carica la cartella, quindi nessun codice di Tascabile può partire |
| Avanzamento complessivo della coda | Mancava: aggiunto «capitolo N di M» nella scheda Download (0.27.0) |
| «Trama e dettagli» in orizzontale | Nessun difetto (emulatore) |
| OTA nei due ordini con LibriMela 4.10.8 | Riuscito nell'emulatore; sul Kindle è la prova K1 |
| NEXT_TASKS, matrice, pacchetto | Aggiornati |

## Vincoli rispettati

- Nessuna funzione nuova (fonti, tracciamento esterno, lettura riquadro per riquadro).
- Repository di LibriMela non modificato: i problemi sono in `LIBRIMELA_API_REQUESTS.md`
  (segnalazione 14: Libreria in orizzontale nella 4.10.6).
- Server del Network Gateway non modificato: la proposta del campo `protocol` è in `docs/GATEWAY.md`.
- Nessun force push, nessun ramo cancellato, nessuna release sovrascritta. Licenza AGPL-3.0 invariata.
- Nessun indirizzo o token reale del gateway in documenti, screenshot o pacchetti. Screenshot solo con
  contenuti di prova.

## Cosa resta

- **Prove sul Kindle K1–K13:** elenco in [KNOWN_LIMITATIONS.md](../development/KNOWN_LIMITATIONS.md).
- **Limiti accettati:** nessuna firma degli aggiornamenti oltre lo sha256; DNS che cambia risposta
  tra controllo e connessione; aggiornamento interrotto tra le due rinomine; token in chiaro sul
  dispositivo.
- **Segnalazioni di vulnerabilità private:** disattivate nelle impostazioni del repository GitHub.
  `SECURITY.md` indica un'issue senza dettagli come ripiego; attivarle è una scelta del proprietario.
- **LibriMela:** niente di aperto. T-01…T-07 chiuse (sotto); INV-060 non riprodotta; INV-061 e
  segnalazioni 13 e 14 chiuse nell'emulatore; sul Kindle restano da guardare in orizzontale.

## Riconciliazione finale con LibriMela (0.28.0)

Le due matrici finali dicono ora la stessa cosa. LibriMela attribuiva a Tascabile T-01…T-07
(`KNOWN_LIMITATIONS.md` §5 della 4.10.9); Tascabile attribuiva a LibriMela la segnalazione 14 e
INV-060/061. Ogni voce è stata controllata nel codice e nell'emulatore:

| Voce | Esito |
|---|---|
| T-01, T-02, T-04, T-05, T-06 | Difetti o mancanze reali di Tascabile: corretti nella 0.28.0, con test |
| T-03 | Già fatto (`plan` → `unread`): nessuna modifica |
| T-07, INV-061 | Prova C3 rifatta con Alfa (`final28/r16`–`r23`) |
| INV-060 | Non riprodotta con due copie di Tascabile caricate (`r24`) |
| Segnalazione 14 | Ancora presente in LibriMela 4.10.9, corretta da LibriMela nella 4.10.10 (`r30`) |
| Ultime release insieme | Tascabile 0.28.0 + LibriMela 4.10.10: OTA nei due ordini, dati identici (`s01`–`s06`, `t01`–`t06`) |

Nessun contratto nuovo: `updated_time` è il campo facoltativo della Content API MINOR 2 di
LibriMela 4.10.10, che Tascabile fornisce dalla 0.28.0. Il repository di LibriMela non è stato
modificato. Le voci T-0x restano scritte come aperte nei documenti di LibriMela finché la sua
sessione non li aggiorna: lo stato vero è questo.
