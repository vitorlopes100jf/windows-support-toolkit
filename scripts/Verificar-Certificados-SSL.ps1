<#
.SYNOPSIS
    Auditoria de validade de certificados digitais locais (Windows Store) e endpoints HTTPS.
.DESCRIPTION
    Verifica certificados instalados nos repositorios CurrentUser\My e LocalMachine\My e,
    opcionalmente, consulta certificados TLS/SSL de endpoints HTTPS remotos, alertando
    certificados vencidos ou proximos do vencimento.
.EXAMPLE
    .\Verificar-Certificados-SSL.ps1 -DiasAlerta 30
.EXAMPLE
    .\Verificar-Certificados-SSL.ps1 -DiasAlerta 45 -Endpoints @("github.com", "google.com")
#>

[CmdletBinding()]
param(
    [int]$DiasAlerta = 30,
    [string[]]$Endpoints = @()
)

$ErrorActionPreference = 'SilentlyContinue'
$hoje = Get-Date
$Endpoints = @($Endpoints | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' })

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  WINDOWS SUPPORT TOOLKIT - AUDITORIA DE CERTIFICADOS (PKI)" -ForegroundColor Cyan
Write-Host "  Janela de alerta: <= $DiasAlerta dias" -ForegroundColor Gray
Write-Host "============================================================`n" -ForegroundColor Cyan

# 1. Repositorios Locais do Windows
Write-Host "[1/2] Verificando certificados locais (CurrentUser\My e LocalMachine\My)..." -ForegroundColor Yellow
$stores = @("Cert:\CurrentUser\My", "Cert:\LocalMachine\My")
$foundLocal = 0

foreach ($store in $stores) {
    if (-not (Test-Path $store)) { continue }
    $certs = Get-ChildItem -Path $store | Sort-Object NotAfter
    foreach ($c in $certs) {
        $foundLocal++
        $dias = [math]::Floor(($c.NotAfter - $hoje).TotalDays)
        $status = if ($dias -lt 0) { "VENCIDO" } elseif ($dias -le $DiasAlerta) { "ALERTA" } else { "OK" }
        $color  = if ($status -eq "VENCIDO") { "Red" } elseif ($status -eq "ALERTA") { "Yellow" } else { "Green" }
        $subj   = ($c.Subject -split ',')[0]
        Write-Host ("  [{0,-7}] {1,-18} | Vence: {2} ({3} dias) | {4}" -f $status, ($store -replace 'Cert:\\',''), $c.NotAfter.ToString("dd/MM/yyyy"), $dias, $subj) -ForegroundColor $color
    }
}
if ($foundLocal -eq 0) {
    Write-Host "  Nenhum certificado pessoal encontrado nos repositorios My." -ForegroundColor DarkGray
}
Write-Host ""

# 2. Endpoints HTTPS Remotos (opcional)
Write-Host "[2/2] Verificando endpoints HTTPS remotos..." -ForegroundColor Yellow
if ($Endpoints.Count -eq 0) {
    Write-Host "  Nenhum endpoint informado. Use -Endpoints @('exemplo.com') para validar SSL remoto." -ForegroundColor DarkGray
} else {
    foreach ($ep in $Endpoints) {
        $hostOnly = ($ep -replace '^https?://','') -replace '/.*$',''
        try {
            $tcp = New-Object System.Net.Sockets.TcpClient($hostOnly, 443)
            $ssl = New-Object System.Net.Security.SslStream($tcp.GetStream(), $false, ({ $true }))
            $ssl.AuthenticateAsClient($hostOnly)
            $cert2 = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($ssl.RemoteCertificate)
            $dias = [math]::Floor(($cert2.NotAfter - $hoje).TotalDays)
            $status = if ($dias -lt 0) { "VENCIDO" } elseif ($dias -le $DiasAlerta) { "ALERTA" } else { "OK" }
            $color  = if ($status -eq "VENCIDO") { "Red" } elseif ($status -eq "ALERTA") { "Yellow" } else { "Green" }
            Write-Host ("  [{0,-7}] {1,-22} | Vence: {2} ({3} dias) | Emissor: {4}" -f $status, $hostOnly, $cert2.NotAfter.ToString("dd/MM/yyyy"), $dias, (($cert2.Issuer -split ',')[0])) -ForegroundColor $color
            $ssl.Dispose()
            $tcp.Close()
        } catch {
            Write-Host ("  [ERRO   ] {0,-22} | Nao foi possivel consultar certificado TLS ({1})" -f $hostOnly, $_.Exception.Message) -ForegroundColor Red
        }
    }
}

Write-Host "`n============================================================" -ForegroundColor Cyan
Write-Host "  Auditoria finalizada." -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Cyan
