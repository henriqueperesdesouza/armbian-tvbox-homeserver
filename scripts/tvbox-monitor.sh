#!/usr/bin/env bash
# Watchdog leve para Home Server Armbian (sem Docker, ~0 MB RAM em repouso).
# Verifica serviços systemd, ponto de montagem de HD externo, temperatura e discos.
# Envia alertas apenas em mudança de estado/recuperação via Telegram e envia ping ao Healthchecks.io.

set -u

ENV_FILE="/etc/tvbox-monitor.env"
STATE_FILE="/var/lib/tvbox-monitor.state"
TEST_MODE="${1:-}"

if [ -f "$ENV_FILE" ]; then
    # shellcheck disable=SC1090
    source "$ENV_FILE"
fi

SYSTEM_SERVICES="${SYSTEM_SERVICES:-pihole-FTL smbd nmbd minidlna tailscaled fail2ban}"
MOUNT_POINT="${MOUNT_POINT:-/mnt/hd_externo}"
MAX_TEMP_C="${MAX_TEMP_C:-82}"
MAX_DISK_PCT="${MAX_DISK_PCT:-85}"

send_tg() {
    local msg="$1"
    if [ -n "${TG_TOKEN:-}" ] && [ -n "${TG_CHAT_ID:-}" ] && [[ "$TG_TOKEN" != COLE_* ]]; then
        curl -fsS -m 10 -X POST "https://api.telegram.org/bot${TG_TOKEN}/sendMessage" \
            -d "chat_id=${TG_CHAT_ID}" \
            --data-urlencode "text=${msg}" >/dev/null 2>&1 || true
    fi
}

ping_hc() {
    local suffix="${1:-}"
    if [ -n "${HC_URL:-}" ] && [[ "$HC_URL" != COLE_* ]]; then
        curl -fsS -m 10 --retry 2 "${HC_URL}${suffix}" >/dev/null 2>&1 || true
    fi
}

ISSUES=()
RECOVERED=()

# 1. Serviços systemd críticos
for svc in $SYSTEM_SERVICES; do
    if ! systemctl is-active --quiet "$svc"; then
        systemctl restart "$svc" >/dev/null 2>&1 || true
        sleep 2
        if systemctl is-active --quiet "$svc"; then
            RECOVERED+=("Serviço $svc caiu, mas foi reiniciado com sucesso")
        else
            ISSUES+=("Serviço $svc FORA DO AR (falha ao reiniciar)")
        fi
    fi
done

# 2. Ponto de montagem do armazenamento externo (se configurado)
if [ -n "$MOUNT_POINT" ]; then
    if ! mountpoint -q "$MOUNT_POINT"; then
        mount "$MOUNT_POINT" >/dev/null 2>&1 || true
        if mountpoint -q "$MOUNT_POINT"; then
            RECOVERED+=("Armazenamento $MOUNT_POINT desmontou e foi remontado")
        else
            ISSUES+=("Armazenamento $MOUNT_POINT DESMONTADO")
        fi
    fi
fi

# 3. Temperatura do SoC
TEMP_RAW=$(cat /sys/class/thermal/thermal_zone0/temp 2>/dev/null || echo 0)
TEMP_C=$(( TEMP_RAW / 1000 ))
if [ "$TEMP_C" -ge "$MAX_TEMP_C" ]; then
    ISSUES+=("Temperatura alta: ${TEMP_C}°C (limite: ${MAX_TEMP_C}°C)")
fi

# 4. Uso de disco (/ e /var/log em zram)
for mp in / /var/log; do
    USE=$(df -P "$mp" 2>/dev/null | awk 'NR==2 {gsub("%",""); print $5}')
    if [ -n "$USE" ] && [ "$USE" -ge "$MAX_DISK_PCT" ]; then
        ISSUES+=("Disco $mp cheio: ${USE}% (limite: ${MAX_DISK_PCT}%)")
    fi
done

HOST=$(hostname)
PREV_STATE=$(cat "$STATE_FILE" 2>/dev/null || echo "OK")

if [ "$TEST_MODE" = "--test" ]; then
    RAM_INFO=$(free -h | awk '/^Mem:/{print $3 "/" $2 " (disponível: " $7 ")"}')
    MSG="✅ Teste do Vigia ($HOST)
Temp: ${TEMP_C}°C | RAM: ${RAM_INFO}
Problemas encontrados: ${#ISSUES[@]}"
    send_tg "$MSG"
    ping_hc ""
    echo "$MSG"
    exit 0
fi

if [ "${#ISSUES[@]}" -gt 0 ]; then
    SUMMARY=$(printf "• %s\n" "${ISSUES[@]}")
    if [ "$PREV_STATE" != "$SUMMARY" ]; then
        send_tg "🚨 ALERTA $HOST (${TEMP_C}°C):
${SUMMARY}"
        printf "%s" "$SUMMARY" > "$STATE_FILE"
    fi
    ping_hc "/fail"
else
    if [ "${#RECOVERED[@]}" -gt 0 ]; then
        REC_TXT=$(printf "• %s\n" "${RECOVERED[@]}")
        send_tg "⚠️ $HOST — Recuperação automática (${TEMP_C}°C):
${REC_TXT}"
    fi
    if [ "$PREV_STATE" != "OK" ]; then
        send_tg "✅ $HOST voltou ao normal (${TEMP_C}°C)."
        echo "OK" > "$STATE_FILE"
    fi
    ping_hc ""
fi
