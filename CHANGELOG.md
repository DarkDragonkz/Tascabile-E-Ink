# Changelog

Formato: [Keep a Changelog](https://keepachangelog.com/it/1.1.0/), versionamento semantico.

## [0.1.0] — 2026-11-28

Prima milestone installabile (non ancora provata sul Kindle).

### Aggiunto
- Plugin KOReader `tascabile.koplugin` con voce nel menu ☰ e azioni per gesture.
- Interfaccia: Home (Continua a leggere, accessi rapidi), Libreria (griglia/elenco,
  filtri, ordinamenti, raccolte), Esplora (ricerca globale, fonti, cataloghi, filtri),
  scheda serie, Download, Aggiornamenti, Cronologia, Fonti, Altro (impostazioni).
- Temi Paper, Sepia, High Contrast, Scuro.
- Fonti MangaWorld (nuovi parser HTML per `mangaworld.me`), WeebCentral e
  Read Comics Online (bloccata da Cloudflare: errore esplicito).
- Lettura con il motore di KOReader su CBZ: direzione manga, ripresa della pagina,
  progressi, capitolo successivo/precedente.
- Download in CBZ verificati (CRC), coda persistente con pausa/ripresa, cache per la
  lettura online, importazione di CBZ/CBR/PDF locali.
- Persistenza atomica con backup, migrazioni, ripristino, esportazione JSON.
- 68 test offline e simulati, controllo sintattico, pacchetto ZIP riproducibile, CI.
