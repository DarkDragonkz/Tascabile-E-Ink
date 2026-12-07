# Prossimi passi

Aggiornato il 07/12/2026 con la 0.27.0. Lo sviluppo è chiuso: restano solo prove sul dispositivo e
richieste a LibriMela. Lo stato per requisito è in [FINALIZATION_MATRIX.md](FINALIZATION_MATRIX.md),
la sintesi in [FINAL_AUDIT.md](FINAL_AUDIT.md). La storia delle versioni è nel `CHANGELOG.md`; le
voci storiche di questo file (design «Mela» della 0.13.0, revisione definitiva 0.14–0.19) sono
tutte chiuse e restano nella cronologia di Git.

## 1. Prove sul Kindle (K1–K13)

Nessuna versione dalla 0.12.0 alla 0.27.0 è stata provata sul dispositivo. L'elenco completo, con
cosa guardare in ogni prova, è in [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md), sezione «Da
verificare sul Kindle». In breve:

- aggiornamento dall'app alla release più recente e riavvio di KOReader (K1);
- HTTPS con la verifica dei certificati: dalla 0.27.0, senza il bundle di KOReader nessuna
  richiesta parte; se compare l'avviso su `data/ca-bundle.crt`, annotare la versione di KOReader
  (K2);
- download dalle fonti reali, Wi-Fi che cade, riposo e risveglio, fonte irraggiungibile (K3–K5);
- Network Gateway vero, lettore, resa del Kaleido, Paperwhite fisico (K6–K9);
- LibriMela 4.10.8, tastiera, tempi e batteria, backup della Libreria (K10–K13).

## 2. LibriMela

Richieste nel suo repository, che qui non si modifica (`LIBRIMELA_API_REQUESTS.md`):

- **Segnalazione 14:** in orizzontale la Libreria di LibriMela sovrappone «Pagina 1 di 2» alla
  prima riga di titoli (visto nell'emulatore con la 4.10.6).
- **Segnalazione 13:** chiusa nella 4.10.6, da riprovare in orizzontale sul Kindle.
- **INV-060, INV-061:** aperte nel repository di LibriMela.

## 3. Limiti accettati

Non pianificati; motivazioni in [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md) e `SECURITY.md`:
aggiornamenti senza firma oltre lo sha256, DNS che cambia risposta tra controllo e connessione,
aggiornamento interrotto proprio tra le due rinomine (ripristino a mano), download dalle fonti
reali non provati dalla 0.13 per scelta del progetto.
