> **Archivio.** Dalla 0.37.0 (13/12/2026) Tascabile non si integra più con SimpleUI: decisione
> dell'utente. Questa guida descrive come funzionava fino alla 0.36.x.

# Tascabile nella barra di SimpleUI

> **Dalla v0.9.0 Tascabile si integra in SimpleUI da solo** (sezione qui sotto). I passi
> più in basso servono a creare la scheda «Fumetti e Manga» nella barra di SimpleUI e a
> darle l'icona di Tascabile.
>
> **v0.11.0:** Home e Library di SimpleUI diventano l'unico posto per
> libri, manga e comics. Serve una piccola estensione di SimpleUI, consegnata a parte
> come patch: vedi la sezione seguente.

## Home e Library unificate (v0.11.0)

KOReader legge, Tascabile gestisce fonti, serie, capitoli, download e novità, SimpleUI
mostra tutto in un posto solo. La scheda di Tascabile nella barra resta **facoltativa**.

### Cosa cambia per chi legge

- **Library di SimpleUI:** accanto a libri e cartelle compaiono le serie di Tascabile
  (anche quelle senza capitoli scaricati), **una voce per serie**, con la didascalia
  «Cap. 181 · 30%» (percentuale *del capitolo*, mai della serie) o «3 nuovi · …». I CBZ
  dei capitoli che Tascabile sa di aver creato non compaiono come libri a parte.
  Niente file finti: le serie sono voci della lista, non documenti.
- **Filtri** nel foglio della Library (pressione lunga sulla scheda «Library» in alto):
  Tutti · Libri · Manga · Comics, e «Disponibili offline». Vista, ordinamento, raccolte
  e navigazione per autore/serie/tag restano quelli di SimpleUI; filtro e ordinamento
  restano salvati.
- **Ricerca** (lente della Library): trova libri e serie insieme; la ricerca nelle fonti
  è una riga separata, «Cerca «…» nelle fonti di Tascabile».
- **Toccando una serie** si apre la sua scheda dentro le barre di SimpleUI, con la
  scheda Library accesa. «Indietro» torna alla Library nella stessa cartella e pagina;
  dopo la lettura di un capitolo si torna alla scheda, poi alla Library.
  **Pressione lunga:** Riprendi, Apri la scheda, Mostra le novità.
- **Scheda della serie:** copertina compatta, un'azione principale, poi «In libreria»,
  «Scarica» e «Dettagli» (trama, generi, fonte, altri titoli). Filtro dei capitoli
  Tutti / Non letti / Scaricati / Nuovi, ordine, «In lettura», «Vai a…».
- **Dal foglio della Library**: Esplora fonti, Novità, Download, Impostazioni di
  Tascabile. Le Novità sono un elenco (copertina piccola, titolo, fonte, «3 nuovi»):
  il tocco apre la serie già filtrata sui capitoli nuovi.
- **Home:** modulo «Continua a leggere: libri, manga e comics» (categoria Books del
  configuratore della Home, spento finché non lo aggiungi). Libri e serie insieme, una
  voce per serie, in ordine di lettura; il tocco riprende (libro → lettore, serie → il
  capitolo indicato da «Continua», o la scheda se non c'è nulla da riprendere).
  Libri finiti e file cancellati non compaiono. Pressione lunga: il menu dei libri di
  SimpleUI, o Riprendi / Apri la scheda / Mostra le novità per una serie. Aperta dalla
  Home, la scheda della serie accende la scheda Home e «indietro» torna lì.

### Come si riconoscono serie e file (niente nomi)

- Una serie è la sua chiave `fonte:id`: due serie con lo stesso titolo da fonti diverse
  restano due voci.
- Un CBZ è «di Tascabile» solo se il suo percorso è registrato nella libreria di
  Tascabile (`library.paths`) **e** la serie è in libreria. Un CBZ spostato, un fumetto
  locale non gestito da Tascabile o i file di una serie tolta dalla libreria restano
  libri normali della Library.
- I duplicati si tolgono solo nella vista; nessun file viene spostato o cancellato.

### Requisiti e versioni

| Componente | Versione |
|---|---|
| Tascabile | 0.11.0 |
| SimpleUI | 3.1.1 (commit `f237b22` di `main`) **+ patch `feat/external-content`** |
| KOReader | quello già usato (riferimento v2026.07.1 `kindlehf`) |

- **Senza la patch** (SimpleUI ufficiale) Tascabile funziona come la v0.10.1: scheda
  nella barra e moduli della Home; la Library resta solo di SimpleUI. Il nuovo modulo
  «Continua a leggere» funziona anche senza la patch.
- **Senza SimpleUI** Tascabile funziona come sempre, da solo.
- La patch non contiene nulla di Tascabile: è un registro generico di «fornitori di
  contenuti» (`features/library/sui_external_content.lua`, `API_VERSION = 1`) che
  qualsiasi plugin può usare; senza fornitori registrati non cambia nulla.

### Installazione (quando lo decidi tu)

1. SimpleUI: applica la patch al tuo checkout di SimpleUI
   (`git am 0001-*.patch` sul commit `f237b22`) oppure copia la cartella
   `simpleui.koplugin` già patchata, poi copia `simpleui.koplugin` in
   `koreader/plugins/` sul Kindle.
2. Tascabile: copia `tascabile.koplugin` dallo ZIP in `koreader/plugins/`.
3. Riavvia KOReader.
4. Attivazione: le serie compaiono subito nella Library. Per la Home: Impostazioni di
   SimpleUI → Home Screen → Edit Home Screen Layout → pagina → Add Module → Books →
   «Continua a leggere: libri, manga e comics». Puoi togliere «Recent Books» e
   «Tascabile: fumetti e manga in lettura» se non ti servono più: lo decidi tu,
   Tascabile non tocca il tuo layout né le tue schede.

### Tornare indietro

- Rimetti la cartella `simpleui.koplugin` originale (o `git checkout main` nel checkout)
  e riavvia: la Library torna quella di prima. Le impostazioni dei filtri
  (`simpleui_ext_kind_filter`, `simpleui_ext_offline_only`) restano inutilizzate e non
  danno fastidio.
- Per Tascabile: rimetti la v0.10.1 (release GitHub). Libreria, progressi, raccolte e
  download non cambiano formato in questa versione.
- Il modulo «Continua a leggere» si toglie dal configuratore della Home.

### Contratto per altri plugin (SimpleUI → fornitori)

Descritto in testa a `features/library/sui_external_content.lua`. In breve: un
fornitore registra `{ id, label, items(), open(key, ctx), actions?, owns?, menu?,
search_online?, search_label? }`; `items()` risponde solo da memoria o file locali
(niente rete mentre la Library si disegna); `changed(id)` chiede a SimpleUI di
rileggere; `keepLibrary(widget)` fa sì che, chiudendo la finestra aperta dal fornitore,
resti la Library. Ogni voce: `key, title, kind, caption?, authors?, cover_file?,
recent_time?, added_time?, offline, unread?, search_text?`.

## Novità della v0.10.0

- Le colonne della Libreria sono quelle scelte in Tascabile (Libreria → icona della
  vista, o lo stile), non più 3 fisse.
- Il modulo «Fumetti e manga» adatta numero e misura delle copertine allo spazio che
  SimpleUI gli dà (riga intera, metà o meno); le azioni rapide vanno su due righe in una
  colonna stretta. Toccando una copertina si apre lo stesso capitolo proposto da
  «Continua» nella scheda della serie. Dopo la lettura percentuale, capitolo e ordine si
  aggiornano quando SimpleUI ridisegna la sua Home (nessun listener in più).
- Colori: il modulo segue la scelta «Bianco e nero» di Tascabile (Altro → Aspetto →
  Colori) e la modalità notte di KOReader.
- In Altro, «Modalità autonoma» raccoglie stile e tema che valgono quando Tascabile è
  aperto senza SimpleUI.
- La coda dei download si apre dall'icona ↓ nella barra della Libreria (con il numero
  dei capitoli da scaricare).

## Nome della scheda e lingua della barra (facoltativo)

Tascabile non cambia la barra di SimpleUI: nome e icona della scheda sono tuoi.

- **Rinominare la scheda** (es. da «Fumetti e…» a «Fumetti»): Impostazioni di SimpleUI →
  Azioni rapide → Azioni rapide personalizzate → tocca l'azione di Tascabile → **Nome**
  → Salva. Un nome corto (6–8 lettere) non viene troncato con «…».
- **Lingua uniforme della barra**: le altre schede (Library, Settings, History…) usano
  la lingua di KOReader. Per averle in italiano: menu in alto → Impostazioni (icona
  dell'ingranaggio) → Lingua → Italiano, poi riavvia KOReader.

## Integrazione automatica (v0.9.0)

Quando SimpleUI è attivo, Tascabile usa due API pubbliche di SimpleUI per i plugin
esterni (non modifica SimpleUI e non scrive le sue impostazioni):

1. **Barre di SimpleUI attorno a Tascabile** (`BarInjection` di `infra/sui_core`):
   toccando la scheda di Tascabile, Tascabile si apre tra la barra di stato e la barra
   delle schede di SimpleUI, con la sua scheda evidenziata. Le sezioni diventano schede
   nella barra del titolo, come «Library · Authors · Series · Tags» di SimpleUI:
   **Libreria · Novità · Esplora · Altro**. La Home di Tascabile non c'è: il suo posto lo
   prendono i moduli qui sotto; *Cronologia* è in **Altro**. Aspetto di SimpleUI: fondo
   bianco, carattere di SimpleUI, copertine con bordo nero e ombra, pallino nero con i
   capitoli nuovi, bandierina con la percentuale, pulsante nero e pulsanti grigi,
   «Pagina 1 di N». Toccando un'altra scheda di SimpleUI, Tascabile salva e si chiude.
2. **Moduli per la Home di SimpleUI** (`modules/moduleregistry`): in *Impostazioni di
   SimpleUI → Home Screen → Edit Home Screen Layout → pagina → Add Module*:
   - **Books → «Tascabile: fumetti e manga in lettura»**: fino a 5 copertine delle
     serie in lettura con percentuale e capitolo; tocco = riprende il capitolo,
     pressione lunga = apre la scheda della serie in Tascabile;
   - **Shortcuts → «Tascabile: azioni rapide»**: Cerca, Libreria, Novità, Download.
   La Home di SimpleUI non va a pagina da sola: se i moduli non entrano, spostane uno su
   un'altra pagina dal Layout Editor.

**Senza SimpleUI** (o con una versione senza queste API) Tascabile funziona come prima:
finestra propria con la sua Home, la barra in basso e gli stili A, B, C.

Provato nell'emulatore il 05/12/2026 con SimpleUI 3.1.1, su Colorsoft e Paperwhite:
apertura dalla scheda, schede in alto, Libreria, Novità, Altro con Cronologia, scheda
della serie, aggiunta dei due moduli dal menu di SimpleUI, tocco su una copertina del
modulo (il capitolo si riapre) e sulle azioni rapide, ritorno alla Home di SimpleUI.
Non ancora sul Kindle vero.


Con [SimpleUI](https://github.com/doctorhetfield-cmd/simpleui.koplugin) si può aggiungere
alla barra in basso (Libreria, Impostazioni, Home…) una scheda che apre Tascabile.
Non serve modificare né SimpleUI né Tascabile: si usa un'**azione rapida
personalizzata** di SimpleUI che apre il plugin.

Passaggi **provati nell'emulatore di KOReader il 30/11/2026** (SimpleUI 3.1.1,
Tascabile 0.5.0). Tra parentesi le voci inglesi che si vedono con KOReader in inglese.

1. Nella barra di SimpleUI tocca **Impostazioni** (Settings): si apre la finestra
   delle impostazioni di SimpleUI.
2. Scorri alla seconda pagina e apri **Azioni rapide** (Quick Actions) →
   **Azioni rapide personalizzate** (Custom Quick Actions) → **Crea azione rapida**
   (Create Quick Action).
3. Tipo di azione: **Plugin** → **Tascabile** (seconda pagina dell'elenco).
4. Nella finestra **Nuova Azione Rapida** cambia il **Nome** (es. "Fumetti" o
   "Fumetti e Manga") e **Salva**. Nell'elenco compare con l'azione `tascabile:open`.
5. Torna alle impostazioni: **Barre** (Bars) → **Barra di navigazione** (Navigation
   Bar) → **Schede** (Tabs) → **Aggiungi elemento** (Add Item) → scegli l'azione
   appena creata. La scheda compare subito nella barra. Le frecce ↑ ↓ spostano le
   schede, il cestino le toglie.

Note:

- SimpleUI ammette al massimo **6 schede**: con le 5 predefinite ne resta una.
- Un nome lungo viene troncato sotto l'icona ("Fumetti e…"): "Fumetti" entra intero.
- **Icona di Tascabile** (dalla v0.7.3; dalla v0.10.1 un libro con un fumetto
  in copertina): all'avvio Tascabile copia la sua icona in `koreader/settings/simpleui/sui_icons/
  tascabile.svg`, la cartella delle icone personali di SimpleUI, solo se SimpleUI è
  installato. Per usarla: **Impostazioni** di SimpleUI → seconda pagina → **Azioni
  rapide** → **Azioni rapide personalizzate** → matita accanto all'azione di
  Tascabile → **Icona** → **tascabile** → **Salva**. Provato nell'emulatore
  (30/11/2026): la scheda mostra l'icona con lo stesso spessore delle altre.
- In alternativa si può scegliere un simbolo Nerd Font oppure **Sfoglia…** e un
  altro file SVG.
- Chiudendo Tascabile con la **X** si torna a SimpleUI con la sua barra.
- L'azione resta salvata nelle impostazioni di SimpleUI anche dopo il riavvio e
  dopo un aggiornamento di Tascabile (usa il metodo `open` del plugin).
