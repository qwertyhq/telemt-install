#!/bin/bash
set -e

# ============================================
# Telemt MTProto Proxy — интерактивная установка
# Полный сетап с нуля на чистом сервере
# ============================================

GREEN='\033[0;32m'
RED='\033[0;31m'
CYAN='\033[0;36m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo -e "${CYAN}╔══════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║   Telemt MTProto Proxy — Interactive Setup   ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════╝${NC}"
echo ""

# ===== Docker =====
if ! command -v docker &> /dev/null; then
    echo -e "${YELLOW}Docker не найден. Устанавливаю...${NC}"
    curl -fsSL https://get.docker.com | sh
    systemctl enable docker
    systemctl start docker
    echo -e "${GREEN}Docker установлен${NC}"
else
    echo -e "${GREEN}Docker найден${NC}"
fi
echo ""

# ===== Секрет =====
echo -e "${CYAN}--- Настройка секрета ---${NC}"
DEFAULT_SECRET=$(openssl rand -hex 16)
read -rp "$(echo -e "${YELLOW}Секрет прокси (Enter = сгенерировать новый): ${NC}")" SECRET
if [ -z "$SECRET" ]; then
    SECRET="$DEFAULT_SECRET"
    echo -e "${GREEN}Сгенерирован: ${SECRET}${NC}"
fi
echo ""

# ===== Ad-Tag =====
echo -e "${CYAN}--- Настройка рекламы канала ---${NC}"
echo -e "Чтобы получить ad_tag:"
echo -e "  1. Откройте @MTProxybot в Telegram"
echo -e "  2. /newproxy → укажите IP:PORT сервера"
echo -e "  3. Введите секрет: ${GREEN}${SECRET}${NC}"
echo -e "  4. Бот выдаст tag — вставьте его ниже"
echo -e "  5. Ссылку от бота НЕ используйте — она не работает!"
echo ""
read -rp "$(echo -e "${YELLOW}Ad-tag от @MTProxybot (Enter = пропустить): ${NC}")" AD_TAG
echo ""

# ===== Домен =====
echo -e "${CYAN}--- Настройка домена ---${NC}"
echo -e "Домен нужен чтобы при смене сервера клиенты не теряли доступ."
echo -e "Создайте A-запись домена → IP этого сервера."
echo ""
read -rp "$(echo -e "${YELLOW}Домен для ссылок (например mt.example.com, Enter = использовать IP): ${NC}")" DOMAIN
echo ""

# ===== Порт =====
read -rp "$(echo -e "${YELLOW}Порт прокси [8443]: ${NC}")" PORT
PORT=${PORT:-8443}

# Проверка что порт свободен
if ss -tlnp 2>/dev/null | grep -q ":${PORT} "; then
    echo -e "${RED}Порт ${PORT} уже занят!${NC}"
    ss -tlnp | grep ":${PORT} "
    echo ""
    read -rp "$(echo -e "${YELLOW}Другой порт: ${NC}")" PORT
fi
echo ""

# ===== Режимы =====
echo -e "${CYAN}--- Режимы подключения ---${NC}"
echo -e "  ${GREEN}DD (secure)${NC} — шифрование AES-256, работает везде"
echo -e "  ${GREEN}EE (tls)${NC}    — маскировка под HTTPS, сложнее заблокировать"
echo -e "  ${GREEN}Оба${NC}         — DD как основная, EE как запасная"
echo ""
echo -e "  1) Только DD (рекомендуется)"
echo -e "  2) Только EE"
echo -e "  3) Оба режима"
echo ""
read -rp "$(echo -e "${YELLOW}Выбор [1]: ${NC}")" MODE_CHOICE
MODE_CHOICE=${MODE_CHOICE:-1}

case "$MODE_CHOICE" in
    1) SECURE=true; TLS=false ;;
    2) SECURE=false; TLS=true ;;
    3) SECURE=true; TLS=true ;;
    *) SECURE=true; TLS=false ;;
esac
echo ""

# ===== Метрики =====
echo -e "${CYAN}--- Метрики (Prometheus) ---${NC}"
echo -e "Telemt отдает метрики для мониторинга через Grafana."
echo ""
read -rp "$(echo -e "${YELLOW}Включить метрики? [Y/n]: ${NC}")" METRICS_ENABLE
METRICS_ENABLE=${METRICS_ENABLE:-Y}

METRICS_PORT=9090
METRICS_WHITELIST='["0.0.0.0/0"]'
if [[ "$METRICS_ENABLE" =~ ^[Yy] ]]; then
    read -rp "$(echo -e "${YELLOW}Порт метрик [9090]: ${NC}")" METRICS_PORT
    METRICS_PORT=${METRICS_PORT:-9090}
    echo -e "Whitelist IP для метрик (кто может читать):"
    echo -e "  0.0.0.0/0 — все (для Grafana на другом сервере)"
    echo -e "  127.0.0.1 — только локально"
    read -rp "$(echo -e "${YELLOW}Whitelist [0.0.0.0/0]: ${NC}")" MW
    MW=${MW:-0.0.0.0/0}
    METRICS_WHITELIST="[\"${MW}\"]"
fi
echo ""

# ===== Канал промо =====
PROMO_CHANNEL=""
if [ -n "$AD_TAG" ]; then
    echo -e "${CYAN}--- Промо канал ---${NC}"
    echo -e "После установки:"
    echo -e "  1. В @MTProxybot нажмите /myproxies"
    echo -e "  2. Выберите сервер → Set promotion"
    echo -e "  3. Отправьте публичную ссылку на канал"
    echo -e "  4. Подождите ~1 час"
    echo ""
    read -rp "$(echo -e "${YELLOW}Ссылка на канал (например @mychannel, Enter = потом): ${NC}")" PROMO_CHANNEL
fi
echo ""

# ===== Определение IP =====
echo -e "${CYAN}Определяю IP сервера...${NC}"
SERVER_IP=$(curl -s -4 ifconfig.me 2>/dev/null || curl -s -4 icanhazip.com 2>/dev/null || echo "НЕ_ОПРЕДЕЛЕН")
echo -e "${GREEN}IP: ${SERVER_IP}${NC}"

if [ -z "$DOMAIN" ]; then
    SERVER="$SERVER_IP"
else
    SERVER="$DOMAIN"
fi
echo ""

# ===== Создание конфига =====
echo -e "${CYAN}Создаю конфигурацию...${NC}"
mkdir -p /opt/telemt/cache
chmod 777 /opt/telemt/cache

AD_TAG_LINE=""
USER_AD_TAG_LINE=""
if [ -n "$AD_TAG" ]; then
    AD_TAG_LINE="ad_tag = \"${AD_TAG}\""
    USER_AD_TAG_LINE="[access.user_ad_tags]
proxy = \"${AD_TAG}\""
fi

METRICS_SECTION=""
if [[ "$METRICS_ENABLE" =~ ^[Yy] ]]; then
    METRICS_SECTION="metrics_port = ${METRICS_PORT}
metrics_whitelist = ${METRICS_WHITELIST}"
fi

LINKS_SECTION=""
if [ -n "$DOMAIN" ]; then
    LINKS_SECTION="[general.links]
public_host = \"${DOMAIN}\""
fi

cat > /opt/telemt/config.toml << EOF
show_link = ["proxy"]

[general]
prefer_ipv6 = false
fast_mode = true
use_middle_proxy = true
${AD_TAG_LINE}

[general.modes]
classic = false
secure = ${SECURE}
tls = ${TLS}

${LINKS_SECTION}

[server]
port = ${PORT}
listen_addr_ipv4 = "0.0.0.0"
listen_addr_ipv6 = "::"
${METRICS_SECTION}

[api]
whitelist = ["0.0.0.0/0"]

[censorship]
mask = true

[access]
replay_check_len = 65536

[access.users]
proxy = "${SECRET}"

${USER_AD_TAG_LINE}

[[upstreams]]
type = "direct"
enabled = true
weight = 10
EOF

# Убираем пустые строки подряд
sed -i '/^$/N;/^\n$/d' /opt/telemt/config.toml 2>/dev/null || true

echo -e "${GREEN}Конфиг создан: /opt/telemt/config.toml${NC}"
echo ""

# ===== Docker =====
echo -e "${CYAN}Скачиваю telemt...${NC}"
docker pull ghcr.io/telemt/telemt:latest

echo -e "${CYAN}Запускаю контейнер...${NC}"
docker rm -f telemt 2>/dev/null || true
docker rm -f mtprotoproxy 2>/dev/null || true
docker rm -f mtproto-proxy 2>/dev/null || true

docker run -d \
    --name telemt \
    --restart=unless-stopped \
    --network=host \
    -v /opt/telemt/config.toml:/app/config.toml:ro \
    -v /opt/telemt/cache:/run/telemt/cache:rw \
    --ulimit nofile=65536:65536 \
    -e RUST_LOG=info \
    ghcr.io/telemt/telemt:latest

echo -e "${GREEN}Контейнер запущен${NC}"
echo ""

# ===== GeoIP Exporter =====
echo -e "${CYAN}--- GeoIP мониторинг ---${NC}"
echo -e "Определяет географию клиентов по IP для Grafana (карта + страны)."
echo ""
read -rp "$(echo -e "${YELLOW}Включить GeoIP мониторинг? [Y/n]: ${NC}")" GEO_ENABLE
GEO_ENABLE=${GEO_ENABLE:-Y}

if [[ "$GEO_ENABLE" =~ ^[Yy] ]]; then
    echo -e "${CYAN}Устанавливаю GeoIP Exporter...${NC}"
    mkdir -p /opt/geo-exporter

    cat > /opt/geo-exporter/exporter.py << 'GEOPY'
#!/usr/bin/env python3
import json, time, urllib.request, threading, os, sys
from http.server import HTTPServer, BaseHTTPRequestHandler
import geoip2.database

TELEMT_API = os.getenv("TELEMT_API", "http://127.0.0.1:9091")
LISTEN_PORT = int(os.getenv("LISTEN_PORT", "9095"))
POLL_INTERVAL = int(os.getenv("POLL_INTERVAL", "30"))
GEOIP_DB = os.getenv("GEOIP_DB", "/app/GeoLite2-City.mmdb")

current_metrics = ""
lock = threading.Lock()
reader = None

def download_db():
    if os.path.exists(GEOIP_DB):
        return True
    urls = ["https://github.com/P3TERX/GeoLite.mmdb/raw/download/GeoLite2-City.mmdb"]
    for url in urls:
        try:
            print(f"Downloading GeoLite2-City...", flush=True)
            resp = urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "geo/1.0"}), timeout=60)
            with open(GEOIP_DB, "wb") as f:
                while True:
                    chunk = resp.read(65536)
                    if not chunk: break
                    f.write(chunk)
            print(f"Downloaded: {os.path.getsize(GEOIP_DB)} bytes", flush=True)
            return True
        except Exception as e:
            print(f"Failed: {e}", flush=True)
    return False

def get_geo(ip):
    try:
        r = reader.city(ip)
        return {"country": r.country.name or "Unknown", "country_code": r.country.iso_code or "XX",
                "city": r.city.name or "Unknown", "lat": r.location.latitude or 0, "lon": r.location.longitude or 0}
    except: return None

def fetch_ips():
    try:
        resp = urllib.request.urlopen(f"{TELEMT_API}/v1/users", timeout=10)
        data = json.loads(resp.read().decode())
        if data.get("ok"):
            return [(u.get("username","?"), ip) for u in data.get("data",[]) for ip in u.get("active_unique_ips_list",[])]
    except Exception as e:
        print(f"API error: {e}", file=sys.stderr, flush=True)
    return []

def build_metrics():
    ips = fetch_ips()
    lines = ["# HELP telemt_geo_client Client location", "# TYPE telemt_geo_client gauge",
             "# HELP telemt_geo_country_clients Clients per country", "# TYPE telemt_geo_country_clients gauge",
             "# HELP telemt_geo_unique_ips Total unique IPs", "# TYPE telemt_geo_unique_ips gauge",
             "# HELP telemt_geo_resolved Resolved IPs", "# TYPE telemt_geo_resolved gauge"]
    countries, resolved = {}, 0
    for user, ip in ips:
        geo = get_geo(ip)
        if geo:
            c, ci, cc = geo["country"].replace('"','\\"'), geo["city"].replace('"','\\"'), geo["country_code"]
            lines.append(f'telemt_geo_client{{user="{user}",ip="{ip}",country="{c}",country_code="{cc}",city="{ci}",latitude="{geo["lat"]}",longitude="{geo["lon"]}"}} 1')
            countries[cc] = countries.get(cc, {"name": c, "count": 0}); countries[cc]["count"] += 1; resolved += 1
    for cc, info in sorted(countries.items()):
        lines.append(f'telemt_geo_country_clients{{country="{info["name"].replace(chr(34),"")}",country_code="{cc}"}} {info["count"]}')
    lines.append(f"telemt_geo_unique_ips {len(ips)}"); lines.append(f"telemt_geo_resolved {resolved}")
    return "\n".join(lines) + "\n"

def poll():
    global current_metrics
    while True:
        try:
            m = build_metrics()
            with lock: current_metrics = m
            print(f"Updated: {m.count('telemt_geo_client{')} clients", flush=True)
        except Exception as e:
            print(f"Poll error: {e}", file=sys.stderr, flush=True)
        time.sleep(POLL_INTERVAL)

class H(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/metrics":
            with lock: body = current_metrics.encode()
            self.send_response(200); self.send_header("Content-Type","text/plain"); self.end_headers(); self.wfile.write(body)
        else: self.send_response(404); self.end_headers()
    def log_message(self, *a): pass

if __name__ == "__main__":
    print(f"GeoIP Exporter :{LISTEN_PORT}", flush=True)
    if not download_db(): sys.exit(1)
    reader = geoip2.database.Reader(GEOIP_DB)
    print("GeoIP DB loaded", flush=True)
    threading.Thread(target=poll, daemon=True).start()
    HTTPServer(("0.0.0.0", LISTEN_PORT), H).serve_forever()
GEOPY

    cat > /opt/geo-exporter/Dockerfile << 'GEODF'
FROM python:3.12-slim
RUN pip install --no-cache-dir geoip2
WORKDIR /app
COPY exporter.py .
CMD ["python3", "-u", "exporter.py"]
GEODF

    cd /opt/geo-exporter
    docker build -t geo-exporter:latest . >/dev/null 2>&1
    docker rm -f geo-exporter 2>/dev/null || true
    docker run -d --name geo-exporter --restart=unless-stopped --network=host \
        -e TELEMT_API=http://127.0.0.1:9091 -e LISTEN_PORT=9095 -e POLL_INTERVAL=30 \
        geo-exporter:latest

    echo -e "${GREEN}GeoIP Exporter запущен на :9095${NC}"
    echo -e "${CYAN}Метрики: http://${SERVER_IP}:9095/metrics${NC}"
    echo ""
fi

# ===== Скрипт управления =====
mkdir -p /opt/mtg

# Генерация hex домена для EE
DOMAIN_HEX=$(echo -n "petrovich.ru" | xxd -p | tr -d '\n')

cat > /opt/mtg/mtproto.sh << SCRIPT
#!/bin/bash

CONTAINER=telemt
PORT=${PORT}
SECRET=${SECRET}
SERVER=${SERVER}
DOMAIN_HEX=${DOMAIN_HEX}

case "\$1" in
  start)
    docker start \$CONTAINER 2>/dev/null || echo "Container not found. Run install script first."
    echo "Started."
    \$0 link
    ;;
  stop)
    docker stop \$CONTAINER
    echo "Stopped."
    ;;
  restart)
    docker rm -f \$CONTAINER 2>/dev/null
    docker run -d --name \$CONTAINER --restart=unless-stopped --network=host \\
      -v /opt/telemt/config.toml:/app/config.toml:ro \\
      -v /opt/telemt/cache:/run/telemt/cache:rw \\
      --ulimit nofile=65536:65536 -e RUST_LOG=info \\
      ghcr.io/telemt/telemt:latest
    echo "Restarted."
    \$0 link
    ;;
  status)
    docker ps --filter name=\$CONTAINER --format 'table {{.Names}}\t{{.Status}}'
    ;;
  logs)
    docker logs --tail \${2:-50} \$CONTAINER 2>&1
    ;;
  link)
    echo "DD:  https://t.me/proxy?server=\$SERVER&port=\$PORT&secret=dd\$SECRET"
    echo "EE:  https://t.me/proxy?server=\$SERVER&port=\$PORT&secret=ee\${SECRET}\${DOMAIN_HEX}"
    ;;
  api)
    curl -s "http://127.0.0.1:9091/v1/\${2:-health}" 2>/dev/null | python3 -m json.tool 2>/dev/null || echo "API not available"
    ;;
  users)
    curl -s "http://127.0.0.1:9091/v1/users" 2>/dev/null | python3 -m json.tool 2>/dev/null || echo "API not available"
    ;;
  stats)
    curl -s "http://127.0.0.1:9091/v1/stats/summary" 2>/dev/null | python3 -m json.tool 2>/dev/null || echo "API not available"
    ;;
  config)
    cat /opt/telemt/config.toml
    ;;
  *)
    echo "Usage: mtproto {start|stop|restart|status|logs [N]|link|api [endpoint]|users|stats|config}"
    ;;
esac
SCRIPT

chmod +x /opt/mtg/mtproto.sh
ln -sf /opt/mtg/mtproto.sh /usr/local/bin/mtproto

# ===== Проверка =====
echo -e "${CYAN}Ожидание запуска...${NC}"
sleep 7

echo ""
echo -e "${CYAN}╔══════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║              Результат установки             ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════╝${NC}"
echo ""

# Логи
MODES=$(docker logs telemt 2>&1 | grep "Modes:" | tail -1)
echo -e "${GREEN}${MODES}${NC}"
echo ""

# Статус
echo -e "${CYAN}Статус:${NC}"
docker ps --filter name=telemt --format 'table {{.Names}}\t{{.Status}}'
echo ""

# Ссылки
echo -e "${CYAN}Ссылки для подключения:${NC}"
if [ "$SECURE" = "true" ]; then
    echo -e "${GREEN}DD:  https://t.me/proxy?server=${SERVER}&port=${PORT}&secret=dd${SECRET}${NC}"
fi
if [ "$TLS" = "true" ]; then
    echo -e "${GREEN}EE:  https://t.me/proxy?server=${SERVER}&port=${PORT}&secret=ee${SECRET}${DOMAIN_HEX}${NC}"
fi
echo ""

# Секрет для бота
echo -e "${CYAN}Секрет для @MTProxybot:${NC} ${GREEN}${SECRET}${NC}"
if [ -n "$AD_TAG" ]; then
    echo -e "${CYAN}Ad-tag:${NC} ${GREEN}${AD_TAG}${NC}"
fi
echo ""

# API
echo -e "${CYAN}API:${NC} http://127.0.0.1:9091/v1/"
if [[ "$METRICS_ENABLE" =~ ^[Yy] ]]; then
    echo -e "${CYAN}Метрики:${NC} http://${SERVER_IP}:${METRICS_PORT}/metrics"
fi
echo ""

# Домен
if [ -n "$DOMAIN" ]; then
    echo -e "${YELLOW}Убедись что A-запись ${DOMAIN} → ${SERVER_IP}${NC}"
fi
echo ""

# Команды
echo -e "${CYAN}Команды управления:${NC}"
echo -e "  mtproto start     — запустить"
echo -e "  mtproto stop      — остановить"
echo -e "  mtproto restart   — перезапустить"
echo -e "  mtproto status    — статус"
echo -e "  mtproto logs      — логи (mtproto logs 200)"
echo -e "  mtproto link      — ссылки"
echo -e "  mtproto users     — статистика пользователей"
echo -e "  mtproto stats     — общая статистика"
echo -e "  mtproto api health — API health check"
echo -e "  mtproto config    — показать конфиг"
echo ""

# Промо
if [ -n "$AD_TAG" ]; then
    echo -e "${YELLOW}Для промо канала:${NC}"
    echo -e "  1. @MTProxybot → /myproxies → выбери сервер"
    echo -e "  2. Set promotion → ссылка на публичный канал"
    echo -e "  3. Подожди ~1 час"
    echo -e "  4. Спонсорский канал НЕ виден если ты на него подписан"
    echo ""
fi

echo -e "${GREEN}Готово!${NC}"
