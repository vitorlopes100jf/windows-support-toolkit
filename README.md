# Windows Support Toolkit (N2 / NOC / Infraestrutura)

![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-5391FE?style=flat-square&logo=powershell&logoColor=white)
![Windows](https://img.shields.io/badge/Windows-10%20%7C%2011%20%7C%20Server-0078D6?style=flat-square&logo=windows&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-22C55E?style=flat-square)
![Focus](https://img.shields.io/badge/Foco-Suporte%20N2%20%7C%20NOC%20%7C%20Infra-0EA5E9?style=flat-square)

Conjunto de scripts em **PowerShell** desenvolvido para **diagnóstico rápido, manutenção preventiva e auditoria de certificados digitais (PKI/TLS)** em estações e servidores Windows — inspirado em rotinas reais de **Suporte Técnico N2, Operações (NOC) e Sustentação de Sistemas**.

> **Objetivo:** reduzir o tempo médio de atendimento (TMA) em chamados recorrentes de rede, lentidão, serviços travados e certificados vencidos, gerando evidências estruturadas (`.txt` e `.json`) prontas para anexar em ferramentas de ITSM (GLPI, Jira Service Management, ServiceNow).

---

## Fluxo de Atuação do Toolkit

```mermaid
flowchart LR
    A["Chamado / Incidente N2"] --> B["1. Diagnostico-N2.ps1<br/>Sistema, Disco, Rede/VPN,<br/>DNS, Portas e Servicos"]
    A --> C["2. Limpeza-Manutencao-Windows.ps1<br/>Modo -Simular ou Limpeza Segura<br/>(Temp, CrashDumps, Navegadores)"]
    A --> D["3. Verificar-Certificados-SSL.ps1<br/>Windows Store (PKI) +<br/>Endpoints HTTPS Remotos"]
    B --> E["Relatorios TXT + JSON<br/>prontos para ITSM / Chamado"]
    C --> E
    D --> E
```

---

## Estrutura do Repositório

```text
windows-support-toolkit/
├── scripts/
│   ├── Diagnostico-N2.ps1              # Coleta completa de saúde do sistema, rede, portas e serviços
│   ├── Limpeza-Manutencao-Windows.ps1  # Limpeza segura de arquivos temporários/caches com modo -Simular
│   └── Verificar-Certificados-SSL.ps1  # Auditoria de validade de certificados locais (PKI) e HTTPS
├── reports/                            # Gerada automaticamente em tempo de execução (ignorada pelo Git)
├── .gitignore
├── LICENSE
└── README.md
```

---

## Scripts Disponíveis

### 1. `Diagnostico-N2.ps1` — Checklist Automatizado de Saúde (N2 / NOC)
Executa uma bateria de verificações em poucos segundos e exporta relatórios em `.txt` e `.json` na pasta `reports/`:
- **Sistema & Uptime:** hostname, versão do Windows, último boot, carga de CPU e uso de memória RAM.
- **Armazenamento:** espaço livre por partição com classificação automática (`OK`, `ALERTA < 15%`, `CRITICO < 10%`).
- **Rede & VPN:** adaptadores ativos, IPv4, gateway padrão, DNS e identificação automática de interfaces VPN.
- **Conectividade & Portas TCP:** teste de ping/latência média, resolução DNS e verificação de portas TCP configuráveis.
- **Serviços Críticos:** status de serviços essenciais (`Spooler`, `Dnscache`, `LanmanWorkstation`, `W32Time`, `EventLog`, `Winmgmt`).

```powershell
# Execucao padrao
.\scripts\Diagnostico-N2.ps1

# Com hosts e portas personalizados
.\scripts\Diagnostico-N2.ps1 -TestHosts @("8.8.8.8", "1.1.1.1", "google.com") -TestPorts @(443, 80)
```

---

### 2. `Limpeza-Manutencao-Windows.ps1` — Limpeza Preventiva Segura
Realiza manutenção preventiva sem remover arquivos pessoais do usuário, ignorando arquivos em uso com segurança:
- Limpa `Temp` do usuário, `CrashDumps`, `C:\Windows\Temp` (quando executado como Administrador) e, opcionalmente, caches de Chrome e Edge (`-IncluirNavegadores`).
- **Modo Simulação (`-Simular`):** calcula arquivos e espaço em MB que seriam liberados **sem apagar nada**.
- Salva log detalhado de execução em `reports/`.

```powershell
# Recomendado: testar primeiro em modo simulacao (nada sera apagado)
.\scripts\Limpeza-Manutencao-Windows.ps1 -Simular -IncluirNavegadores

# Execucao real
.\scripts\Limpeza-Manutencao-Windows.ps1
```

---

### 3. `Verificar-Certificados-SSL.ps1` — Auditoria de Certificados Digitais (PKI / HTTPS)
Previne indisponibilidade de sistemas por certificados expirados:
- **Repositório local do Windows (`CurrentUser\My` e `LocalMachine\My`):** identifica certificados vencidos ou próximos do vencimento conforme `-DiasAlerta`.
- **Endpoints HTTPS remotos (`-Endpoints`):** consulta diretamente o certificado TLS na porta `443`, exibindo data de expiração, dias restantes e emissor.

```powershell
# Auditoria local (alerta para certificados com <= 30 dias)
.\scripts\Verificar-Certificados-SSL.ps1 -DiasAlerta 30

# Auditoria local + endpoints HTTPS remotos
.\scripts\Verificar-Certificados-SSL.ps1 -DiasAlerta 30 -Endpoints "github.com,google.com"
```

---

## Exemplo de Saída no Terminal

```text
============================================================
  WINDOWS SUPPORT TOOLKIT - DIAGNOSTICO N2 / NOC
============================================================

[1/5] Coletando informacoes do sistema...
  Host: WORKSTATION-N2 | SO: Microsoft Windows 11 Pro
  Uptime: 2.40 dias | CPU: 18% | RAM: 54.2% (7.32 GB livres)

[2/5] Verificando discos locais...
  [OK]      Unidade C: - 112,40 GB livres de 476,00 GB (23,6%)
  [ALERTA]  Unidade D: - 58,10 GB livres de 500,00 GB (11,6%)

[3/5] Verificando interfaces de rede e DNS...
  [LAN/Wi-Fi] Ethernet | IP: 192.168.1.25 | GW: 192.168.1.1 | DNS: 8.8.8.8, 1.1.1.1

[4/5] Testando conectividade (Ping, DNS e Portas TCP)...
  [OK] Host: 8.8.8.8         | Latencia media: 24 ms | DNS: OK
  [OK] Host: 1.1.1.1         | Latencia media: 14 ms | DNS: OK
  [ABERTA] Porta TCP 443 em google.com

[5/5] Verificando servicos criticos do Windows...
  [Running] Spooler (Spooler de Impressao)
  [Running] Dnscache (Cliente DNS)
  [Running] LanmanWorkstation (Estacao de trabalho)
  [Running] EventLog (Log de Eventos do Windows)
```

---

## Pré-requisitos
- Windows 10, Windows 11 ou Windows Server.
- Windows PowerShell 5.1+ ou PowerShell 7+.
- Caso a política de execução bloqueie scripts locais, libere apenas para a sessão atual:
  ```powershell
  Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
  ```

---

## Próximas Evoluções (Roadmap)
- [ ] Exportação de relatório visual em HTML com indicadores de status (OK / Alerta / Crítico).
- [ ] Envio opcional de alertas críticos via Webhook (Telegram / Discord).
- [ ] Versão complementar em Bash para diagnóstico rápido em servidores Linux.

---

## Autor
**Vitor Lopes** — Analista de Suporte N2 & Sistemas | Infraestrutura, Redes, Linux & Windows, Automação e ERP  
[![LinkedIn](https://img.shields.io/badge/LinkedIn-Vitor%20Lopes-0A66C2?style=flat-square&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/vitor-lopes-100/)
