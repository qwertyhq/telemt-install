# Telemt MTProto Proxy — Interactive Installer

Интерактивный скрипт установки [Telemt](https://github.com/telemt/telemt) MTProto Proxy для Telegram на Linux-сервере.

## Установка

```bash
bash <(curl -sSL https://raw.githubusercontent.com/qwertyhq/telemt-install/main/install.sh)
```

## Что делает

- Устанавливает Docker если нет
- Генерирует секрет или использует существующий
- Настраивает ad-tag для промо канала через @MTProxybot
- Поддержка домена — при смене сервера клиенты ничего не замечают
- Выбор режима: DD (secure) / EE (tls) / оба
- Prometheus метрики для мониторинга
- GeoIP мониторинг — география клиентов на карте Grafana
- Команда `mtproto` для управления

## Что спрашивает

| Параметр | Описание | По умолчанию |
|----------|----------|-------------|
| Секрет | 32-hex ключ для подключения | Генерируется |
| Ad-tag | Тег от @MTProxybot для промо канала | Пропустить |
| Домен | A-запись на IP сервера | IP сервера |
| Порт | Порт прокси | 8443 |
| Режим | DD / EE / оба | Только DD |
| Метрики | Prometheus endpoint | Включены |
| GeoIP | География клиентов | Включён |

## Управление

```bash
mtproto start       # запустить
mtproto stop        # остановить
mtproto restart     # перезапустить
mtproto status      # статус
mtproto logs        # логи (mtproto logs 200)
mtproto link        # ссылки для подключения
mtproto users       # статистика пользователей
mtproto stats       # общая статистика
mtproto api health  # API health check
mtproto config      # показать конфиг
```

## Миграция на другой сервер

1. Запусти скрипт на новом сервере с тем же секретом
2. Смени A-запись домена на новый IP
3. Клиенты переключатся автоматически

## Мониторинг

- **Prometheus метрики:** `http://IP:9090/metrics`
- **GeoIP метрики:** `http://IP:9095/metrics`
- **Telemt API:** `http://127.0.0.1:9091/v1/`

Для Grafana добавь оба endpoint как targets в Prometheus.

## Требования

- Linux (Debian / Ubuntu / CentOS)
- Root-доступ
- 2+ GB RAM (рекомендуется 8+ GB при >5000 подключений)

## Дополнительно

- [GeoBlock](https://github.com/qwertyhq/geoblock) — блокировка стран по IP
- [Telemt](https://github.com/telemt/telemt) — MTProto proxy

## License

MIT
