<#
.SYNOPSIS
    Checklist automatizado de diagnostico de sistema, rede e servicos para Suporte N2 / NOC.
.DESCRIPTION
    Coleta informacoes de sistema, uso de CPU/RAM/Disco, interfaces de rede/VPN, testes de
    conectividade (ICMP, DNS e portas TCP) e status de servicos criticos do Windows,
    salvando um relatorio em TXT e JSON pronto para anexar em chamados.
.EXAMPLE
    .\Diagnostico-N2.ps1
.EXAMPLE
    .\Diagnostico-N2.ps1 -TestHosts @("8.8.8.8","1.1.1.1") -TestPorts @(443, 80)
#>

[CmdletBinding()]
param(
    [string[]]$TestHosts = @("8.8.8.8", "1.1.1.1", "google.com"),
    [int[]]$TestPorts = @(443, 80),
    [string[]]$CriticalServices = @("Spooler", "Dnscache", "LanmanWorkstation", "W32Time", "EventLog", "Winmgmt"),
    [string]$OutputDir = ""
)

$ErrorActionPreference = 'SilentlyContinue'
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $baseDir = if ($PSScriptRoot) { Split-Path -Parent $PSScriptRoot } else { (Get-Location).Path }
    $OutputDir = Join-Path $baseDir "reports"
}
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$nowReadable = Get-Date -Format "dd/MM/yyyy HH:mm:ss"

if (-not (Test-Path -LiteralPath $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  WINDOWS SUPPORT TOOLKIT - DIAGNOSTICO N2 / NOC" -ForegroundColor Cyan
Write-Host "  Inicio: $nowReadable" -ForegroundColor Gray
Write-Host "============================================================`n" -ForegroundColor Cyan

# 1. Sistema Operacional e Uptime
Write-Host "[1/5] Coletando informacoes do sistema..." -ForegroundColor Yellow
$os = Get-CimInstance -ClassName Win32_OperatingSystem
$cs = Get-CimInstance -ClassName Win32_ComputerSystem
$cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
$uptime = (Get-Date) - $os.LastBootUpTime

$totalRamGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 2)
$freeRamGB  = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
$usedRamPct = [math]::Round((($totalRamGB - $freeRamGB) / $totalRamGB) * 100, 1)

$sysInfo = [PSCustomObject]@{
    Hostname     = $env:COMPUTERNAME
    Usuario      = $env:USERNAME
    SO           = "$($os.Caption) ($($os.Version))"
    UltimoBoot   = $os.LastBootUpTime.ToString("dd/MM/yyyy HH:mm:ss")
    UptimeDias   = [math]::Round($uptime.TotalDays, 2)
    CPU          = $cpu.Name.Trim()
    CPUCargaPct  = $cpu.LoadPercentage
    RAMTotalGB   = $totalRamGB
    RAMLivreGB   = $freeRamGB
    RAMUsoPct    = $usedRamPct
}

Write-Host "  Host: $($sysInfo.Hostname) | SO: $($sysInfo.SO)"
Write-Host "  Uptime: $($sysInfo.UptimeDias) dias | CPU: $($sysInfo.CPUCargaPct)% | RAM: $($sysInfo.RAMUsoPct)% ($($sysInfo.RAMLivreGB) GB livres)`n"

# 2. Espaco em Disco
Write-Host "[2/5] Verificando discos locais..." -ForegroundColor Yellow
$disks = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
    $sizeGB = [math]::Round($_.Size / 1GB, 2)
    $freeGB = [math]::Round($_.FreeSpace / 1GB, 2)
    $freePct = if ($_.Size -gt 0) { [math]::Round(($_.FreeSpace / $_.Size) * 100, 1) } else { 0 }
    $status = if ($freePct -lt 10) { "CRITICO" } elseif ($freePct -lt 15) { "ALERTA" } else { "OK" }
    [PSCustomObject]@{
        Unidade  = $_.DeviceID
        TotalGB  = $sizeGB
        LivreGB  = $freeGB
        LivrePct = $freePct
        Status   = $status
    }
}
foreach ($d in $disks) {
    $color = if ($d.Status -eq "CRITICO") { "Red" } elseif ($d.Status -eq "ALERTA") { "Yellow" } else { "Green" }
    Write-Host ("  [{0}] Unidade {1} - {2} GB livres de {3} GB ({4}%)" -f $d.Status, $d.Unidade, $d.LivreGB, $d.TotalGB, $d.LivrePct) -ForegroundColor $color
}
Write-Host ""

# 3. Rede e Interfaces Ativas (incluindo VPN)
Write-Host "[3/5] Verificando interfaces de rede e DNS..." -ForegroundColor Yellow
$adapters = Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' } | ForEach-Object {
    $ipv4 = ($_.IPv4Address | Select-Object -ExpandProperty IPAddress) -join ", "
    $gw   = ($_.IPv4DefaultGateway | Select-Object -ExpandProperty NextHop) -join ", "
    $dns  = ($_.DNSServer | Where-Object { $_.AddressFamily -eq 2 } | Select-Object -ExpandProperty ServerAddresses) -join ", "
    $isVpn = ($_.InterfaceAlias -match 'VPN|Forti|OpenVPN|WireGuard|TAP|TUN|Cisco|AnyConnect') -or
             ($_.InterfaceDescription -match 'VPN|Forti|TAP|Tunnel|WAN Miniport')
    [PSCustomObject]@{
        Interface = $_.InterfaceAlias
        Descricao = $_.InterfaceDescription
        Tipo      = if ($isVpn) { "VPN" } else { "LAN/Wi-Fi" }
        IPv4      = if ($ipv4) { $ipv4 } else { "-" }
        Gateway   = if ($gw) { $gw } else { "-" }
        DNS       = if ($dns) { $dns } else { "-" }
    }
}
foreach ($a in $adapters) {
    Write-Host ("  [{0}] {1} | IP: {2} | GW: {3} | DNS: {4}" -f $a.Tipo, $a.Interface, $a.IPv4, $a.Gateway, $a.DNS)
}
Write-Host ""

# 4. Conectividade (ICMP, DNS e Portas TCP)
Write-Host "[4/5] Testando conectividade (Ping, DNS e Portas TCP)..." -ForegroundColor Yellow
$connectivity = foreach ($target in $TestHosts) {
    $ping = Test-Connection -ComputerName $target -Count 2 -ErrorAction SilentlyContinue
    $avgMs = if ($ping) { [math]::Round(($ping | Measure-Object ResponseTime -Average).Average, 1) } else { $null }
    $dnsOk = $false
    try {
        if (Resolve-DnsName -Name $target -ErrorAction Stop) { $dnsOk = $true }
    } catch { $dnsOk = $false }

    $status = if ($ping) { "OK" } else { "FALHA" }
    $color  = if ($ping) { "Green" } else { "Red" }
    Write-Host ("  [{0}] Host: {1,-15} | Latencia media: {2} ms | DNS: {3}" -f $status, $target, $(if($avgMs -ne $null){$avgMs}else{"-"}), $(if($dnsOk){"OK"}else{"-"})) -ForegroundColor $color

    [PSCustomObject]@{
        Destino       = $target
        PingStatus    = $status
        LatenciaMedia = $avgMs
        DNSResolvido  = $dnsOk
    }
}

$portHost = ($TestHosts | Where-Object { $_ -notmatch '^\d+\.\d+\.\d+\.\d+$' } | Select-Object -First 1)
if (-not $portHost) { $portHost = "google.com" }

$portTests = foreach ($port in $TestPorts) {
    $tnc = Test-NetConnection -ComputerName $portHost -Port $port -WarningAction SilentlyContinue
    $ok  = [bool]$tnc.TcpTestSucceeded
    $color = if ($ok) { "Green" } else { "Red" }
    Write-Host ("  [{0}] Porta TCP {1} em {2}" -f $(if($ok){"ABERTA"}else{"FECHADA"}), $port, $portHost) -ForegroundColor $color
    [PSCustomObject]@{
        Host  = $portHost
        Porta = $port
        Aberta = $ok
    }
}
Write-Host ""

# 5. Servicos Criticos
Write-Host "[5/5] Verificando servicos criticos do Windows..." -ForegroundColor Yellow
$services = foreach ($svcName in $CriticalServices) {
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc) {
        $statusStr = $svc.Status.ToString()
        $color = if ($statusStr -eq "Running") { "Green" } else { "Yellow" }
        Write-Host ("  [{0,-7}] {1} ({2})" -f $statusStr, $svc.Name, $svc.DisplayName) -ForegroundColor $color
        [PSCustomObject]@{ Nome = $svc.Name; Descricao = $svc.DisplayName; Status = $statusStr }
    } else {
        Write-Host ("  [N/A    ] {0} (nao encontrado)" -f $svcName) -ForegroundColor DarkGray
        [PSCustomObject]@{ Nome = $svcName; Descricao = "Nao encontrado"; Status = "NaoEncontrado" }
    }
}

# Exportacao dos Relatorios
$reportObj = [PSCustomObject]@{
    GeradoEm       = $nowReadable
    Sistema        = $sysInfo
    Discos         = $disks
    Rede           = $adapters
    Conectividade  = $connectivity
    PortasTCP      = $portTests
    Servicos       = $services
}

$txtPath  = Join-Path $OutputDir ("diagnostico_n2_{0}_{1}.txt" -f $env:COMPUTERNAME, $timestamp)
$jsonPath = Join-Path $OutputDir ("diagnostico_n2_{0}_{1}.json" -f $env:COMPUTERNAME, $timestamp)

$lines = New-Object System.Collections.Generic.List[string]
$lines.Add("============================================================")
$lines.Add("RELATORIO DE DIAGNOSTICO N2 / NOC")
$lines.Add("Gerado em: $nowReadable")
$lines.Add("============================================================")
$lines.Add("")
$lines.Add("--- 1. SISTEMA ---")
$lines.Add(($sysInfo | Format-List | Out-String).Trim())
$lines.Add("")
$lines.Add("--- 2. DISCOS ---")
$lines.Add(($disks | Format-Table -AutoSize | Out-String).Trim())
$lines.Add("")
$lines.Add("--- 3. REDE E VPN ---")
$lines.Add(($adapters | Format-Table -AutoSize | Out-String).Trim())
$lines.Add("")
$lines.Add("--- 4. CONECTIVIDADE ---")
$lines.Add(($connectivity | Format-Table -AutoSize | Out-String).Trim())
$lines.Add("")
$lines.Add("--- 4.1 PORTAS TCP ---")
$lines.Add(($portTests | Format-Table -AutoSize | Out-String).Trim())
$lines.Add("")
$lines.Add("--- 5. SERVICOS CRITICOS ---")
$lines.Add(($services | Format-Table -AutoSize | Out-String).Trim())

$lines | Set-Content -LiteralPath $txtPath -Encoding UTF8
$reportObj | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $jsonPath -Encoding UTF8

Write-Host "`n============================================================" -ForegroundColor Cyan
Write-Host "  Diagnostico concluido com sucesso!" -ForegroundColor Green
Write-Host "  Relatorio TXT : $txtPath" -ForegroundColor Gray
Write-Host "  Relatorio JSON: $jsonPath" -ForegroundColor Gray
Write-Host "============================================================" -ForegroundColor Cyan
