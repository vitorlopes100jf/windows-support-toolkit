<#
.SYNOPSIS
    Limpeza segura de arquivos temporarios e caches do Windows com modo de simulacao.
.DESCRIPTION
    Remove arquivos temporarios do usuario, Windows Temp (se executado como Administrador)
    e caches comuns de navegadores (Chrome, Edge e Firefox), registrando o espaco estimado
    liberado em um arquivo de log. Use -Simular para apenas visualizar o impacto sem apagar nada.
.EXAMPLE
    .\Limpeza-Manutencao-Windows.ps1 -Simular
.EXAMPLE
    .\Limpeza-Manutencao-Windows.ps1 -IncluirNavegadores
#>

[CmdletBinding()]
param(
    [switch]$Simular,
    [switch]$IncluirNavegadores,
    [string]$OutputDir = ""
)

$ErrorActionPreference = 'SilentlyContinue'
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
    $baseDir = if ($PSScriptRoot) { Split-Path -Parent $PSScriptRoot } else { (Get-Location).Path }
    $OutputDir = Join-Path $baseDir "reports"
}
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

if (-not (Test-Path -LiteralPath $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
}

$isAdmin = ([Security.Principal.WindowsPrincipal] [Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)

Write-Host "============================================================" -ForegroundColor Cyan
Write-Host "  WINDOWS SUPPORT TOOLKIT - LIMPEZA E MANUTENCAO" -ForegroundColor Cyan
Write-Host ("  Modo: {0} | Administrador: {1}" -f $(if($Simular){"SIMULACAO (nada sera apagado)"}else{"EXECUCAO REAL"}), $(if($isAdmin){"Sim"}else{"Nao"})) -ForegroundColor Gray
Write-Host "============================================================`n" -ForegroundColor Cyan

$targets = New-Object System.Collections.Generic.List[PSObject]
$targets.Add([PSCustomObject]@{ Nome = "Temp do Usuario"; Caminho = $env:TEMP; RequerAdmin = $false })
$targets.Add([PSCustomObject]@{ Nome = "Windows Temp"; Caminho = "C:\Windows\Temp"; RequerAdmin = $true })
$targets.Add([PSCustomObject]@{ Nome = "CrashDumps do Usuario"; Caminho = (Join-Path $env:LOCALAPPDATA "CrashDumps"); RequerAdmin = $false })

if ($IncluirNavegadores) {
    $targets.Add([PSCustomObject]@{ Nome = "Cache Google Chrome (Default)"; Caminho = (Join-Path $env:LOCALAPPDATA "Google\Chrome\User Data\Default\Cache\Cache_Data"); RequerAdmin = $false })
    $targets.Add([PSCustomObject]@{ Nome = "Cache Microsoft Edge (Default)"; Caminho = (Join-Path $env:LOCALAPPDATA "Microsoft\Edge\User Data\Default\Cache\Cache_Data"); RequerAdmin = $false })
    $targets.Add([PSCustomObject]@{ Nome = "Code Cache Chrome"; Caminho = (Join-Path $env:LOCALAPPDATA "Google\Chrome\User Data\Default\Code Cache"); RequerAdmin = $false })
    $targets.Add([PSCustomObject]@{ Nome = "Code Cache Edge"; Caminho = (Join-Path $env:LOCALAPPDATA "Microsoft\Edge\User Data\Default\Code Cache"); RequerAdmin = $false })
}

$totalBytes = 0
$totalFiles = 0
$logLines = New-Object System.Collections.Generic.List[string]
$logLines.Add("LOG DE LIMPEZA - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss') - Simular=$Simular - Admin=$isAdmin")
$logLines.Add("------------------------------------------------------------")

foreach ($t in $targets) {
    if ($t.RequerAdmin -and -not $isAdmin) {
        Write-Host ("[PULADO] {0} - requer execucao como Administrador." -f $t.Nome) -ForegroundColor DarkYellow
        $logLines.Add("[PULADO] $($t.Nome) ($($t.Caminho)) - requer Admin")
        continue
    }
    if (-not (Test-Path -LiteralPath $t.Caminho)) {
        Write-Host ("[N/A   ] {0} - caminho nao encontrado." -f $t.Nome) -ForegroundColor DarkGray
        continue
    }

    $items = Get-ChildItem -LiteralPath $t.Caminho -Recurse -File -Force -ErrorAction SilentlyContinue
    $count = ($items | Measure-Object).Count
    $bytes = ($items | Measure-Object -Property Length -Sum).Sum
    if (-not $bytes) { $bytes = 0 }
    $mb = [math]::Round($bytes / 1MB, 2)

    if ($Simular) {
        Write-Host ("[SIMUL.] {0,-32} -> {1,5} arquivos ({2,7} MB)" -f $t.Nome, $count, $mb) -ForegroundColor Yellow
        $logLines.Add("[SIMULACAO] $($t.Nome): $count arquivos / $mb MB")
        $totalBytes += $bytes
        $totalFiles += $count
    } else {
        $removed = 0
        $removedBytes = 0
        foreach ($f in $items) {
            try {
                $len = $f.Length
                Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
                $removed++
                $removedBytes += $len
            } catch {
                # Arquivo em uso pelo sistema/navegador - ignorado com seguranca
            }
        }
        $removedMB = [math]::Round($removedBytes / 1MB, 2)
        Write-Host ("[LIMPO ] {0,-32} -> {1,5}/{2} arquivos removidos ({3,7} MB)" -f $t.Nome, $removed, $count, $removedMB) -ForegroundColor Green
        $logLines.Add("[LIMPO] $($t.Nome): $removed/$count arquivos removidos / $removedMB MB")
        $totalBytes += $removedBytes
        $totalFiles += $removed
    }
}

$totalMB = [math]::Round($totalBytes / 1MB, 2)
$logPath = Join-Path $OutputDir ("limpeza_manutencao_{0}.log" -f $timestamp)
$logLines.Add("------------------------------------------------------------")
$logLines.Add("TOTAL: $totalFiles arquivos | $totalMB MB")
$logLines | Set-Content -LiteralPath $logPath -Encoding UTF8

Write-Host "`n============================================================" -ForegroundColor Cyan
Write-Host ("  Total {0}: {1} arquivos ({2} MB)" -f $(if($Simular){"identificado na simulacao"}else{"liberado"}), $totalFiles, $totalMB) -ForegroundColor Green
Write-Host "  Log salvo em: $logPath" -ForegroundColor Gray
Write-Host "============================================================" -ForegroundColor Cyan
