---
name: koreader-release-engineering
description: Release di LibriMela e Tascabile E-Ink. Copre versione, CHANGELOG «Non rilasciato», tag, pacchetto ZIP con SHA-256, workflow di release su GitHub, aggiornamento automatico dall'app (updater) provato nei due ordini, licenze nel pacchetto. Usala quando l'utente chiede di pubblicare, fare una release, un tag o una nuova versione; quando decidi se una modifica merita una release; quando tocchi `build.py`, `package.py`, `release.yml`, `ci.yml`, `CHANGELOG.md`, `updater.lua` o `THIRD_PARTY_NOTICES.md`; quando una release è fallita o l'aggiornamento dal Kindle non la trova.
---

# Release di LibriMela e Tascabile

Una release è un pacchetto che l'utente installerà sul Kindle, e il suo aggiornamento automatico
lo proporrà a ogni avvio. Per questo una release **raccoglie**: molte correzioni, provate, in una
versione sola.

## Meno release, che raccolgono più correzioni

È una decisione dell'utente dell'08/12/2026 (`DECISIONS.md` D77 di LibriMela, `CLAUDE.md`). Il
motivo: 34 tag `v4.*` in due giorni, e le versioni provate sul Kindle non si distinguevano più
dalle altre.

- Ogni modifica visibile sul dispositivo va subito in «Non rilasciato» del `CHANGELOG.md`. La
  release arriva quando quella sezione ha raccolto abbastanza da meritare una prova sul Kindle.
- **Il lavoro solo sui documenti non ha tag e non ha release.** Non ha nemmeno una voce nel
  CHANGELOG, che registra ciò che si vede sul dispositivo (`CONTRIBUTING.md` di LibriMela).
- Per provare un pacchetto senza pubblicarlo, usa lo ZIP che la CI carica come artefatto a ogni
  push. Tascabile l'ha deciso così per le parti pesanti (`NEXT_TASKS.md` §7: «pacchetti di prova
  intermedi (ZIP della CI, non release)»).
- Il controllo automatico degli aggiornamenti resta acceso (D77).

Chi decide di pubblicare:

| LibriMela | Tascabile |
|---|---|
| `CONTRIBUTING.md`: «Solo il manutentore pubblica le release». `CLAUDE.md` rimanda la procedura a `CONTRIBUTING.md` e non dice che l'assistente possa creare un tag da solo: **chiedi all'utente** prima del tag | `AGENTS.md` §2: tag e release ordinarie in autonomia, con l'aggiornamento provato nell'emulatore nei due ordini con LibriMela. Vale comunque la regola «meno release» |

## Una release pubblicata non si tocca

Una release pubblicata non si sovrascrive e non si cancella: una correzione è una versione nuova
(`CONTRIBUTING.md` di LibriMela; in Tascabile la regola non è scritta: **da verificare**). Niente force
push (`CLAUDE.md`, `AGENTS.md` §2), niente tag riscritti. Se il workflow
fallisce prima di pubblicare, correggi la causa con un commit nuovo. Rifare il tag di una versione
che GitHub non ha mai pubblicato è un caso **da verificare** con l'utente.

## Il tag è la versione scritta nel codice

Il tag `vX.Y.Z` deve coincidere con la versione dentro il plugin. La CI lo controlla e si ferma,
e anche l'updater rifiuta un pacchetto la cui versione interna è diversa dal tag. I file da
cambiare per plugin sono in `references/riferimenti.md`. In LibriMela `tools/build.py` si ferma
se i tre numeri non coincidono.

Un tag con «-» (`v4.0.0-alpha.9`) diventa una **prerelease**: non è mai «latest», quindi
l'aggiornamento dal Kindle non la propone. Serve per una prova sul Kindle prima della stabile.

## Due job: chi costruisce non pubblica

I due workflow di release hanno la stessa forma (supply chain, LibriMela 4.10.7):

1. il job che costruisce esegue i controlli, i test e il pacchetto, con un token in sola lettura;
2. il job che pubblica non esegue codice del progetto. Scarica l'artefatto, lo verifica con
   `sha256sum -c` e crea la release con lo ZIP e il suo `.sha256`.

Le action sono fissate per commit. Tieni questa separazione in ogni modifica ai workflow: il
permesso `contents: write` sta solo nel job che pubblica.

## L'aggiornamento dall'app

I due updater seguono le stesse regole (intestazioni di `librimela/updater.lua` e
`tascabile/core/updater.lua`):

- solo `releases/latest` del proprio repository: mai bozze, prerelease o un ramo;
- lo ZIP si installa solo se il suo SHA-256 coincide con il `.sha256` della stessa release, se
  contiene i file essenziali e se la versione scritta dentro coincide con il tag;
- controllo automatico al massimo una volta al giorno, solo con la rete già attiva;
  l'installazione chiede **sempre** conferma; poi KOReader si riavvia.

Per questo i nomi degli asset e la forma del tag fanno parte del contratto con i Kindle già
installati: l'updater ricava il nome dello ZIP dal tag (`parseRelease`, `parse_release`). Con un
nome diverso, ogni versione già installata risponde «La release … non contiene…» e non si
aggiorna più. Le differenze fra i due updater
(cartella `.old`, limiti, riavvio) sono in `references/riferimenti.md`. Se cambia `updater.lua` di
LibriMela, rifai i casi di regressione elencati in `CONTRIBUTING.md`. Gli agganci che un plugin
usa per l'aggiornamento dell'altro sono nella skill `koreader-plugin-integration`.

## Dopo la pubblicazione: l'aggiornamento nei due ordini

Una release si considera pronta quando l'aggiornamento dall'app è riuscito nell'emulatore e i dati
dell'utente sono rimasti identici. «Due ordini» vuol dire: prima LibriMela poi Tascabile, e il
contrario. Il dettaglio è in `references/procedure.md` §4.

| LibriMela | Tascabile |
|---|---|
| Prova E-3 (`CONTRIBUTING.md`): aggiornamento dall'app e confronto prima/dopo di impostazioni, `history.lua`, `.sdr` e statistiche. Due ordini con Tascabile: `docs/08-matrice-compatibilita.md` li registra per la 4.10.10 | Due ordini con LibriMela dopo ogni release (`AGENTS.md`, `CONTRIBUTING.md` passo 6). Ultima prova: 0.30.0 con LibriMela 4.10.13 (`CHECKPOINT.md`) |

L'installazione sul Kindle la fa solo l'utente. Il suo esito va nella tabella «Prove sul Kindle»:
vedi skill `koreader-emulator-testing`.

## Licenze nel pacchetto

Ogni ZIP porta `LICENSE` dentro la cartella del plugin. `THIRD_PARTY_NOTICES.md` sta dentro la
cartella del plugin in Tascabile e alla radice del pacchetto completo in LibriMela. Ogni font di
LibriMela ha accanto il proprio `OFL.txt` o `LICENSE.txt`. Il contenuto esatto dei pacchetti è in
`references/riferimenti.md`. Un componente di terze parti nuovo (font, codice,
icone) entra in `THIRD_PARTY_NOTICES.md` nello stesso commit che lo aggiunge. LibriMela è
GPL-3.0-or-later, Tascabile AGPL-3.0-or-later.

## Dove leggere il resto

- `references/procedure.md`: decidere se pubblicare, release di LibriMela, release di Tascabile,
  prova dell'aggiornamento nei due ordini, cosa fare se una release fallisce.
- `references/riferimenti.md`: dove sta il numero di versione, formato del CHANGELOG, contenuto
  dei pacchetti e asset, workflow, confronto dei due updater, prove già registrate.
- Controlli e test che precedono ogni release: skill `koreader-emulator-testing`.
- Versioni di KOReader supportate e `tools/koreader-versions.txt`: skill `koreader-development`.
