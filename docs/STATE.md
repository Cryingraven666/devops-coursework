# Состояние на 26.12.2026

## Закрыто
- Этап 0: подготовка
- Этап 1: VPC, NAT, bastion, SG, ProxyJump
- Этап 2: web-ВМ (ru-central1-a, ru-central1-d), ALB L7, nginx via Ansible
- Этап 3 (частично):
  - Prometheus установлен на prometheus (10.0.2.9), targets UP (node_exporter × 2, nginxlog × 2)
  - Node Exporter и Nginx Log Exporter работают на web1/web2
  - Grafana установлена в Docker на grafana (приватный 10.0.1.10, публичный 84.252.130.146)

## Не закрыто
- Этап 3: datasource в Grafana, дашборд 13978/13977, панели nginx-метрик, thresholds
- Этап 4: Elasticsearch, Kibana, Filebeat
- Этап 5: snapshot-политика
- Этап 6: README, скриншоты

## Важные детали
- ru-central1-b недоступна → web2 в ru-central1-d, подсеть private_d
- cloud-init: первая строка `#cloud-config` обязательна
- NAT route: `gateway_id`, не `next_hop_address`
- ALB listener: `address { external_ipv4_address {} }`, `ports = [80]`, `http { handler { http_router_id } }`
- nginx на Ubuntu 22.04: `/var/www/html`, удалить `index.nginx-debian.html`
- Grafana: приватный IP для SSH через ProxyJump, публичный — для браузера (hairpin NAT)
- Nginx Log Exporter: флаг `-config-file` (через дефис), не `-config.file`
- `inventory.ini` использует `hostvars` для шаблона prometheus.yml
- После destroy+apply: обновить IP в ~/.ssh/config и inventory, прогнать nginx → exporters → prometheus → grafana
