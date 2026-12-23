# Operazioni manuali: recupero della CI quando i runner macOS 26 non sono disponibili

## Passaggio 1: Unisci la correzione nella PR #3
- **Cosa si fa**: su github.com fai il merge della PR `bugfix/ci-runner-resilience` → `feature/plugins-sdk-layout-and-distribution`.
- **Motivo**: GitHub usa il workflow del branch della PR, quindi la PR #3 riceve il trigger manuale solo dopo il merge.

## Passaggio 2: Rilancia la CI a mano
- **Cosa si fa**: Actions > Test (poi Plugins Test) > Run workflow, scegli il branch `feature/plugins-sdk-layout-and-distribution`, conferma con Run workflow.
- **Motivo**: rilancia i test senza commit vuoti; il risultato compare anche nella PR.

## Passaggio 3 (solo se macos-26 resta non disponibile): Cambia runner
- **Cosa si fa**: Settings > Secrets and variables > Actions > Variables > New repository variable; nome `MACOS_RUNNER`, valore un'etichetta di runner macOS 26 arm64 disponibile. Poi ripeti il Passaggio 2.
- **Motivo**: sposta solo i workflow di test; release e plugin release restano su `macos-26`. Cancella la variabile quando torna disponibile.

## Passaggio 4: Aggiorna la PR #4
- **Cosa si fa**: unisci `feature/plugins-sdk-layout-and-distribution` in `feature/app-release-ed25519-signature` e controlla che i check della PR #4 siano verdi.
- **Motivo**: la PR #4 è impilata sulla PR #3 e riceve la correzione solo così.
