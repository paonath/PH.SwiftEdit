# Verifica manuale: log dell'applicazione

### Passaggio 1: Avvia la build Release
- **Cosa si fa**: esegui `./Scripts/build-app.sh --configuration Release` e apri l'app prodotta.
- **Motivo**: il bundle reale scrive in `~/Library/Logs`, cosa che i test headless non coprono.

### Passaggio 2: Genera eventi
- **Cosa si fa**: apri un file `.md` e un dotfile, salva, avvia il tail di un log, esegui `Check for Updates…`.
- **Motivo**: serve almeno una riga per ogni famiglia di eventi. Fa eccezione il tail del log: i suoi eventi sono di livello `debug` e la build Release non li scrive.

### Passaggio 3: Controlla i file
- **Cosa si fa**: scegli il menu `Help > Show Log Files` e apri il file più recente.
- **Motivo**: conferma che le righe ci sono e che non compaiono nomi, percorsi o contenuti.

### Passaggio 4: Controlla i permessi
- **Cosa si fa**: in Terminal esegui `ls -ld ~/Library/Logs/PH.SwiftEdit`.
- **Motivo**: i permessi attesi sono `drwx------`.
