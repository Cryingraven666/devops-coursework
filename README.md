markdown
# Курсовая работа: «DevOps-инженер с нуля»

Отказоустойчивая инфраструктура для сайта в Yandex Cloud с мониторингом (Prometheus + Grafana), сбором логов (ELK + Filebeat) и резервным копированием (snapshot-политика).

## Архитектура
ИНТЕРНЕТ
│
┌────────────────────┼─────────────────────┐
│ SSH 22 │ HTTP 80 │
│ (my_ip) │ (0.0.0.0/0) │
▼ ▼ │
┌─────────┐ ┌─────────────┐ │
│ Bastion │ │ ALB web-alb│ │
└────┬────┘ └──────┬──────┘ │
│ SSH 22 │ HTTP 80 │
│ из sg-bastion │ из sg-alb │
▼ ▼ │
┌─────────────────────────────────────┐ │
│ Target Group web-target-group │ │
│ ├─ web-1 (private-a, зона A) │ │
│ └─ web-2 (private-d, зона D) │ │
└─────────────────────────────────────┘ │
│ healthcheck /:80 │
▼ │
┌─────────────────────────────────────┐ │
│ Backend Group → HTTP Router → │ │
│ Virtual Host (route "/") │ │
└─────────────────────────────────────┘ │
│
┌─────────────────────────────────────┐ │
│ NAT Gateway + Route Table │◄────────┘
│ private_a, private_d → 0.0.0.0/0 │
└─────────────────────────────────────┘

Мониторинг:
web-1, web-2 ──(9100, 4040)──► Prometheus ◄── Grafana (3000, публичный IP)

Логи:
web-1, web-2 ──(Filebeat, 9200)──► Elasticsearch ◄── Kibana (5601, публичный IP)

Резервное копирование:
Snapshot Schedule (daily 00:00 UTC, retention 168h) → диски всех 7 ВМ

text

### Виртуальные машины

| ВМ | Роль | Зона | Подсеть | NAT | SG |
|---|---|---|---|---|---|
| bastion | Точка входа SSH | ru-central1-a | public-a | да | sg-bastion |
| web-1 | Веб-сервер (nginx) | ru-central1-a | private-a | нет | sg-internal-ssh, sg-web |
| web-2 | Веб-сервер (nginx) | ru-central1-d | private-d | нет | sg-internal-ssh, sg-web |
| prometheus | Сбор метрик | ru-central1-a | private-a | нет | sg-internal-ssh, sg-prometheus |
| grafana | Визуализация | ru-central1-a | public-a | да | sg-internal-ssh, sg-grafana |
| elasticsearch | Хранение логов | ru-central1-a | private-a | нет | sg-internal-ssh, sg-elastic |
| kibana | Веб-интерфейс логов | ru-central1-a | public-a | да | sg-internal-ssh, sg-kibana |

> Зона `ru-central1-b` недоступна (инцидент) — `web-2` размещён в `ru-central1-d`, подсеть `private-d` (10.0.4.0/24).

### Security Groups

| SG | Ingress | Кому назначен |
|---|---|---|
| sg-bastion | TCP 22 из my_ip/32 | bastion |
| sg-internal-ssh | TCP 22 из sg-bastion | все ВМ кроме bastion |
| sg-alb | TCP 80 с 0.0.0.0/0 | ALB |
| sg-web | TCP 80 из sg-alb; TCP 9100, 4040 из sg-prometheus | web-1, web-2 |
| sg-prometheus | TCP 9090 из sg-grafana | prometheus |
| sg-grafana | TCP 3000 с 0.0.0.0/0 | grafana |
| sg-elastic | TCP 9200 из sg-kibana, sg-web | elasticsearch |
| sg-kibana | TCP 5601 с 0.0.0.0/0 | kibana |

Все SG имеют egress `ANY` на `0.0.0.0/0`.

## Развёртывание

### Предварительные требования

- Yandex Cloud: аккаунт с биллингом, сервисный аккаунт с ролью `editor`, ключ `~/.authorized_key.json`
- Локально: Terraform >= 1.0, Ansible 2.10.8, `yc` CLI, `jq`, `curl`, `git`
- SSH-ключ `~/.ssh/id_ed25519` (публичная часть используется в `cloud-init`)

### 1. Terraform: инфраструктура

```bash
cd terraform
terraform init
terraform apply
Запиши terraform output: bastion_public_ip, alb_public_ip, web_private_ips, prometheus_private_ip, grafana_public_ip, elasticsearch_private_ip, kibana_public_ip. Приватный IP Grafana и Kibana:

bash
yc compute instance get grafana --format json | jq '.network_interfaces[0].primary_v4_address.address'
yc compute instance get kibana --format json | jq '.network_interfaces[0].primary_v4_address.address'
2. SSH-доступ через bastion
В ~/.ssh/config:

text
Host bastion
  HostName <bastion_public_ip>
  User user
  IdentityFile ~/.ssh/id_ed25519
  ForwardAgent yes

Host web1
  HostName <web1_private_ip>
  User user
  ProxyJump bastion
  IdentityFile ~/.ssh/id_ed25519

# аналогично web2, prometheus, grafana (приватный IP!), elasticsearch, kibana (приватный IP!)
bash
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_ed25519
3. Ansible: настройка сервисов
Обнови ansible/inventory.ini (IP из terraform output + приватные IP Grafana/Kibana), затем:

bash
cd ansible
ansible all -m ping          # 7 хостов pong
ansible-playbook playbooks/nginx.yml
ansible-playbook playbooks/exporters.yml
ansible-playbook playbooks/prometheus.yml
ansible-playbook playbooks/grafana.yml
ansible-playbook playbooks/elasticsearch.yml
ansible-playbook playbooks/kibana.yml
ansible-playbook playbooks/filebeat.yml
Порядок важен: nginx → exporters → prometheus → grafana → elasticsearch → kibana → filebeat.

4. Grafana: datasource и дашборды
http://<grafana_public_ip>:3000 (admin/admin)

Configuration → Data sources → Prometheus → URL http://<prometheus_private_ip>:9090 → Save & test

Dashboards → Import → ID 11074 (Node Exporter Full) → datasource Prometheus → Import

Создать дашборд Coursework nginx metrics с панелями:

sum(rate(nginx_http_response_count_total[5m])) — Nginx requests/sec

sum(rate(nginx_http_response_size_bytes[5m])) — Nginx bytes/sec

Тип визуализации Time series, thresholds: 100/500 (requests), 1e6/1e7 (bytes)

Thresholds на дашборде 11074: CPU/RAM/Disk — 70 (жёлтый), 90 (красный)

5. Kibana: Data View
http://<kibana_public_ip>:5601

Stack Management → Data Views → Create data view → nginx-* → time field @timestamp → Save

Проверка
Сайт через ALB
bash
curl -s http://<alb_public_ip> | grep -o 'OK from [^<]*'
# Должно чередоваться: OK from web1 / OK from web2
for i in 1 2 3 4; do curl -s http://<alb_public_ip> | grep -o 'OK from [^<]*'; done
Prometheus
bash
ssh prometheus 'curl -s localhost:9090/-/ready'
ssh prometheus 'curl -s localhost:9090/api/v1/targets' | jq '.data.activeTargets[] | {job: .labels.job, instance: .labels.instance, health: .health}'
# 4 таргета up: node_exporter × 2, nginxlog × 2
Grafana
http://<grafana_public_ip>:3000 — доступен, datasource «Data source is working»

Дашборд 11074 показывает CPU/RAM/Disk/Network для web1/web2

Дашборд Coursework nginx metrics показывает requests/sec и bytes/sec с thresholds

Kibana
http://<kibana_public_ip>:5601 — Discover → Data View nginx-* → видны логи nginx-access и nginx-error

Поля: log_type, message, host.name (web-1 / web-2), @timestamp

Snapshot-политика
bash
yc compute snapshot-schedule get daily-snapshots-all-vms --format json | jq '{name, status, expression: .schedule_policy.expression, retention: .retention_period}'
# status ACTIVE, expression "0 0 * * *", retention 604800s (168h)
Компромиссы и решения
xpack.security.enabled=false для Elasticsearch. ES находится в приватной подсети, SG sg-elastic разрешает 9200 только из sg-kibana и sg-web. Аутентификация отключена для упрощения настройки. В продакшене — включить security и использовать сертификаты.

SSH только через bastion. sg-bastion разрешает SSH с my_ip/32 (для гибкости при динамическом IP можно было бы использовать 0.0.0.0/0, но это менее безопасно). Остальные SG разрешают SSH из sg-bastion через security_group_id, а не CIDR.

Grafana и Kibana открыты на 0.0.0.0/0 (порты 3000 и 5601). Для курсовой допустимо; в продакшене — ограничить по IP или закрыть за bastion.

Grafana в Docker, не нативно. Проще в управлении, данные в named volume grafana-storage. При terraform destroy дашборды теряются — JSON-экспорт в grafana/dashboards/.

Elasticsearch и Kibana в Docker Compose. Образы docker.elastic.co/elasticsearch/elasticsearch:8.14.3 и kibana:8.14.3. RAM 8 ГБ на ES (heap 2 ГБ), 4 ГБ на Kibana.

Filebeat ставится из репозитория Elastic через зеркало Яндекса с [trusted=yes] — artifacts.elastic.co возвращает 403 из РФ, GPG-ключ не проверяется. Для учебной среды допустимо.

Nginx Log Exporter — флаг -config-file (через дефис, не точку). Метрики nginx_http_response_count_total и nginx_http_response_size_bytes (counter, без _sum).

Community.docker 2.7.0 установлена вручную (копирование в ~/.ansible/collections/ansible_collections/community/docker) — Galaxy был недоступен, а версия 5.x несовместима с Ansible 2.10.8.

Зона ru-central1-b недоступна — web-2 в ru-central1-d, подсеть private-d (10.0.4.0/24).

NAT-шлюз shared_egress_gateway через gateway_id в static_route (не next_hop_address).

ALB listener: address { external_ipv4_address {} }, ports = [80], http { handler { http_router_id } } — синтаксис провайдера 0.224.0.

Структура репозитория
text
.
├── README.md
├── .gitignore
├── terraform/
│   ├── providers.tf
│   ├── variables.tf
│   ├── network.tf
│   ├── bastion.tf
│   ├── web.tf
│   ├── alb.tf
│   ├── monitoring.tf
│   ├── logging.tf
│   ├── backup.tf
│   ├── cloud-init.yml
│   ├── cloud-init-web.yml
│   └── terraform.tfvars
├── ansible/
│   ├── ansible.cfg
│   ├── inventory.ini
│   └── playbooks/
│       ├── nginx.yml
│       ├── exporters.yml
│       ├── prometheus.yml
│       ├── grafana.yml
│       ├── elasticsearch.yml
│       ├── kibana.yml
│       ├── filebeat.yml
│       └── templates/
│           ├── prometheus.yml.j2
│           ├── filebeat.yml.j2
│           ├── elastic-repo.list.j2
│           ├── docker-compose-es.yml.j2
│           └── docker-compose-kibana.yml.j2
├── grafana/
│   └── dashboards/
│       ├── node-exporter-full-11074.json
│       └── nginx-metrics.json
└── docs/
    ├── STATE.md
