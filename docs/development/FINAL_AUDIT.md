# Audit finale

Tascabile E-Ink è finito sul PC: la 0.26.0 chiude la finalizzazione senza funzioni nuove. Restano le
prove sul Kindle (K1–K13), che **non** sono dichiarate superate.

Data: 07/12/2026. Release finale: **0.26.0**.

## In breve

| Area | Esito | Dove |
|---|---|---|
| Affidabilità della coda | Errori divisi per ambito (rete, gateway, fonte, capitolo); il gateway cambiato riparte da zero | `downloads/queue.lua`, matrice §Funzionale |
| Sicurezza | 3 problemi della revisione di sicurezza, T1 (TLS) e 8 della revisione indipendente: tutti corretti | [SECURITY_REVIEW.md](SECURITY_REVIEW.md) |
| Network Gateway | Diagnostica per passo (server, token), errori TLS distinti, `protocol` facoltativo proposto. Server non modificato | `docs/GATEWAY.md` |
| Integrità dei dati | Nessun dato utente cancellato o migrato; i backup si leggono senza eseguire codice | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Prestazioni | Misure nell'emulatore; nessuna regressione | [PERFORMANCE_REPORT.md](PERFORMANCE_REPORT.md) |
| Qualità del codice | luacheck 0 avvisi su 87 file; 8 funzioni morte tolte | [ARCHITECTURE.md](ARCHITECTURE.md) |
| Compatibilità | Emulatore: Paperwhite in bianco e nero, notte, orizzontale, SimpleUI 3.1.1, LibriMela 4.1.2 e 4.10.6 | `Tascabile_Final/compat` |
| Test | 259 test, 0 falliti; 15 esecuzioni di fila senza errori | [FINAL_TEST_REPORT.md](FINAL_TEST_REPORT.md) |
| Documentazione | README, AGENTS, STATO, TEST, ARCHITETTURA, CONTRIBUTING, SECURITY, modelli di issue e PR, questi report | [FINALIZATION_MATRIX.md](FINALIZATION_MATRIX.md) |

## Release della finalizzazione

| Release | Contenuto | CI |
|---|---|---|
| 0.23.0 | Coda per ambito, interfaccia, prestazioni, luacheck nella CI | run 47907799661 |
| 0.24.0 | SEC-001, SEC-002, SEC-003, T4 | run 47908876959 |
| 0.25.0 | Verifica dei certificati HTTPS (T1), diagnostica del gateway, codice morto | run 47910439870 |
| 0.26.0 | Correzioni delle prove di compatibilità e della revisione indipendente, report finali | vedi `RELEASE_STATUS.md` |

Ogni release: non bozza, ZIP e `.sha256` costruiti dalla CI sul tag, `Context.VERSION` uguale al tag.

## Revisione indipendente

Dopo la 0.25.0 un revisore separato ha letto il codice cercando regressioni. Ha trovato 8 problemi;
tutti sono corretti nella 0.26.0 con un test.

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

## Vincoli rispettati

- Nessuna funzione nuova (fonti, tracciamento esterno, lettura riquadro per riquadro).
- Repository di LibriMela non modificato: i problemi sono in `LIBRIMELA_API_REQUESTS.md`
  (segnalazione 14: Libreria in orizzontale nella 4.10.6).
- Server del Network Gateway non modificato: la proposta del campo `protocol` è in `docs/GATEWAY.md`.
- Nessun force push, nessun ramo cancellato, nessuna release sovrascritta. Licenza AGPL-3.0 invariata.
- Nessun indirizzo o token reale del gateway in documenti, screenshot o pacchetti. Screenshot solo con
  contenuti di prova.

## Cosa resta

- **Prove sul Kindle K1–K13:** elenco in [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md).
- **Limiti accettati:** nessuna firma degli aggiornamenti oltre lo sha256; nomi DNS che puntano alla
  rete locale; copertine limitate in byte; token in chiaro sul dispositivo.
- **Segnalazioni di vulnerabilità private:** disattivate nelle impostazioni del repository GitHub.
  `SECURITY.md` indica un'issue senza dettagli come ripiego; attivarle è una scelta del proprietario.
- **LibriMela:** segnalazione 14, INV-060, INV-061, da risolvere nel suo repository.
