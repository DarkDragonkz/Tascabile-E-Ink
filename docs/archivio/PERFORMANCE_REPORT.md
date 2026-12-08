# Prestazioni · finalizzazione

Data: 07/12/2026. Misure del modello (libreria, capitoli, coda, salvataggio) con `tests/bench.lua`
(LuaJIT in WSL, PC). **Non sono tempi del Kindle**: indicano dove il codice spende e se una modifica
peggiora, non quanto aspetta l'utente sul dispositivo.

```powershell
wsl -d Ubuntu-24.04 -- bash -c "cd <repo> && luajit tests/bench.lua"
```

## Prima e dopo

«Prima» è la 0.22.1; «dopo» è la 0.25.0 (le correzioni sono della 0.23.0, b62f063).

| Operazione | 0.22.1 | 0.25.0 | Cosa è cambiato |
|---|---|---|---|
| `Library:list` di 303 serie, per titolo | 7,26 ms | 0,22–0,34 ms | La chiave di ordinamento del titolo si calcola una volta per titolo e resta in cache (svuotata oltre 5000 voci), non a ogni confronto |
| `Library:save` (303 serie + 3 serie da 100–3000 capitoli) | 62,4 ms | 43–59 ms | `serialize` ordina solo le chiavi fuori dalla parte array e non controlla più ogni chiave numerica. La variazione dipende dalla scrittura su disco Windows da WSL |
| `serialize.encode` della libreria | — | 5,2–5,9 ms | |
| `serialize.decode` della libreria | — | 12,5–13,7 ms | |
| `Library.open` (rilettura) | — | 13,8–18 ms | |
| `set_chapters` di 3000 capitoli | 0,43–0,88 ms | 0,73 ms | invariato |
| `Queue:enqueue` di 500 capitoli | 5,6–8,8 ms | 4,3 ms | invariato nell'algoritmo |
| `Queue:_next_job` con 500 in coda e una fonte ferma | — | 0,10–0,40 ms | Nuovo: gli interruttori per ambito saltano i capitoli della fonte ferma senza tentarli |
| Memoria Lua dopo le misure | 5 MB | 5 MB | |
| `library.lua` su disco | 99 kB | 99 kB | |

Interfaccia con gli stub di KOReader, serie da 3000 capitoli: apertura della scheda 3 ms, ultima pagina
5 ms. Nell'emulatore (0.19.0, One Piece con 1203 capitoli) la scheda si apriva in circa 0,45 s
compreso il disegno.

## Costi aggiunti nella 0.27.0

- **Controllo DNS:** una risoluzione in più per host, ricordata 5 minuti (`Http.DNS_TTL`), prima
  delle richieste a fonti, immagini e GitHub. La risoluzione del sistema è di solito in cache;
  sul Kindle è da misurare con le fonti reali (K12).
- **Copertine:** lettura dell'intestazione (al massimo 2 MB, di solito i primi KB) prima di
  rinominare il file; nessuna decodifica in più.
- Benchmark della 0.27.0 nello stesso intervallo della 0.25.0 o sotto: `Library:list` per titolo
  0,18 ms, `Library:save` 39,6 ms, `serialize.decode` 12,6 ms, `Queue:enqueue` di 500 capitoli
  3,3 ms (`Tascabile_Final/evidenze/benchmark-0.27.0.txt`). Il codice misurato non è cambiato.

## Cosa resta da misurare sul Kindle

- Tempi di apertura della Libreria, della scheda e di un capitolo sul Colorsoft e sul Paperwhite.
- Memoria di KOReader con la coda di download attiva e con la Libreria di LibriMela aperta.
- Batteria durante un download lungo.
- Durata del salvataggio della libreria sulla memoria del Kindle (su PC è dominata dalla scrittura).

Sono nell'elenco «Da verificare sul Kindle» di [KNOWN_LIMITATIONS.md](../development/KNOWN_LIMITATIONS.md).
