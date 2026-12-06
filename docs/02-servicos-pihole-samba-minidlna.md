# 02 — Serviços: Pi-hole v6, Samba, MiniDLNA e Tailscale

Todos os serviços abaixo rodam nativamente no Debian Bookworm (sem Docker), consumindo juntos menos de **155 MiB** de RAM em repouso.

---

## 1. Pi-hole v6 (DNS + Bloqueio de Anúncios na Rede)

Em hardware com ~1 GB de RAM, o **Pi-hole v6** (`pihole-FTL` em C) usa cerca de **10 MiB de RAM** com mais de 400 mil domínios bloqueados, contra 150–350+ MiB de soluções em Go como o AdGuard Home.

### Instalação

```bash
curl -fsSL https://raw.githubusercontent.com/pi-hole/pi-hole/master/automated%20install/basic-install.sh -o /tmp/pihole-install.sh
sudo bash /tmp/pihole-install.sh
rm -f /tmp/pihole-install.sh
```

> Caso use `curl -sSL https://install.pi-hole.net | bash` e o atalho esteja fora do ar, baixar o `basic-install.sh` direto do repositório oficial no GitHub resolve o problema.

### Definir a senha do painel web e ajustes recomendados (Pi-hole v6)

```bash
# Definir senha do painel (http://192.168.1.230/admin)
sudo pihole setpassword

# Ativar DNSSEC e limitar retenção do SQLite a 30 dias (economiza espaço no eMMC/SD)
sudo pihole-FTL --config dns.dnssec true
sudo pihole-FTL --config database.maxDBdays 30

# Responder em qualquer interface local configurada (útil se alternar cabo/Wi-Fi)
sudo pihole-FTL --config dns.interface ""
```

### Adicionar listas extras de alta qualidade (HaGeZi)

Adicione as listas **HaGeZi Multi PRO** (anúncios e rastreadores com baixíssimo falso positivo) e **HaGeZi Threat Intelligence Mini** (malware e phishing) usando o `sqlite3` embutido no `pihole-FTL`:

```bash
sudo pihole-FTL sqlite3 /etc/pihole/gravity.db \
  "INSERT OR IGNORE INTO adlist (address, enabled, comment) VALUES
   ('https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/pro-onlydomains.txt', 1, 'HaGeZi Multi PRO'),
   ('https://raw.githubusercontent.com/hagezi/dns-blocklists/main/wildcard/tif.mini-onlydomains.txt', 1, 'HaGeZi Threat Intelligence Mini');"

sudo pihole -g
```

### Atualização automática das listas
O Pi-hole já instala `/etc/cron.d/pihole`, que executa `pihole updateGravity` **automaticamente todo domingo às 03:07**. Certifique-se apenas de que o `cron` está ativo (`systemctl is-active cron`).

### Configurar o DNS nos dispositivos (caso não possa alterar o DHCP do roteador)
- **Windows:** Propriedades do adaptador → **TCP/IPv4** → deixe o IP automático e preencha **Servidor DNS preferencial** = `192.168.1.230` *(deixe o alternativo em branco!)*. Desative **"Usar DNS seguro (DoH)"** nas configurações do navegador e, se a rede distribuir DNS via IPv6, ajuste/desative o IPv6 para evitar vazamento de consultas.
- **Android:** Wi-Fi → Editar rede → Opções avançadas → IP **Estático** → **DNS 1** = `192.168.1.230`, **DNS 2** em branco. Em **DNS Privado** do sistema, deixe **Desativado**.
- **iPhone (iOS):** Ajustes → Wi-Fi → **(i)** da rede → **Configurar DNS** → **Manual** → remova os atuais e adicione `192.168.1.230`.

---

## 2. HD Externo USB com Montagem Segura (`/etc/fstab`)

Descubra o UUID do seu HD externo e configure a montagem automática com **`nofail`** (assim, se o HD for desconectado, a TV Box ainda consegue dar boot normalmente):

```bash
sudo mkdir -p /mnt/hd_externo
sudo blkid /dev/sda1
```

Adicione ao final de `/etc/fstab` (substituindo `SEU_UUID_AQUI` e o tipo, ex.: `ntfs-3g` ou `ext4`):

```text
UUID=SEU_UUID_AQUI /mnt/hd_externo ntfs-3g rw,uid=0,gid=0,umask=000,nofail 0 0
```

Teste a montagem sem reiniciar:

```bash
sudo mount -a
df -h /mnt/hd_externo
```

---

## 3. Samba (Compartilhamento de Arquivos na Rede)

```bash
sudo apt install -y samba
```

Adicione a seção de compartilhamento do arquivo [`configs/samba/smb.conf.example`](../configs/samba/smb.conf.example) ao final de `/etc/samba/smb.conf`, valide e reinicie:

```bash
sudo testparm
sudo systemctl enable --now smbd nmbd
```

> **Segurança:** mesmo em compartilhamentos práticos com `guest ok = yes` para Smart TVs na LAN, mantenha o firewall `ufw` ativo liberando apenas sua sub-rede local e o Tailscale.

---

## 4. MiniDLNA (Streaming Direto para Smart TVs)

Muito mais leve que Jellyfin/Plex em hardware 32-bit de 1 GB de RAM (faz *Direct Play* com uso quase zero de CPU):

```bash
sudo apt install -y minidlna
```

Ajuste `/etc/minidlna.conf` seguindo [`configs/minidlna/minidlna.conf.example`](../configs/minidlna/minidlna.conf.example) e habilite:

```bash
sudo systemctl enable --now minidlna
```

A interface informativa fica disponível em `http://192.168.1.230:8200`.

---

## 5. Tailscale (Acesso Remoto Seguro Sem Abrir Portas)

Permite acessar SSH, Pi-hole e Samba de qualquer lugar (ou contornar isolamento de portas no roteador local) por meio de túneis WireGuard:

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up
sudo systemctl enable --now tailscaled
tailscale ip -4
```

### Dicas no painel do Tailscale (`login.tailscale.com/admin/machines`)
1. Clique nos `...` do servidor → **Disable key expiry** (evita que a chave expire após 180 dias e derrube o acesso remoto).
2. *(Opcional)* Para usar o **Pi-hole na rua pelo Tailscale**, rode `sudo pihole-FTL --config dns.listeningMode ALL` na TV Box e adicione o IP `100.x.y.z` dela em **DNS → Nameservers** no painel do Tailscale.
