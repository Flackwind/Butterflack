# ButterFlack — sorgenti ricostruiti

Progetto Flutter ricostruito tramite analisi del pacchetto Linux
`butterflack_0.1.0_amd64.deb`, versione 0.1.0.

Il codice Dart dell'app è una riscrittura basata sul comportamento e sulle
strutture recuperate dal binario AOT. **Non è il sorgente originale decompilato
fedelmente.** Estensione Chrome, host Native Messaging e importatore Buttercup
sono invece sorgenti originali presenti nel pacchetto e recuperati integralmente.
Il [rapporto di ricostruzione](docs/RECOVERY.md) distingue prove, riscritture e
parti ancora da verificare.

## Funzioni

- Creazione e apertura di archivi locali `.flpsw`.
- Apertura, elenco, scelta cartella ed eliminazione di archivi Google Drive.
- Sincronizzazione dei file cifrati con rilevamento dei conflitti.
- Importazione da Buttercup, formati A e B, tramite l'importatore originale.
- Gruppi, ricerca, credenziali e campi personalizzati.
- Ordinamento delle credenziali per titolo A–Z / Z–A, dal pulsante accanto alla ricerca.
- Copia password, blocco automatico, archivi recenti e tema chiaro/scuro persistente.
- Esportazione CSV in ZIP con password e cifratura WinZip AES-256.
- Estensione Chrome per compilare e salvare credenziali, con bridge locale.

## Avvio su Linux

Usare Flutter **3.47.0 / Dart 3.13.0**, la versione identificata nel pacchetto.
Installare Node.js 22 o successivo per l'importatore Buttercup.

```bash
flutter pub get
npm ci --prefix tools
flutter run -d linux
```

Per compilare i runner Linux servono anche gli strumenti di sviluppo nativi.
Su Ubuntu/Debian:

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev libayatana-appindicator3-dev
bash scripts/build_linux.sh
```

Il bundle completo si trova in `build/linux/x64/release/bundle/` e comprende
importatore, estensione e host browser. Per eseguirlo, aprire `butterflack` da
quella cartella. Node.js rimane un requisito del sistema per importare `.bcup`.

Per aggiungere ButterFlack al menu applicazioni Linux con il logo ufficiale:

```bash
python3 scripts/install_linux_launcher.py
```

Per un bundle spostato altrove, passare il percorso come argomento allo script.
Ripetere la registrazione dopo aver spostato il bundle.

Il logo ufficiale è `assets/logo.png`: viene usato nell'interfaccia, nella tray,
nell'eseguibile Windows e nel launcher Android (anche come icona adattiva).
Le icone native sono già incluse nei sorgenti. Dopo aver sostituito il logo,
rigenerarle con `python3 scripts/generate_app_icons.py` (richiede Pillow).

Il tema viene salvato in `theme.json` nella cartella dati dell'app e caricato
prima di mostrare l'interfaccia; il ripristino non richiede il portachiavi di sistema.

## Windows e Android

I runner nativi sono stati rigenerati con Flutter. Per Windows serve Visual
Studio con il carico di lavoro di sviluppo desktop C++:

```powershell
./scripts/build_windows.ps1
```

Per Android, con Android SDK configurato:

```bash
flutter build apk --debug
```

Windows e Android non sono stati compilati o eseguiti nell'ambiente di recupero.
La pipeline `.github/workflows/validate.yml` prepara le relative build quando
il progetto viene caricato su GitHub, ma non è stata eseguita qui.

Su Android i vault aperti vengono copiati nella memoria privata dell'app per
renderli persistenti; nuovi vault ed esportazioni vengono salvati nella stessa
memoria. Una UI per condividerli/esportarli tramite SAF non è stata ricostruita.
L'importatore Buttercup originale avvia Node.js e **non funziona su Android**:
importare sul desktop e trasferire il `.flpsw`. Non è stato inventato un port
mobile di quella componente.

La firma di distribuzione Android non è recuperabile dal `.deb`: la configurazione
generata serve per sviluppo e va adattata per pubblicare una release firmata.

## Configurazione Google Drive

Il file OAuth incluso nel vecchio pacchetto è conservato solo nell'estrazione
locale sotto `.recovery/`, esclusa dal repository e dall'archivio dei sorgenti.
Il progetto pubblico contiene `assets/google_oauth.example.json` come modello.

Per Linux/Windows abilitare Google Drive API nel proprio progetto Google Cloud
e creare un client OAuth di tipo **Desktop**. Nell'app scegliere
**Impostazioni → Importa configurazione OAuth Google** e selezionare il JSON.
È possibile importare anche il JSON del proprio vecchio pacchetto, se quel
client è ancora utilizzabile. In alternativa collocarlo in
`config/google_oauth.json` accanto al progetto/bundle, oppure usare:

```bash
flutter run -d linux \
  --dart-define=GOOGLE_DESKTOP_CLIENT_ID=... \
  --dart-define=GOOGLE_DESKTOP_CLIENT_SECRET=...
```

Su Android occorre configurare il client Android con package
`com.butterflack.butterflack`, impronta del certificato e un server client ID
appropriato per `google_sign_in`, passando
`--dart-define=GOOGLE_ANDROID_SERVER_CLIENT_ID=...`.

La cartella si sceglie dalle impostazioni o dal selettore archivi Drive.
La password del vault non viene inviata a Drive: vengono trasferiti i `.flpsw`
cifrati. I token OAuth sono salvati nel portachiavi del sistema operativo.
L'autenticazione con un account reale non è stata provata durante il recupero.

## Estensione Chrome

1. Da `chrome://extensions` abilitare la modalità sviluppatore e caricare la
   cartella `chrome_extension` come estensione non pacchettizzata.
2. Copiare l'ID dell'estensione.
3. Registrare l'host dalla cartella del bundle.

Linux:

```bash
bash scripts/install_browser_bridge.sh ID_ESTENSIONE /percorso/assoluto/al/bundle
```

Windows:

```powershell
./scripts/install_browser_bridge.ps1 -ExtensionId ID_ESTENSIONE -AppRoot C:\percorso\al\bundle
```

L'app deve essere aperta e il vault sbloccato. Il bridge ascolta solo su loopback
e richiede un token casuale conservato in un file privato. Nessuna registrazione
nel browser viene eseguita automaticamente aprendo questo progetto.

## Verifica

```bash
flutter analyze
flutter test
```

Per includere i test di importazione Buttercup installare prima le dipendenze
con `npm ci --prefix tools`. I test generano archivi sintetici A/B con la
libreria originale e verificano gruppi annidati, Unicode e campi personalizzati.
Il vettore FLPSW in `test/fixtures/flpsw_v1.json` usa solo dati di prova ed è
generato indipendentemente con libargon2 e Python cryptography:

```bash
python3 scripts/generate_crypto_fixture.py
```

Nell'ambiente di recupero sono stati verificati analisi statica, test e
compilazione AOT Dart Linux release. La build completa del runner Linux è
stata tentata ma richiede CMake, assente in quell'ambiente.

## Formato e sorgenti

Il formato `.flpsw` è proprio di ButterFlack e **non coincide** con `.bcup`.
L'importatore originale usa il pacchetto ufficiale `buttercup@7.7.1` per la
decifratura Buttercup. Il vault locale usa Argon2id e AES-256-GCM, con parametri
e disposizione dei byte documentati in [docs/RECOVERY.md](docs/RECOVERY.md).

```text
lib/                     App Flutter ricostruita
linux/ windows/ android/  Runner generati
chrome_extension/        Estensione originale recuperata
native_messaging/        Host Dart e manifest originali
tools/                   Importatore originale e lockfile npm
test/                    Test e vettore crittografico sintetico
docs/recovery/           Hash e prove della ricostruzione
```

Le dipendenze e gli asset conservano le rispettive licenze; gli avvisi originali
sono in `THIRD_PARTY_NOTICES.txt`. Non è stata attribuita una nuova licenza al
codice applicativo del proprietario.

## Preparazione per un repository

I sorgenti sono già nella cartella corrente. `.gitignore` esclude il `.deb`,
l'estrazione locale, build, dipendenze scaricate, vault e configurazioni OAuth.
Per ottenere un archivio contenente solo i file previsti per la pubblicazione:

```bash
python3 scripts/package_source.py
```

Il risultato è `build/ButterFlack-reconstructed-source.zip`, con relativo SHA256.
Il pacchetto originale rimane intatto nella cartella di lavoro.
