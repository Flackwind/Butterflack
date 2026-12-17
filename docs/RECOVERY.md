# Rapporto di ricostruzione — 1 novembre 2026

## Risultato e livello di fedeltà

Sono stati recuperati i componenti distribuiti come testo e ricostruita un'app
Flutter modificabile. Non è possibile dimostrare che la riscrittura corrisponda
a tutto il progetto perduto: il compilatore release elimina commenti, nomi
locali, funzioni non utilizzate e parti della struttura sorgente.

| Componente | Provenienza | Stato |
| --- | --- | --- |
| Estensione Chrome, 7 file | Sorgenti nel `.deb` | Recuperati senza modifiche |
| `native_messaging/host.dart` e manifest | Sorgenti nel `.deb` | Recuperati senza modifiche |
| Importatore, package.json, package-lock.json | Sorgenti nel `.deb` | Recuperati senza modifiche |
| Installer bridge Linux | Script nel `.deb` | Recuperato senza modifiche |
| Icona tray SVG e avvisi di licenza | Asset nel `.deb` | Recuperati |
| Modelli e formato FLPSW | Metadati AOT e assembly x86-64 | Ricostruiti |
| Cifratura e decifratura FLPSW | Assembly e costanti dello snapshot | Ricostruite e verificate con librerie indipendenti |
| UI, stato e integrazioni | Nomi, stringhe e comportamento deducibile dal binario | Riscritti; aspetto non confrontato visivamente con l'originale |
| Sincronizzazione e OAuth Drive | Classi, chiavi, scope e stringhe AOT | Riscritti; API simulate nei test |
| Runner Linux/Windows/Android | Template Flutter 3.47.0 | Rigenerati; non sorgenti originali |

I tredici file sorgente/testuali originali sono elencati con SHA256 in
[`recovery/provenance.json`](recovery/provenance.json). I file di test aggiunti
e gli script di build Windows sono nuovi. I risultati grezzi di analisi e gli
pseudocodici incompleti restano in `.recovery/`, fuori dai sorgenti pubblici.

## Materiale di partenza

- File: `butterflack_0.1.0_amd64.deb`, 11.885.136 byte.
- SHA256 pacchetto: `290b39bec12d55752f652a9120635caa3b1eb4fdb9574e6687ffcce662b7ccef`.
- App compilata: `opt/butterflack/lib/libapp.so`, 6.521.736 byte.
- SHA256 app: `7aa9e615d6ed8926f6306ffab624ef7e47da4d3ffaf4b171ef0cb9160dc1e27c`.
- Dart 3.13.0, Linux x86-64, puntatori non compressi, build `product`.
- Flutter SDK usato per la ricostruzione: 3.47.0 / Dart 3.13.0.

Il pacchetto non contiene `lib/*.dart`, `pubspec.yaml`, il progetto Flutter
originario, i runner sorgente o le chiavi di firma Android/Windows. Le sole
piattaforme provate dal materiale recuperato sono quelle del bundle Linux.

## Procedura e prove

1. Estrazione con `dpkg-deb --raw-extract`, senza installare l'app.
2. Inventario degli asset, manifest, plugin e sorgenti testuali.
3. Lettura delle sezioni ELF e delle stringhe Dart.
4. Analisi dello snapshot con [AOTopsy 1.6.0](https://github.com/BroNils/aotopsy),
   compatibile con lo snapshot Dart 3.13.0 x86-64 di questo pacchetto.
5. Verifica manuale dell'assembly delle funzioni di cifratura e del relativo
   object pool, senza trattare lo pseudocodice emesso come sorgente compilabile.
6. Riscrittura dei moduli Dart, rigenerazione dei runner, test e compilazione AOT.

L'analizzatore ha individuato 266 funzioni/metodi ripartiti nelle dieci librerie
applicative originali:

```text
package:butterflack/main.dart
package:butterflack/app.dart
package:butterflack/models/vault.dart
package:butterflack/screens/vault_screen.dart
package:butterflack/services/vault_crypto.dart
package:butterflack/services/vault_storage.dart
package:butterflack/services/sync_service.dart
package:butterflack/services/vault_export.dart
package:butterflack/services/browser_bridge.dart
package:butterflack/services/desktop_shell.dart
```

Indirizzi virtuali utili nel binario originale:

| Funzione | Indirizzo | Evidenza |
| --- | --- | --- |
| `VaultCrypto.seal` | `0x4b76a8` | Salt 16, nonce 12, derivazione Argon2id, JSON UTF8, AES-GCM, concatenazione envelope |
| `VaultCrypto.open` | `0x463ac0` | Controllo magic, offset 6/22/34, tag finale 16 byte |
| Inizializzazione KDF | `0x46f5dc` | Memoria `0x4c00` = 19.456 KiB |
| Costruzione Argon2id | `0x46f604` | Parallelismo 2, memoria, iterazioni 2, output 32 byte |
| Inizializzazione AES | `0x46f478` | Costruzione AES-GCM |
| `Vault.toJson` | `0x464038` | JSON `version` e `groups` |

La costante magic è l'array immutabile con ref ID 63430 dello snapshot,
object pool index 3374. I riferimenti agli interi, decodificati dalla tabella
Mint e cercati nella serializzazione degli array, producono
`[70, 76, 80, 83, 87, 1]`, ossia `FLPSW` seguito dal byte versione 1.
La sequenza di riferimenti agli elementi si trova all'offset file `0x9daf3`.

## Formato FLPSW ricostruito

| Offset | Dimensione | Contenuto |
| --- | --- | --- |
| 0 | 6 | `46 4c 50 53 57 01` |
| 6 | 16 | Salt casuale |
| 22 | 12 | Nonce AES-GCM casuale |
| 34 | Variabile | JSON UTF8 cifrato |
| Fine meno 16 | 16 | Tag di autenticazione GCM |

- KDF: Argon2id, versione standard 0x13, memoria 19.456 KiB, iterazioni 2,
  parallelismo 2, chiave derivata da 32 byte.
- Cifratura: AES-256-GCM, nonce 12 byte, MAC 16 byte, AAD vuoto.
- Password: byte UTF8, senza normalizzazione Unicode aggiuntiva.
- JSON: `version: 1`; gruppi con `name` ed `entries`; credenziali con
  `title`, `username`, `password`, `url`, `customFields`.

Il vettore di test indipendente verifica la decifratura di dati generati da
`libargon2` e `cryptography.AESGCM`, non una semplice cifratura/decifratura con
la stessa implementazione Dart. I test verificano anche autenticazione,
password errate, alterazioni di salt/nonce/ciphertext/tag e Unicode.

**Non è stato fornito né aperto un vault reale dell'utente.** La compatibilità
con un suo archivio storico non è quindi stata verificata mediante una prova
di apertura con l'eseguibile originale. La struttura è fondata sulle prove
statiche elencate e sul vettore indipendente; non si dichiara una verifica
incrociata runtime con l'app originale.

## Buttercup e Google Drive

Il pacchetto originale importa `.bcup` usando `buttercup@7.7.1` e produce gruppi
con percorsi `Parent / Child`. Quell'importatore è stato recuperato integralmente,
compreso il rilevamento dei formati A/B. Non crea `.bcup`: la destinazione è un
vault FLPSW. I test generano entrambi i formati con l'SDK distribuito e li leggono
attraverso l'importatore recuperato.

Per Drive sono stati recuperati lo scope `https://www.googleapis.com/auth/drive`
e le chiavi di portachiavi `google_drive_access_credentials`,
`google_drive_sync_folder_id`, `google_drive_last_synced_hash`.
La riscrittura usa hash per individuare divergenze e conserva le copie quando
manca un riferimento comune. La chiave hash aggiunge il contesto cartella/nome:
non si presume compatibilità con lo stato di sincronizzazione della vecchia app.
L'autenticazione segue le API documentate di
[googleapis_auth](https://pub.dev/packages/googleapis_auth) sul desktop e
[google_sign_in](https://pub.dev/packages/google_sign_in) su Android.

## Differenze deliberate della riscrittura

- Salvataggi tramite file temporaneo e backup cifrato `.bak`.
- Conflitti Drive senza baseline trattati come conflitti, per evitare
  sostituzioni basate su un'ipotesi.
- Controllo del token del bridge e limite alla dimensione delle richieste.
- Corrispondenza host esatta nelle proposte dell'estensione.
- Cancellazione della password dagli appunti dopo 30 secondi, se ancora presente.
- ID di sessione per impedire che operazioni asincrone riaprano un vault bloccato.
- Configurazione OAuth esclusa dai file pubblicabili e importabile dall'utente.

Questi punti non sono presentati come codice o comportamento originale recuperato.

## Verifiche e limiti della consegna

- Analisi statica Flutter: nessuna segnalazione.
- Suite con vettore indipendente, storage, ZIP, bridge, import A/B, Drive
  simulato e layout desktop/mobile: 17 test superati, nessun fallimento o skip.
- Compilazione AOT Dart release Linux x64: eseguita (`libapp.so` generato).
- Host Native Messaging Dart: compilazione in eseguibile riuscita.
- Runner Linux completo: tentato; CMake non è installato nell'ambiente.
- Runner Windows/Android: generati, non compilati o eseguiti qui.
- Google Drive con account reale e flusso OAuth: non esercitati; test HTTP simulati.
- Estensione caricata in Chrome e integrazione end-to-end: non esercitate.
- Importazione Buttercup Android e condivisione dei file da memoria privata:
  non implementate dal codice recuperabile del bundle Linux.
- Test su vault personali, confronto pixel per pixel e firme di distribuzione:
  non disponibili nel materiale fornito.

L'archivio dei sorgenti esclude input binari, output di analisi, configurazioni
OAuth, dipendenze installate e vault; mantiene hash di provenienza e fixture
esclusivamente sintetiche. Nessun file del progetto è stato pubblicato online.
