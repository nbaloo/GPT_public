# Network & Internet Diagnostic

V1.5 — Windows 10/11, PowerShell 5.1+, curl.exe. Aucun module supplémentaire.

Trois téléchargements HTTPS de 30 secondes maximum chacun (Init7, NVIDIA, Microsoft). Mesures TCP, TLS, TTFB et débit, interface réseau et résumé unique. CSV local dans LOG, à ne jamais publier.

Télécharger puis examiner le script avant exécution. Respecter la politique d'exécution locale.

```powershell
$p = "$env:TEMP\Test-InternetSpeed.ps1"
Invoke-WebRequest 'https://raw.githubusercontent.com/nbaloo/GPT_public/main/Network/Test-InternetSpeed/Test-InternetSpeed.ps1' -UseBasicParsing -OutFile $p -ErrorAction Stop
& $p
```

Les logs sont alors dans le dossier LOG du répertoire temporaire. Le TTFB inclut les étapes précédentes et les éventuelles redirections. La vitesse négociée est relevée après chaque test. L'option curl --ssl-no-revoke désactive la vérification de révocation Schannel, pas la validation du certificat.
