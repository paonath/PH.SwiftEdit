# Verifica manuale: runtime dei plugin

### Passaggio 1: Build Debug con helper
- **Cosa si fa**: esegui `./Scripts/build-app.sh --configuration Debug` e controlla che esista `Contents/Helpers/SwiftEditPluginHost` nel bundle.
- **Motivo**: l'helper va incorporato e firmato dall'app, cosa che `swift test` non copre.

### Passaggio 2: Controlla le entitlement
- **Cosa si fa**: esegui `codesign -d --entitlements - <app>` e `codesign -d --entitlements - <app>/Contents/Helpers/SwiftEditPluginHost`.
- **Motivo**: solo l'helper deve avere sandbox e `disable-library-validation`; l'app resta com'è.

### Passaggio 3: Avvia il plugin di prova
- **Cosa si fa**: apri l'app Debug e scegli `Debug > Run Fixture Plugin`; poi controlla in Activity Monitor che `SwiftEditPluginHost` compaia e sparisca dopo circa 2 minuti di inattività.
- **Motivo**: conferma avvio su richiesta e stop per inattività fuori dai test.

### Passaggio 4: Crash del plugin
- **Cosa si fa**: con `Debug > Crash Fixture Plugin` fai andare in crash il fixture tre volte.
- **Motivo**: l'app deve restare aperta, mostrare l'avviso e disattivare il plugin al terzo crash.

### Passaggio 5: Controlla i log
- **Cosa si fa**: apri `Help > Show Log Files` e la cartella `plugins/`.
- **Motivo**: nel log dell'app ci sono solo eventi `plugin.*`; il testo del plugin è solo in `plugins/<id>.log`.
