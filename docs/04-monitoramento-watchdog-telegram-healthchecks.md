# 04 — Monitoramento: Watchdog (`systemd`) + Telegram + Healthchecks.io

Uma arquitetura de monitoramento em **duas camadas** ideal para *home servers* com pouca RAM (~1 GB, sem Docker):

- **Camada Interna (`scripts/tvbox-monitor.sh` + `systemd timer`):** roda a cada **30 minutos**, consome **~0 MB de RAM** em repouso, verifica serviços, HD externo, temperatura e discos, **tenta reiniciar automaticamente** qualquer serviço que cair e avisa no **Telegram** apenas quando há problema ou recuperação (sem spam).
- **Camada Externa ([Healthchecks.io](https://healthchecks.io)):** funciona como *dead man's switch*. Como um script rodando dentro da TV Box não consegue avisar se ela desligar da tomada ou perder internet, a cada execução saudável o script envia um ping HTTPS para o Healthchecks.io; se o sinal parar, o próprio Healthchecks.io dispara o alerta.

---

## Passo 1 — Criar um Bot de Monitoramento no Telegram

1. No Telegram, procure por **`@BotFather`** (conta verificada).
2. Envie `/newbot`, escolha um nome (ex.: `TVBox Monitor`) e um username terminando em `bot`.
3. Guarde o **Token** gerado (`123456789:ABCdef...`).
4. **Obrigatório:** abra o chat do seu novo bot e aperte **Iniciar / Start** (envie um `oi`). Bots não conseguem enviar a primeira mensagem para você sem isso.
5. Para descobrir seu **`Chat ID`** numérico, envie qualquer mensagem para **`@userinfobot`** e anote o número retornado em `Id`.

---

## Passo 2 — Configurar o Check no Healthchecks.io

1. Crie uma conta gratuita em [https://healthchecks.io](https://healthchecks.io).
2. Clique em **Add Check** e configure:
   - **Name:** `rk322x-box`
   - **Period:** `30 minutes`
   - **Grace Time:** `30 minutes` *(evita falsos alarmes em oscilações curtas; alerta após ~1 hora sem sinal)*
3. Clique em **Save** e copie a **Ping URL** (`https://hc-ping.com/SEU_CODIGO`).
4. Em **Integrations** → **Telegram**, siga as instruções para enviar `/start` ao **`@HealthchecksBot`** e clicar no link de confirmação para receber os alertas externos direto no Telegram (além de e-mail).

---

## Passo 3 — Instalar o Watchdog na TV Box

1. Copie o script [`scripts/tvbox-monitor.sh`](../scripts/tvbox-monitor.sh) e as unidades `systemd` para o servidor:
   ```bash
   sudo install -m 755 scripts/tvbox-monitor.sh /usr/local/bin/tvbox-monitor.sh
   sudo cp systemd/tvbox-monitor.service /etc/systemd/system/
   sudo cp systemd/tvbox-monitor.timer /etc/systemd/system/
   ```
   *(Se estiver editando no Windows, garanta que os arquivos estejam com quebra de linha LF: `sudo sed -i 's/\r$//' /usr/local/bin/tvbox-monitor.sh`.)*

2. Crie o arquivo de credenciais protegido (apenas `root` pode ler) a partir de [`configs/tvbox-monitor.env.example`](../configs/tvbox-monitor.env.example):
   ```bash
   sudo cp configs/tvbox-monitor.env.example /etc/tvbox-monitor.env
   sudo chmod 600 /etc/tvbox-monitor.env
   sudo nano /etc/tvbox-monitor.env
   ```
   Preencha `TG_TOKEN`, `TG_CHAT_ID`, `HC_URL`, além dos serviços (`SYSTEM_SERVICES`) e ponto de montagem (`MOUNT_POINT`) que deseja vigiar.

3. Ative o timer no `systemd`:
   ```bash
   sudo systemctl daemon-reload
   sudo systemctl enable --now tvbox-monitor.timer
   systemctl list-timers tvbox-monitor.timer
   ```

---

## Passo 4 — Testar o Monitoramento

Execute o modo de teste para confirmar que o Telegram e o Healthchecks.io responderam:

```bash
sudo /usr/local/bin/tvbox-monitor.sh --test
```

Resultado esperado:
- Você recebe imediatamente no Telegram uma mensagem **`✅ Teste do Vigia`** com temperatura e uso de RAM.
- No painel do Healthchecks.io, o check muda de **New** (cinza) para **Up** (verde).
