# Stato della release 0.12.0

Data: 07/12/2026.

## Pubblicazione

| Voce | Stato |
|---|---|
| Versione | `Context.VERSION = "0.12.0"`, sezione `[0.12.0]` in `CHANGELOG.md` |
| Tag | `v0.12.0` sul commit 17bd732 del ramo `feature/librimela-content` |
| CI «CI e release» | run 47722029770: `check` e `release` riusciti |
| Release GitHub | `v0.12.0`, non bozza, non prerelease, **latest** |
| File | `tascabile-e-ink-v0.12.0.zip` e `.zip.sha256` (costruiti dalla CI) |
| `main` | **non ancora aggiornato**: il merge del ramo su `main` va chiesto all'utente |

Nota: lo ZIP costruito su Windows ha un hash diverso da quello della CI (Linux). L'hash che conta è
quello pubblicato con la release; il controllo in emulatore qui sotto lo ha verificato.

## Prova di aggiornamento (emulatore, profilo isolato nuovo `ko_home_iso_upd2`)

1. Installata la release **v0.11.1** (hash verificato con `sha256sum -c`) nel KOReader isolato;
   profilo nuovo con libreria e impostazioni di prova (tema Paper, nessun gateway).
2. Altro → Controlla aggiornamenti: «È disponibile Tascabile E-Ink 0.12.0 (installata: 0.11.1)»,
   con le note del CHANGELOG.
3. Installa: «Tascabile aggiornato alla versione 0.12.0 (SHA-256 verificato)».
   Il plugin installato coincide con il repository (in più solo LICENSE e THIRD_PARTY_NOTICES).
4. Riavvio: Altro mostra **v0.12.0**, tema **Mela**; «Continua a leggere» conserva One Piece
   (cap. 181, 10%) e Capes (#1, 2%).

Avvio senza ricopiare il plugin del repo: `NOSYNC=1 scripts/emu-iso.sh start …`.

## Non verificato

- Aggiornamento sul Kindle vero (si fa dall'app, dalla Release).
- Aggiornamento dalle 0.12.0-alpha (stessa logica di confronto, coperta dai test automatici).
