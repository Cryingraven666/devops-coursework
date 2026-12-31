# --- VPC ---
resource "yandex_vpc_network" "net" {
  name = "coursework-net"
}

# --- Публичная подсеть (bastion, ALB, Grafana, Kibana) ---
resource "yandex_vpc_subnet" "public_a" {
  name           = "public-a"
  zone           = var.zone_a
  network_id     = yandex_vpc_network.net.id
  v4_cidr_blocks = [var.public_subnet_cidr]
}

# --- Приватные подсети ---
resource "yandex_vpc_subnet" "private_a" {
  name           = "private-a"
  zone           = var.zone_a
  network_id     = yandex_vpc_network.net.id
  v4_cidr_blocks = [var.private_subnet_a_cidr]
  route_table_id = yandex_vpc_route_table.nat_rt.id
}

# Оставлена, чтобы Terraform не удалял уже созданную подсеть.
# Зона ru-central1-b сейчас недоступна, поэтому не используется для ВМ.
resource "yandex_vpc_subnet" "private_b" {
  name           = "private-b"
  zone           = var.zone_b
  network_id     = yandex_vpc_network.net.id
  v4_cidr_blocks = [var.private_subnet_b_cidr]
  route_table_id = yandex_vpc_route_table.nat_rt.id
}

# Новая приватная подсеть в зоне ru-central1-d — для web[1]
resource "yandex_vpc_subnet" "private_d" {
  name           = "private-d"
  zone           = "ru-central1-d"
  network_id     = yandex_vpc_network.net.id
  v4_cidr_blocks = ["10.0.4.0/24"]
  route_table_id = yandex_vpc_route_table.nat_rt.id
}

# --- NAT-шлюз и таблица маршрутизации для приватных подсетей ---
resource "yandex_vpc_gateway" "nat_gw" {
  name = "nat-gateway"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "nat_rt" {
  name       = "nat-route-table"
  network_id = yandex_vpc_network.net.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat_gw.id
  }
}

# --- SG для bastion: SSH только с твоего IP ---
resource "yandex_vpc_security_group" "sg_bastion" {
  name       = "sg-bastion"
  network_id = yandex_vpc_network.net.id

  ingress {
    description    = "SSH from my IP"
    protocol       = "TCP"
    port           = 22
    v4_cidr_blocks = [var.my_ip]
  }

  egress {
    description    = "Allow all outgoing"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- SG для внутреннего SSH: только из SG bastion ---
resource "yandex_vpc_security_group" "sg_internal_ssh" {
  name       = "sg-internal-ssh"
  network_id = yandex_vpc_network.net.id

  ingress {
    description       = "SSH from bastion SG"
    protocol          = "TCP"
    port              = 22
    security_group_id = yandex_vpc_security_group.sg_bastion.id
  }

  egress {
    description    = "Allow all outgoing"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- SG для web-ВМ: HTTP только от ALB ---
resource "yandex_vpc_security_group" "sg_web" {
  name       = "sg-web"
  network_id = yandex_vpc_network.net.id

  ingress {
    description       = "HTTP from ALB"
    protocol          = "TCP"
    port              = 80
    security_group_id = yandex_vpc_security_group.sg_alb.id
  }

  ingress {
    description       = "Node Exporter from Prometheus"
    protocol          = "TCP"
    port              = 9100
    security_group_id = yandex_vpc_security_group.sg_prometheus.id
  }

ingress {
    description       = "Nginx Log Exporter from Prometheus"
    protocol          = "TCP"
    port              = 4040
    security_group_id = yandex_vpc_security_group.sg_prometheus.id
  }

  egress {
    description    = "Allow all outgoing"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- SG для ALB: HTTP из интернета ---
resource "yandex_vpc_security_group" "sg_alb" {
  name       = "sg-alb"
  network_id = yandex_vpc_network.net.id

  ingress {
    description    = "HTTP from internet"
    protocol       = "TCP"
    port           = 80
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description    = "Allow all outgoing"
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

# --- SG-заготовки для будущих сервисов ---
resource "yandex_vpc_security_group" "sg_prometheus" {
  name       = "sg-prometheus"
  network_id = yandex_vpc_network.net.id

  ingress {
    description       = "Prometheus UI from Grafana"
    protocol          = "TCP"
    port              = 9090
    security_group_id = yandex_vpc_security_group.sg_grafana.id
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

resource "yandex_vpc_security_group" "sg_grafana" {
  name       = "sg-grafana"
  network_id = yandex_vpc_network.net.id

  ingress {
    description    = "Grafana UI from internet"
    protocol       = "TCP"
    port           = 3000
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

resource "yandex_vpc_security_group" "sg_elastic" {
  name       = "sg-elastic"
  network_id = yandex_vpc_network.net.id

  ingress {
    description       = "Elasticsearch HTTP from Kibana"
    protocol          = "TCP"
    port              = 9200
    security_group_id = yandex_vpc_security_group.sg_kibana.id
  }

  ingress {
    description       = "Elasticsearch HTTP from Filebeat on web"
    protocol          = "TCP"
    port              = 9200
    security_group_id = yandex_vpc_security_group.sg_web.id
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}

resource "yandex_vpc_security_group" "sg_kibana" {
  name       = "sg-kibana"
  network_id = yandex_vpc_network.net.id

  ingress {
    description    = "Kibana UI from internet"
    protocol       = "TCP"
    port           = 5601
    v4_cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    protocol       = "ANY"
    v4_cidr_blocks = ["0.0.0.0/0"]
    from_port      = 0
    to_port        = 65535
  }
}