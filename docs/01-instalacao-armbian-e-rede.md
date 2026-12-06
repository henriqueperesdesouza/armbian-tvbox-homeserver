# 01 — Instalação do Armbian, SSH, Benchmarks e Rede

Este guia cobre a preparação inicial de uma TV Box **Rockchip RK322x** rodando Armbian minimal (`Bookworm`) de forma *headless* (via SSH, mesmo que vídeo HDMI ou Wi-Fi integrado não funcionem na sua placa).

---

## 1. Primeiro acesso e chave SSH (sem salvar senha no Windows)

Em vez de digitar senha toda vez ou guardá-la em scripts, gere um par de chaves **Ed25519** no Windows PowerShell e envie apenas a **chave pública** para o servidor:

```powershell
# 1. Gerar chave SSH no Windows
ssh-keygen -t ed25519 -f "$env:USERPROFILE\.ssh\id_ed25519"

# 2. Copiar a chave pública para a TV Box (substitua pelo IP atual dela)
Get-Content "$env:USERPROFILE\.ssh\id_ed25519.pub" | ssh root@192.168.1.230 "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

> **Segurança:** a senha digitada durante a cópia **não** fica salva no Windows — apenas a chave privada em `%USERPROFILE%\.ssh\id_ed25519` (protegida pelas permissões da sua pasta de usuário).

---

## 2. Atualização do sistema e `piwheels` (ARMv7 32-bit)

Atualize todos os pacotes do sistema:

```bash
sudo apt update && sudo apt upgrade -y
```

### Configurando o `piwheels` para pacotes Python
Processadores **ARMv7 32-bit (`armv7l`)** quase não têm *wheels* pré-compilados no PyPI padrão, fazendo o `pip` tentar compilar bibliotecas em C/Rust e travar por falta de RAM. Configure o **`piwheels`** globalmente usando [`configs/pip.conf`](../configs/pip.conf):

```bash
sudo tee /etc/pip.conf <<'EOF'
[global]
extra-index-url=https://www.piwheels.org/simple
EOF
```

---

## 3. Verificação de Hardware, Frequência da Memória e Benchmarks

### Conferir CPU, clock DDR, temperatura e disco

```bash
# Frequência da CPU e governor
lscpu | grep -E "Model name|Architecture|MHz"
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq
cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor

# Clock da memória DDR (pll_dpll / dpll no RK322x)
sudo grep -iE "ddr|dpll|armclk" /sys/kernel/debug/clk/clk_summary

# Temperatura atual (em milésimos de °C)
cat /sys/class/thermal/thermal_zone*/temp

# Memória RAM, zram e espaço em disco
free -h
swapon --show
df -h
```

### Benchmark de CPU e RAM com `sysbench`

```bash
sudo apt install -y sysbench

# CPU single-thread e multi-thread (4 núcleos)
sysbench cpu --threads=1 --time=10 run
sysbench cpu --threads=4 --time=10 run

# Velocidade de leitura e escrita na RAM
sysbench memory --memory-block-size=1M --memory-total-size=2G --memory-oper=read run
sysbench memory --memory-block-size=1M --memory-total-size=2G --memory-oper=write run
```

> **Dica de refrigeração:** TV Boxes costumam vir com dissipadores pequenos em gabinetes fechados. No caso real deste projeto, o sistema em repouso chegava a `76–89 °C`; após reencaixar o dissipador e abrir frestas de ventilação na carcaça, a temperatura caiu para **`62–70 °C`**.

---

## 4. Fixar IP Estático (`nmcli` ou `nmtui`)

Para que o Pi-hole, Samba e SSH tenham sempre o mesmo endereço na rede local:

### Opção A — Via `nmcli` (direto no terminal)

```bash
# Liste o nome exato da conexão ativa (ex.: "Wired connection 1")
nmcli -t -f NAME,TYPE,DEVICE con show --active

# Fixe o IP (ajuste para a faixa do seu roteador)
sudo nmcli con mod "Wired connection 1" \
  ipv4.addresses 192.168.1.230/24 \
  ipv4.gateway 192.168.1.1 \
  ipv4.dns "8.8.8.8,1.1.1.1" \
  ipv4.method manual \
  connection.autoconnect yes

sudo nmcli con up "Wired connection 1"
```

### Opção B — Via `nmtui` (interface interativa)
1. Execute `sudo nmtui` → **Edit a connection** → selecione **`Wired connection 1`** → **`<Edit...>`** *(cuidado para não selecionar `<Delete>`!)*.
2. Em **IPv4 CONFIGURATION**, mude de `<Automatic>` para **`<Manual>`** → **`<Show>`**.
3. Preencha **Addresses** com `192.168.1.230/24`, **Gateway** com `192.168.1.1` e **DNS servers** com `8.8.8.8` e `1.1.1.1`.
4. Confirme que **`[X] Automatically connect`** está marcado → **`<OK>`** → **`<Quit>`**.

---

## 5. Dicas de Rede e Armadilhas Comuns

- **Cabo vs. Wi-Fi em TV Box RK322x:** sempre prefira **cabo Ethernet** (`end0`). Chips Wi-Fi integrados comuns nessas placas (como o `ssv6051`) podem ser instáveis no *4-way handshake* WPA2 em kernels recentes (`4WAY_HANDSHAKE_TIMEOUT`). Se não for usar Wi-Fi, desative o rádio com `sudo nmcli radio wifi off`.
- **Evite duas interfaces na mesma sub-rede:** se usar apenas cabo, mantenha o Wi-Fi desligado; se usar apenas Wi-Fi, desative o `autoconnect` do cabo (`sudo nmcli con mod "Wired connection 1" connection.autoconnect no`) para não gerar conflito de rota/ARP.
- **Roteadores de operadora com *Port Isolation / Port Binding*:** se todos os aparelhos navegam na internet normalmente, mas o PC no cabo não encontra a TV Box na rede local (ping/SSH dão *timeout*), teste trocar o PC ou a TV Box de porta LAN (ex.: `LAN 4` vs. `LAN 1–3`) ou verifique com seu provedor se há isolamento entre portas LAN.
