# Tascabile E-Ink

Lettore di **manga e comics** per **KOReader**, pensato per il **Kindle Colorsoft**:
cerca, organizza, scarica e leggi direttamente dall'e-reader, senza computer,
smartphone o server sempre acceso.

- **Fonti:** MangaWorld (italiano), Atsumaru e WeebCentral (inglese), BatCave (inglese,
  tramite il tuo Network Gateway), Read Comics Online (inglese,
  oggi bloccata da Cloudflare: vedi sotto).
- **Una serie, più fonti** (come Paperback): la stessa serie su MangaWorld, Atsumaru e
  WeebCentral, letture per numero di capitolo su tutte le fonti.
- **Tracking AniList** (manga): avanti in automatico a fine capitolo, indietro solo con
  conferma, stati nei due sensi, importazione delle liste In lettura / Da leggere / In pausa.
- **Dentro LibriMela 4**: Tascabile è la sua scheda Esplora, nello stile Mela (Home, Libreria e
  Cronologia sono quelle di LibriMela); copertine protagoniste, layout paginati senza animazioni.
- **Lettura con il motore di KOReader** (zoom, ritaglio, doppia pagina, colore,
  luce, refresh), manga da destra a sinistra, ripresa dall'ultima pagina.
- **Download** in CBZ verificati, coda con pausa e ripresa, lettura online con cache: il capitolo si
  apre con le prime pagine mentre le altre arrivano, e il successivo si prepara da solo. Senza
  rete la coda aspetta; una fonte o un gateway irraggiungibili fermano solo i loro capitoli.

> **Stato: v0.50.1** (24/12/2026), con il design «Mela» in stile LibriMela 4 / Apple Books.
> Si usa dentro **LibriMela 4** (usa i componenti, i colori e le icone che la versione
> installata offre; provata fino alla 4.10.29); da sola offre Esplora e Altro. Logica, parser e flussi sono coperti da 467 test automatici; luacheck in CI
> senza avvisi. Le release 0.23.0–0.28.0 sono di finalizzazione: coda più robusta, sicurezza
> (certificati HTTPS sempre verificati, indirizzi, backup, CBZ) e, nella 0.28.0, le ultime
> richieste della Libreria di LibriMela (fonte locale, data di aggiornamento). La 0.28.1 corregge:
> «Segna tutto come letto» senza conferma, errore «Pagina della fonte cambiata», bianco e nero
> riconosciuto in un solo punto, chiamate a LibriMela protette, release in due job. La 0.29.0
> aggiunge AniList (accesso con `anilist.txt`) e le serie con più fonti; la 0.29.1 mostra le copertine in Gestisci fonti e legge
> `anilist.txt` anche a Tascabile già aperto; la 0.29.2 tiene la lista dei manga non trovati
> dall'importazione (toccando il riepilogo in Libreria); la 0.30.0 aggiunge la fonte MangaDot. Dopo la
> 0.30.0 Atsumaru ha preso il posto di MangaDot; lo spostamento delle serie offerto all'apertura
> (0.31–0.38) è stato tolto nella 0.39.0: le serie MangaDot si collegano a mano.
> Il design e i download veri (con un Network Gateway di prova) sono stati provati
> nell'emulatore di KOReader. Le prove sul Kindle sono registrate in
> [`docs/development/CHECKPOINT.md`](docs/development/CHECKPOINT.md); i limiti noti in
> [`docs/development/KNOWN_LIMITATIONS.md`](docs/development/KNOWN_LIMITATIONS.md) e i test in
> [`docs/TEST.md`](docs/TEST.md).

## Installazione

Requisiti: Kindle con jailbreak e **KOReader** installato: le versioni stabili degli ultimi
12 mesi, oggi dalla v2026.03 (riferimento v2026.07.1, pacchetto `kindlehf` per il Colorsoft).

Con **LibriMela** (facoltativo):
- **4.0** o più nuova perché le serie di Tascabile compaiano nella sua Libreria e si aprano con un
  tocco; **4.3** o più nuova anche per le azioni della pressione lunga (Content API 1.1);
- **4.10.28** o più nuova perché le copertine di Tascabile seguano la sua Correzione colori
  (UI API MINOR 7); per le schermate di Tascabile la 4.10.28 basta. Per leggere i capitoli
  è consigliata la **4.10.29** o più nuova: il suo lettore decide il lampo a colori pagina per
  pagina (nella 4.10.28 lampeggiavano anche pagine in bianco e nero).

1. Scarica `tascabile-e-ink-v<versione>.zip` dalla pagina
   [Releases](https://github.com/DarkDragonkz/Tascabile-E-Ink/releases) (o crealo con
   `python scripts/package.py`). Facoltativo: confronta l'hash con il file `.sha256`.
2. Estrai lo ZIP: contiene la cartella `tascabile.koplugin`.
3. Collega il Kindle al PC e copia `tascabile.koplugin` in `koreader/plugins/`
   (sul Kindle: `/mnt/us/koreader/plugins/tascabile.koplugin`).
4. Riavvia KOReader.
5. Apri **☰ (menu principale) → Tascabile**.

**Con LibriMela**: Tascabile si usa dentro LibriMela 4, nello stile Mela (vedi
[`docs/DESIGN.md`](docs/DESIGN.md)); le impostazioni si chiamano *Impostazioni Tascabile*
(rotella in Esplora). In *Aspetto* restano i **colori** (a colori o bianco e nero) e il
refresh. Dalla 0.40.0 non ci sono più gli stili Scaffale e Indice né i temi propri: una scelta
salvata prima si legge come Mela. Senza LibriMela attivo Tascabile si apre su Esplora
(Novità, ricerca, fonti) e Altro; Libreria e Cronologia sono quelle di LibriMela.

**SimpleUI:** dalla 0.37.0 Tascabile non si integra più con SimpleUI (scelta dell'utente,
13/12/2026): niente barre, moduli per la Home o serie nella sua Library. La vecchia guida
è in [`docs/archivio/SIMPLEUI.md`](docs/archivio/SIMPLEUI.md).

Con **LibriMela 4** (dalla v0.12.0-alpha.1) le serie compaiono nella Home e nella
Libreria di LibriMela accanto ai libri, senza patch: una voce per serie, con fonte e
capitoli nuovi. Dentro LibriMela, Tascabile usa le sue barre, il suo aspetto e i suoi
menu, e parte da Esplora: Novità, Download e Impostazioni si aprono come pagine; Libreria e
Cronologia sono quelle di LibriMela. Senza LibriMela, o con LibriMela spento, Tascabile apre
solo Esplora (fonti, ricerca, le tue serie e cataloghi) e Altro, con la riga «Per Libreria e Cronologia attiva
LibriMela»; i dati della libreria restano. I contratti sono nel
repository di LibriMela (`docs/development/CONTENT_API.md` e `UI_API.md`).

Il plugin non modifica firmware, jailbreak o file di sistema: scrive solo nelle sue
cartelle (vedi sotto).

### Prima prova sul Kindle (Fase 8)

1. Wi-Fi attivo → **Esplora → MangaWorld → Più letti**: devono comparire le copertine.
2. Apri una serie → **Inizia** → il capitolo si scarica e si apre; scorri qualche pagina
   (tocco a sinistra = avanti per i manga) e chiudi: Tascabile si riapre con il
   capitolo in **Continua a leggere**.
3. **Download** di 2–3 capitoli, poi Wi-Fi spento: devono aprirsi dalla scheda e dal
   FileManager (`/mnt/us/Tascabile/Manga/…`).
4. Novità v0.2.0: riscarica un capitolo con doppie pagine (es. One Piece 180 su
   MangaWorld, dopo averlo eliminato) e controlla che ogni tavola sia una pagina
   intera; arriva all'ultima pagina e prova *Capitolo successivo*; con la modalità
   notte di KOReader attiva apri Tascabile e controlla che sia invertito come LibriMela.
5. Se qualcosa non va: screenshot (gesture o *Strumenti → Screenshot*) e il file
   `/mnt/us/koreader/crash.log`.

## Aggiornamento

Dalla v0.7.0 gli aggiornamenti arrivano dal Kindle:

- **Automatico**: all'apertura di Tascabile, al massimo una volta al giorno e solo se
  il Wi-Fi è già acceso, il plugin chiede a GitHub l'ultima release stabile di
  [questo repository](https://github.com/DarkDragonkz/Tascabile-E-Ink/releases). Se è
  più recente propone **Installa**: niente si installa senza conferma.
- **A mano**: *Altro → Aggiornamenti → Controlla aggiornamenti* (dentro LibriMela:
  *Impostazioni Tascabile → Aggiornamenti*, oppure la riga di Tascabile in *Altro →
  Aggiornamenti* di LibriMela). *Controllo automatico*, nella stessa pagina, lo spegne.
- Installazione: lo ZIP si usa solo se il suo SHA-256 coincide con il file `.sha256`
  della stessa release e se la versione al suo interno coincide con il tag; la cartella
  del plugin viene sostituita (con ripristino di quella vecchia in caso di errore) e
  KOReader va riavviato. Libreria, progressi e impostazioni stanno in
  `koreader/settings/tascabile/` e non vengono toccati.
- L'unica richiesta è a `api.github.com` / `github.com` e non contiene dati
  dell'utente. Mai codice dall'ultimo commit di un ramo.
- Dalla 0.25.0 il certificato HTTPS di GitHub viene sempre verificato: se KOReader non ha
  un bundle di certificati, l'aggiornamento non parte e lo dice. Vedi
  [`SECURITY.md`](SECURITY.md).

A mano, come prima: sostituisci la cartella `koreader/plugins/tascabile.koplugin` con
quella nuova e riavvia KOReader.

**Dalla v0.11.1 alla 0.12:** la v0.12.0 è una versione stabile, quindi l'aggiornamento
della v0.11.1 la propone (le 0.12.0-alpha andavano installate a mano).

### Pubblicare una versione (sviluppo)

Aggiorna `Context.VERSION` e `CHANGELOG.md`, fai commit e push, controlla con
`scripts/check_release.sh X.Y.Z`, poi crea il tag `vX.Y.Z` su `main` e pubblicalo: la CI esegue sintassi, luacheck e test, ricostruisce lo ZIP (non compresso, così
il plugin lo legge senza librerie esterne) e pubblica la release con il file `.sha256`.
Un tag con «-» (es. `v0.12.0-alpha.4`) diventa una prerelease, che l'aggiornamento
automatico non vede finché non viene resa «latest» a mano su GitHub. Passi completi in
[`CONTRIBUTING.md`](CONTRIBUTING.md).

## Disinstallazione

- Elimina `koreader/plugins/tascabile.koplugin` (oppure disattivalo da
  *Strumenti → Altri strumenti → Gestione plugin*).
- Facoltativo: elimina anche `koreader/settings/tascabile/` (libreria e cache) e
  `/mnt/us/Tascabile/` (capitoli scaricati). I CBZ restano leggibili da KOReader.

## Dove sono i file

| Cosa | Percorso sul Kindle |
| --- | --- |
| Plugin | `/mnt/us/koreader/plugins/tascabile.koplugin/` |
| Libreria, impostazioni, coda, copertine, cache | `/mnt/us/koreader/settings/tascabile/` |
| Capitoli scaricati (configurabile in Altro) | `/mnt/us/Tascabile/Manga/` o `/mnt/us/Tascabile/Comics/`; i nuovi percorsi includono identificatori di serie e capitolo, quelli già registrati restano utilizzabili |
| Backup ed esportazioni | nella cartella dei download |

## Fonti e limiti

| Fonte | Lingua | Stato (28/11/2026) |
| --- | --- | --- |
| MangaWorld | Italiano | Raggiungibile da client HTTP semplice; il sito ora è su `mangaworld.me` ed è HTML puro (i parser sono nuovi). |
| Atsumaru (`atsu.moe`) | Inglese | Raggiungibile (12/12/2026) senza gateway: API JSON con l'id AniList in ogni scheda, solo fumetti (i romanzi del sito si scartano), copertine WebP/JPG. Lista dei capitoli leggera (One Piece: 282 KB). L'id di un capitolo è il suo numero: il gruppo di traduttori si sceglie al download. |
| MangaDot | Inglese | **Tolta il 12/12/2026** (più lingue, capitoli che cambiavano identità con il gruppo). Le serie restano in Libreria «non più disponibili», con letture, download e id AniList; si collegano a un'altra fonte a mano da «Gestisci fonti» o si tolgono dalla Libreria (lo spostamento automatico su Atsumaru è stato tolto nella 0.39.0). |
| WeebCentral | Inglese | Raggiungibile; Tascabile distanzia le richieste (≥ 2 s) e scarica un capitolo alla volta. |
| Read Comics Online | Inglese | **Verifica Cloudflare** su ogni pagina per i client non browser: KOReader non può completarla e Tascabile **non la aggira**. La fonte è visibile con l'avviso. Se il tuo Network Gateway ha la fonte nel suo registro, le pagine passano dal gateway e, quando dichiara `images: true`, anche tavole e copertine (dalla 0.21.0). |
| BatCave | Inglese | Solo tramite il **tuo Network Gateway** (dal 30/11/2026): pagine, copertine e immagini passano dal tuo server. Senza gateway la fonte mostra un errore esplicito. Vedi [`docs/GATEWAY.md`](docs/GATEWAY.md). |

Tascabile legge solo pagine pubbliche, non aggira DRM, paywall, CAPTCHA o verifiche
anti-bot, non esegue codice dei siti e non invia dati a terzi. Non c'è un'opzione per i
contenuti per adulti (dalla 0.36.2). Ogni fonte mostra quello che mostra il suo sito in modalità
normale:
- Atsumaru segue il suo «Safe» alla lettera: un titolo Hentai o Smut che il sito non segna 18+ può
  comparire;
- WeebCentral chiede al sito solo le serie non per adulti;
- MangaWorld mostra tutto il sito principale. I contenuti per adulti di MangaWorld sono su un sito
  a parte, che Tascabile non usa (decisione dell'utente, 0.37.1).
Sei responsabile del rispetto dei termini delle fonti e dei diritti sui contenuti.

## Sviluppo

```text
luajit tests/run.lua                   # test (Linux, CI)
luacheck --no-color tascabile.koplugin tests scripts   # regole in .luacheckrc
python -m pip install lupa             # Windows: LuaJIT 2.1 incorporato
python scripts/lua.py tests/run.lua    # test su Windows
luajit scripts/check_syntax.lua .      # controllo sintattico
python scripts/package.py              # ZIP installabile in dist/
```

Struttura, decisioni e regole: [`docs/ARCHITETTURA.md`](docs/ARCHITETTURA.md),
[`docs/DESIGN.md`](docs/DESIGN.md), [`docs/archivio/RICERCA.md`](docs/archivio/RICERCA.md) e
[`AGENTS.md`](AGENTS.md). Come contribuire e pubblicare una release:
[`CONTRIBUTING.md`](CONTRIBUTING.md); segnalazioni di sicurezza: [`SECURITY.md`](SECURITY.md).
La CI (`.github/workflows/ci.yml`) esegue controllo sintattico, luacheck, test e pacchetto a
ogni push e pubblica la release sui tag `v*`.

## Licenza

**AGPL-3.0-or-later** (come KOReader). Attribuzioni in
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md). Progetto separato dal repository
[Tascabile per Paperback](https://github.com/DarkDragonkz/Tascabile).
