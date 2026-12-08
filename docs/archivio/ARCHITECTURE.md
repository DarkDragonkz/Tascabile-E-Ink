# Architettura · revisione di finalizzazione

Data: 07/12/2026. La mappa dei moduli, il flusso dei dati e le decisioni (ADR-001…ADR-011) sono in
[docs/ARCHITETTURA.md](../ARCHITETTURA.md). Qui c'è l'esito della revisione fatta durante la
finalizzazione: livelli, dipendenze, ciclo di vita, cosa è cambiato e cosa resta.

## Livelli

| Livello | Cartella | Dipende da | Non dipende da |
|---|---|---|---|
| Utilità | `util/` (url, text, serialize, json, html, fs, hash, sha256) | Lua e, dove serve, `ffi` | Tutto il resto |
| Rete | `network/` (http, transport_koreader, gateway, async, covers, status) | `util/` | `ui/`, `storage/` (tranne `covers` per la cache) |
| Fonti | `sources/` (base, registry, quattro fonti) | `network/`, `util/` | `ui/`, `storage/` |
| Dati | `storage/` (store, library, settings, backup, importer) | `util/` | `network/`, `ui/` |
| Download | `downloads/` (queue, worker, zip, spread, image_koreader) | `storage/`, `sources/`, `network/` | `ui/` |
| Nucleo | `core/` (context, model, updater) | tutti i livelli sotto | `ui/` (l'updater chiede conferme tramite l'`app` che riceve) |
| Interfaccia | `ui/` (app, schermate, componenti, ospiti LibriMela e SimpleUI) | `core/` e i livelli sotto | — |
| Lettore | `reader/bridge.lua` | `core/`, KOReader | — |

La regola è verificata con grep. Nessun modulo di `storage/`, `network/`, `sources/` o `downloads/`
richiede `tascabile/ui/`. Le eccezioni sono `require("ui/uimanager")` di KOReader in `queue.lua` (per
pianificare il tentativo successivo, sostituibile con `queue.schedule` nei test) e `logger`.

## Ciclo di vita (§14)

- **Context**: un solo oggetto per sessione di KOReader. Contiene impostazioni, libreria, coda e client
  di rete. `reload_gateway()` sostituisce il client del gateway quando cambiano indirizzo o token. Le
  fonti già distribuite seguono il cambio, perché leggono `ctx.gateway`.
- **Risultati asincroni legati alla configurazione** (0.23.0–0.25.0). Un risultato arrivato da un
  sottoprocesso viene applicato solo se l'oggetto gateway è ancora quello di partenza. Vale per:
  - un download (`gateway_at_start`);
  - «Verifica il Network Gateway»;
  - «Verifica connessione»;
  - `remember_gateway_status(..., from)`.
- **Coda**: lo stato è salvato in `queue.lua`. Un solo timer (`wake_token`) per l'attesa più breve; un
  timer vecchio non fa nulla se il token è cambiato. Pausa, ripresa e «Riprova» azzerano le attese dei
  capitoli. `network_back()` (risveglio, Wi-Fi) riprova subito ogni ambito fermo.
- **Schermate**: `App:task(owner, …)` lega i sottoprocessi alla schermata che li ha chiesti.
  `cancel_tasks` li annulla alla chiusura. Le schermate si iscrivono agli eventi della coda solo tra
  `on_enter` e `on_leave`.

## Cosa è cambiato nella finalizzazione

| Area | Prima | Dopo |
|---|---|---|
| Attese della coda | Un'attesa globale e un contatore della coda | Interruttori per ambito (`network`, `gateway`, `source:<id>`) e contatore per capitolo (ADR-011) |
| Sicurezza del trasporto | Verifica dei certificati lasciata a KOReader | `verify = "peer"` esplicito; richieste `verified` per gateway e aggiornamenti |
| Codice | 8 funzioni pubbliche mai chiamate, una locale | Tolte; `luacheck` in CI a 0 avvisi |
| Ordinamenti e salvataggio | Normalizzazione dei titoli a ogni confronto; chiavi ordinate anche nella parte array | Cache delle chiavi; `sorted_keys` solo fuori dalla parte array |
| Errori silenziosi | `verify_files` in un `pcall` muto | Errore nel registro di KOReader |

## Cosa resta, con il motivo

- **`ui/present.lua`**: apre i dialoghi al giro successivo di UIManager. È una difesa contro un vecchio
  difetto di `toast` già corretto; resta perché è innocuo e protegge da regressioni dello stesso tipo.
- **Chiave delle serie locali legata al percorso**: cambiarla richiederebbe una migrazione dei dati
  dell'utente. Non si cambiano dati utente per semplificare; il pulsante «Ricontrolla» basta a
  recuperare una cartella spostata.
- **Moduli grandi** (`ui/screens/series.lua`, `ui/components.lua`): dividerli adesso non correggerebbe
  difetti e rischierebbe regressioni senza prove sul dispositivo.
