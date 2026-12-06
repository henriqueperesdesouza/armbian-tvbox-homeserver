# Home Server Armbian em TV Box Antiga (`rk322x-box`)

Guia completo e arquivos de configuração prontos para transformar uma TV Box antiga baseada em **Rockchip RK322x** (ARMv7 32-bit, ~1 GB de RAM) em um **servidor doméstico 24/7** estável, seguro e enxuto — sem Docker, rodando direto no **Armbian (Debian 12 Bookworm)**.

---

## Arquitetura do Projeto

```mermaid
flowchart LR
    subgraph Rede_Casa["Rede Local (192.168.1.0/24)"]
        PC["PC / Notebook"]
        TV["Smart TVs (DLNA)"]
        CEL["Celulares"]
    end

    EXT["Acesso Externo (4G / Fora de Casa)"]

    subgraph TVBox["TV Box Armbian (192.168.1.230)"]
        UFW["UFW Firewall + Fail2ban"]
        PI["Pi-hole v6 (DNS + Bloqueio)"]
        SMB["Samba (Arquivos LAN)"]
        DLNA["MiniDLNA (Mídia Direct Play)"]
        TS["Tailscale (VPN WireGuard)"]
        MON["Watchdog systemd (30 min)"]
    end

    TG["Telegram Bot (Alertas)"]
    HC["Healthchecks.io (Dead Man Switch)"]

    PC -->|SSH / Samba / DNS| UFW
    CEL -->|DNS / Samba| UFW
    TV -->|DLNA :8200| UFW
    EXT -->|Túnel Criptografado| TS
    UFW --> PI
    UFW --> SMB
    UFW --> DLNA
    TS --> UFW
    MON -->|Alerta em falha / recuperação| TG
    MON -->|Ping periódico| HC
    HC -->|Alerta se servidor cair| TG
```

---

## Hardware de Referência e Benchmarks Reais

Testado em uma TV Box `rk322x-box` com imagem `Armbian_24.2.5_Rk322x-box_bookworm_current_6.6.22_minimal.img` (atualizada para kernel `6.18.44-current-rockchip`):

| Componente | Especificação / Resultado (`sysbench 1.0.20`) |
| :--- | :--- |
| **CPU** | Quad-Core ARM Cortex-A7 (`armv7l`, 32-bit), `600–1392 MHz` (`cpu-hs`, governor `ondemand`) |
| **Memória RAM** | ~`970 MiB` DDR3 (`dpll` @ `600 MHz` / `1200 MT/s`) + `485 MiB` swap (`zram`) |
| **CPU Benchmark (1 thread, 10s)** | `53.42 events/s` (latência média `18.69 ms`) |
| **CPU Benchmark (4 threads, 10s)** | `197.89 events/s` (escala de `3.70x` nos 4 núcleos) |
| **RAM — Leitura (blocos 1 MiB, 2 GiB)** | `849.87 MiB/s` |
| **RAM — Escrita (blocos 1 MiB, 2 GiB)** | `980.64 MiB/s` |
| **Temperatura (antes → depois de ajustar dissipador)** | `83–89 °C` → **`62–70 °C`** em operação contínua |
| **Consumo total de RAM (todos os serviços ativos)** | **`~140–155 MiB`** de `970 MiB` (mais de `800 MiB` livres!) |

> **Por que não usar Docker / AdGuard Home aqui?**
> Em 1 GB de RAM, o AdGuard Home facilmente ultrapassa `300 MiB` de RAM dependendo das listas. O **Pi-hole v6** (`pihole-FTL` em C) rodando nativamente no sistema consome **`~10 MiB` de RSS** mesmo com mais de **400 mil domínios bloqueados**.

---

## Estrutura do Repositório

```text
armbian-tvbox-homeserver/
├── README.md
├── LICENSE
├── .gitignore
├── docs/
│   ├── 01-instalacao-armbian-e-rede.md
│   ├── 02-servicos-pihole-samba-minidlna.md
│   ├── 03-seguranca-ssh-ufw-fail2ban.md
│   └── 04-monitoramento-watchdog-telegram-healthchecks.md
├── scripts/
│   └── tvbox-monitor.sh
├── systemd/
│   ├── tvbox-monitor.service
│   └── tvbox-monitor.timer
└── configs/
    ├── tvbox-monitor.env.example
    ├── pip.conf
    ├── fail2ban/
    │   └── jail.local
    ├── samba/
    │   └── smb.conf.example
    └── minidlna/
        └── minidlna.conf.example
```

---

## Guias Passo a Passo

1. **[01 — Instalação do Armbian, SSH sem senha, Benchmarks e Rede](docs/01-instalacao-armbian-e-rede.md)**
   Setup headless (mesmo sem HDMI/Wi-Fi), chave SSH `ed25519` no Windows, checagem de clock DDR e `sysbench`, IP estático via `nmcli`/`nmtui`, `piwheels` para `armv7l` e diagnóstico de *Port Isolation* em roteadores de operadora.
2. **[02 — Serviços: Pi-hole v6, Samba, MiniDLNA e Tailscale](docs/02-servicos-pihole-samba-minidlna.md)**
   Instalação do Pi-hole v6, listas HaGeZi (400k+ domínios), atualização automática semanal, montagem segura de HD externo USB (`nofail`), compartilhamento Samba/MiniDLNA e acesso remoto via Tailscale.
3. **[03 — Segurança: SSH Hardening, UFW Firewall e Fail2ban](docs/03-seguranca-ssh-ufw-fail2ban.md)**
   Bloqueio de senha para `root` no SSH, regras de firewall `ufw` para rede doméstica + Tailscale (sem quebrar Samba/DLNA), `fail2ban` com `python3-systemd` no Debian Bookworm e `unattended-upgrades`.
4. **[04 — Monitoramento: Watchdog + Bot Telegram + Healthchecks.io](docs/04-monitoramento-watchdog-telegram-healthchecks.md)**
   Vigia leve em Bash via `systemd timer` a cada 30 minutos (recuperação automática de serviços + alerta no Telegram + proteção de ponto de montagem/temperatura) combinado com *dead man's switch* externo no Healthchecks.io.

---

## Licença

Distribuído sob a licença **MIT**. Veja [LICENSE](LICENSE).
