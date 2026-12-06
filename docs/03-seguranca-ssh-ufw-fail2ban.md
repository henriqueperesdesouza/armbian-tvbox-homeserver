# 03 — Segurança: SSH Hardening, UFW Firewall e Fail2ban

Práticas essenciais para proteger um servidor doméstico exposto à rede local e conectado via Tailscale, sem quebrar serviços de descoberta como Samba e MiniDLNA.

---

## 1. Endurecimento do SSH (`/etc/ssh/sshd_config`)

1. Use um usuário comum com `sudo` para o dia a dia e **senhas diferentes** para o usuário comum e para o `root`:
   ```bash
   passwd            # altera a senha do usuário atual (usada pelo sudo)
   sudo passwd root  # altera a senha do root (para emergências)
   ```
2. Proíba login de `root` por senha no SSH (mantendo acesso apenas por chave SSH `ed25519`):
   ```bash
   sudo nano /etc/ssh/sshd_config
   ```
   Defina:
   ```text
   PermitRootLogin prohibit-password
   ```
3. **Sempre teste a sintaxe antes de reiniciar o SSH** (evita ficar trancado fora por erro de digitação):
   ```bash
   sudo sshd -t && sudo systemctl restart ssh
   ```

---

## 2. Firewall UFW (Sem Quebrar Samba, MiniDLNA ou Jellyfin)

Em vez de abrir porta por porta toda vez que um serviço novo for instalado (esquecendo portas UDP de descoberta como `1900` SSDP ou `137/138` NetBIOS), a abordagem mais limpa em servidor doméstico é **bloquear tudo de fora por padrão** e liberar apenas a **sub-rede local** e a **interface do Tailscale**:

```bash
sudo apt install -y ufw

sudo ufw default deny incoming
sudo ufw default allow outgoing

# Libera tráfego vindo da sua rede local (ajuste para sua faixa, ex.: 192.168.1.0/24)
sudo ufw allow from 192.168.1.0/24

# Libera tráfego vindo pela interface criptografada do Tailscale
sudo ufw allow in on tailscale0

# Permite conexões P2P diretas do WireGuard/Tailscale
sudo ufw allow 41641/udp

sudo ufw enable
sudo ufw status verbose
```

> **Atenção:** se você trocar de roteador e a faixa de IP da sua casa mudar (por exemplo, de `192.168.1.0/24` para `192.168.0.0/24`), lembre-se de adicionar a nova faixa com `sudo ufw allow from 192.168.0.0/24 && sudo ufw reload`.

---

## 3. Fail2ban no Debian 12 Bookworm

O Fail2ban bloqueia automaticamente IPs que errarem a senha do SSH repetidamente.

> **Detalhe importante do Debian 12 Bookworm:** o log de autenticação do SSH fica no `systemd-journald` (e não mais em `/var/log/auth.log` por padrão). Sem o pacote **`python3-systemd`** e `backend = systemd`, o `fail2ban.service` falha ao iniciar com erro `status=255/EXCEPTION`.

```bash
sudo apt install -y fail2ban python3-systemd
```

Copie [`configs/fail2ban/jail.local`](../configs/fail2ban/jail.local) para `/etc/fail2ban/jail.local`:

```ini
[sshd]
enabled = true
backend = systemd
maxretry = 5
bantime = 1h
```

Ative e valide:

```bash
sudo systemctl enable --now fail2ban
sudo fail2ban-client status sshd
```

---

## 4. Atualizações Automáticas de Segurança

Para manter patches críticos do Debian aplicados automaticamente sem intervenção manual:

```bash
sudo apt install -y unattended-upgrades
```
