<#
.SYNOPSIS
    Diagnostic des performances réseau et Internet.
.DESCRIPTION
    Mesure les performances de téléchargement HTTPS depuis
    plusieurs destinations Internet indépendantes.
    Identifie automatiquement l'interface réseau réellement
    utilisée et sa vitesse négociée.
    Mesure les délais TCP, TLS et FirstByte (TTFB).
    Fournit un affichage technique par destination ainsi
    qu'un résumé simplifié orienté expérience utilisateur.
    Exporte chaque résultat en temps réel dans un fichier CSV.
.REQUIREMENTS
    Windows 10 / Windows 11, PowerShell 5.1 ou supérieur,
    CURL.EXE, accès Internet HTTPS et droits d'écriture
    dans le dossier du script. Aucun module supplémentaire.
.NOTES
    Les fichiers téléchargés ne sont pas conservés.
    Les tests sont réalisés séquentiellement.
    La durée maximale est configurable.
    La vitesse négociée est relevée après chaque test.
    Un timeout CURL 28 avec transfert de données est valide.
    FirstByte : <= 1 seconde acceptable, > 1 lent, > 5 critique.
    Les CSV sont enregistrés dans le dossier LOG à côté du script.
.AUTHOR
    Nicolas Gruber
.VERSION
    1.5
#>

# Gruber-driven architecture, AI-assisted development. V 1.5 - 14.12.2026 <- AI update this !

cls

# ============================================================
# CONFIGURATION
# ============================================================

$Version           = "1.5"
$DownloadTimeout   = 30
$FirstByteWarning  = 1
$FirstByteCritical = 5

$Culture = [System.Globalization.CultureInfo]::InvariantCulture

$Downloads = @(
    @{
        Name = "INIT7 SPEEDTEST CH"
        URL  = "https://speedtest.init7.net/1GB.dd"
    },
    @{
        Name = "NVIDIA"
        URL  = "https://fr.download.nvidia.com/Windows/616.92/616.92-desktop-win10-win11-64bit-international-nsd-dch-whql.exe"
    },
    @{
        Name = "MICROSOFT"
        URL  = "https://go.microsoft.com/fwlink/?linkid=2345733"
    }
)

# ============================================================
# CONFIGURATION - LOG EXPORT
# ============================================================

$LogFolder = Join-Path $PSScriptRoot "LOG"
$Timestamp = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$LogFile   = Join-Path $LogFolder "${env:COMPUTERNAME}_${Timestamp}.csv"

$LogEnabled = $true

try {
    if (-not (Test-Path $LogFolder)) {
        New-Item -Path $LogFolder -ItemType Directory -Force -ErrorAction Stop | Out-Null
    }
}
catch {
    $LogEnabled = $false
    Write-Host "Impossible de créer le dossier LOG : $_" -ForegroundColor Red
}

# ============================================================
# FUNCTION - FIRSTBYTE COLOR
# ============================================================

function Get-FirstByteColor {
    param([double]$Seconds)

    if ($Seconds -le 0 -or $Seconds -gt $FirstByteCritical) {
        return "Red"
    }
    elseif ($Seconds -gt $FirstByteWarning) {
        return "Yellow"
    }
    else {
        return "Green"
    }
}

# ============================================================
# FUNCTION - EXPORT CSV
# ============================================================

function Export-TestResult {
    param([PSCustomObject]$Result)

    if (-not $LogEnabled) {
        return
    }

    try {
        $Result | Export-Csv -Path $LogFile -Append -NoTypeInformation -Encoding UTF8 -Delimiter ";" -ErrorAction Stop
    }
    catch {
        Write-Host "Erreur export CSV : $_" -ForegroundColor Red
    }
}

# ============================================================
# START - HEADER
# ============================================================

Write-Host "************************************************************" -ForegroundColor Cyan
Write-Host "NETWORK & INTERNET DIAGNOSTIC - V$Version" -ForegroundColor Cyan
Write-Host "************************************************************" -ForegroundColor Cyan

Write-Host "Ordinateur         : $env:COMPUTERNAME"
Write-Host "Démarré à          : $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"
Write-Host "Durée par test     : $DownloadTimeout secondes"

$PreviousIP        = $null
$PreviousInterface = $null
$PreviousAdapter   = $null

# ============================================================
# DOWNLOAD BENCHMARK
# ============================================================

$Summary = foreach ($Download in $Downloads) {

    $TestTimestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

    # Exécution CURL
    $Result = curl.exe -fL -s --ssl-no-revoke --max-time $DownloadTimeout --connect-timeout $DownloadTimeout -o NUL -w '%{local_ip};%{remote_ip};%{speed_download};%{size_download};%{time_total};%{http_code};%{time_connect};%{time_appconnect};%{time_starttransfer}' $Download.URL

    $CurlExit = $LASTEXITCODE
    $Data = $Result -split ";"

    # Initialisation des valeurs
    $LocalIP     = "N/A"
    $RemoteIP    = "N/A"
    $Interface   = "N/A"
    $AdapterName = "N/A"
    $LinkSpeed   = "N/A"

    $HTTP        = "N/A"
    $Mbps        = "N/A"
    $Volume      = "N/A"
    $Duration    = "N/A"
    $TCPms       = "N/A"
    $TLSms       = "N/A"
    $TTFBms      = "N/A"
    $TTFBsec     = "N/A"

    $Status         = "ERREUR CURL $CurlExit"
    $Color          = "Red"
    $FirstByteColor = "Red"

    if ($Data.Count -ge 9) {

        # Identification de l'interface réseau
        $LocalIP  = $Data[0]
        $RemoteIP = $Data[1]
        $Adapter  = $null

        if ($LocalIP) {
            $IPInterface = Get-NetIPAddress -IPAddress $LocalIP -ErrorAction SilentlyContinue | Select-Object -First 1

            if ($IPInterface) {
                $Adapter = Get-NetAdapter -InterfaceIndex $IPInterface.InterfaceIndex -ErrorAction SilentlyContinue
            }
        }

        if ($Adapter) {
            $Interface   = $Adapter.Name
            $AdapterName = $Adapter.InterfaceDescription
            $LinkSpeed   = $Adapter.LinkSpeed
        }

        # Conversion des mesures CURL
        $Speed    = [double]::Parse($Data[2], $Culture)
        $Bytes    = [double]::Parse($Data[3], $Culture)
        $Duration = [double]::Parse($Data[4], $Culture)
        $HTTP     = [int]$Data[5]

        $TCP      = [double]::Parse($Data[6], $Culture)
        $TLS      = [double]::Parse($Data[7], $Culture)
        $TTFB     = [double]::Parse($Data[8], $Culture)

        $Mbps     = [math]::Round($Speed * 8 / 1000000, 2)
        $Volume   = [math]::Round($Bytes / 1MB, 2)
        $Duration = [math]::Round($Duration, 3)

        if ($TCP -gt 0) {
            $TCPms = [math]::Round($TCP * 1000, 2)
        }

        if ($TLS -gt 0 -and $TLS -ge $TCP) {
            $TLSms = [math]::Round(($TLS - $TCP) * 1000, 2)
        }

        if ($TTFB -gt 0) {
            $TTFBms = [math]::Round($TTFB * 1000, 2)
            $TTFBsec = [math]::Round($TTFB, 0, [System.MidpointRounding]::AwayFromZero)
        }

        $FirstByteColor = Get-FirstByteColor -Seconds $TTFB

        # Validation du téléchargement
        if ($HTTP -ge 200 -and $HTTP -lt 300 -and $Bytes -gt 0) {
            if ($CurlExit -eq 28) {
                $Status = "OK (timeout script)"
                $Color = "Green"
            }
            elseif ($CurlExit -eq 0) {
                $Status = "OK"
                $Color = "Green"
            }
            else {
                $Status = "ERREUR CURL $CurlExit"
                $Color = "Red"
                $Mbps = "N/A"
            }
        }
        else {
            $Status = "ECHEC HTTP $HTTP / CURL $CurlExit"
            $Color = "Red"
            $Mbps = "N/A"
        }

        # Détection d'un FirstByte anormal
        if ($Color -eq "Green") {
            if ($TTFB -gt $FirstByteCritical) {
                $Status += " / FIRSTBYTE CRITIQUE"
                $Color = "Red"
            }
            elseif ($TTFB -gt $FirstByteWarning) {
                $Status += " / FIRSTBYTE LENT"
                $Color = "Yellow"
            }
        }
    }

    # Informations réseau communes : initiales ou en cas de changement
    if (
        $LocalIP -ne $PreviousIP -or
        $Interface -ne $PreviousInterface -or
        $AdapterName -ne $PreviousAdapter
    ) {
        if ($null -ne $PreviousIP) {
            Write-Host "`nCHANGEMENT RESEAU DETECTE" -ForegroundColor Yellow
        }

        Write-Host "Interface réseau   : $Interface"
        Write-Host "Adaptateur         : $AdapterName"
        Write-Host "IP locale          : $LocalIP"

        $PreviousIP        = $LocalIP
        $PreviousInterface = $Interface
        $PreviousAdapter   = $AdapterName
    }

    # Affichage technique
    Write-Host "`n************************************************************" -ForegroundColor Cyan
    Write-Host "$($Download.Name)" -ForegroundColor Cyan
    Write-Host "************************************************************" -ForegroundColor Cyan

    Write-Host "IP distante        : $RemoteIP"
    Write-Host "Vitesse négociée   : $LinkSpeed"
    Write-Host "Code HTTP          : $HTTP"
    Write-Host "Connexion TCP      : $TCPms ms"
    Write-Host "Négociation TLS    : $TLSms ms"
    Write-Host "FirstByte (TTFB)   : $TTFBms ms" -ForegroundColor $FirstByteColor
    Write-Host "Volume téléchargé  : $Volume Mio"
    Write-Host "Débit moyen        : $Mbps Mbps"
    Write-Host "Statut             : $Status" -ForegroundColor $Color

    # Export CSV - Résultat technique complet
    $LogResult = [PSCustomObject]@{
        Timestamp        = $TestTimestamp
        ComputerName     = $env:COMPUTERNAME
        ScriptVersion    = $Version

        Source           = $Download.Name
        URL              = $Download.URL

        Interface        = $Interface
        Adapter          = $AdapterName
        LocalIP          = $LocalIP
        RemoteIP         = $RemoteIP
        LinkSpeed        = $LinkSpeed

        DownloadMbps     = $Mbps
        VolumeMio        = $Volume
        DurationSec      = $Duration

        TCPms            = $TCPms
        TLSms            = $TLSms
        FirstByteMs      = $TTFBms
        FirstByteSec     = $TTFBsec

        HTTP             = $HTTP
        CurlExitCode     = $CurlExit
        Statut           = $Status
    }

    Export-TestResult -Result $LogResult

    # Résultat pour le résumé utilisateur
    [PSCustomObject]@{
        Source       = $Download.Name
        Interface    = $Interface
        IP           = $LocalIP
        LinkSpeed    = $LinkSpeed
        DownloadMbps = $Mbps
        FirstByteSec = $TTFBsec
        HTTP         = $HTTP
        Statut       = $Status
    }
}

# ============================================================
# FINAL SUMMARY
# ============================================================

Write-Host "`n************************************************************" -ForegroundColor Cyan
Write-Host "RESUME - $env:COMPUTERNAME" -ForegroundColor Cyan
Write-Host "************************************************************" -ForegroundColor Cyan

$Summary | Format-Table -AutoSize

Write-Host "Terminé à          : $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"

if (Test-Path $LogFile) {
    Write-Host "Log CSV            : $LogFile" -ForegroundColor Cyan
}
else {
    Write-Host "Log CSV            : NON DISPONIBLE" -ForegroundColor Red
}
