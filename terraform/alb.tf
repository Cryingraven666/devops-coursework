# --- Target Group: две веб-ВМ в разных зонах ---
resource "yandex_alb_target_group" "web_tg" {
  name = "web-target-group"

  target {
    subnet_id  = yandex_vpc_subnet.private_a.id
    ip_address = yandex_compute_instance.web[0].network_interface[0].ip_address
  }

  target {
    subnet_id  = yandex_vpc_subnet.private_d.id
    ip_address = yandex_compute_instance.web[1].network_interface[0].ip_address
  }
}

# --- Backend Group: HTTP-бэкенд с healthcheck на "/" ---
resource "yandex_alb_backend_group" "web_bg" {
  name = "web-backend-group"

  http_backend {
    name             = "web-http-backend"
    weight           = 1
    port             = 80
    target_group_ids = [yandex_alb_target_group.web_tg.id]

    healthcheck {
      timeout  = "2s"
      interval = "5s"
      http_healthcheck {
        path = "/"
      }
    }
  }
}

# --- HTTP Router ---
resource "yandex_alb_http_router" "web_router" {
  name = "web-http-router"
}

# --- Virtual Host: маршрут "/" на backend group ---
resource "yandex_alb_virtual_host" "web_vh" {
  name           = "web-virtual-host"
  http_router_id = yandex_alb_http_router.web_router.id

  route {
    name = "root-route"
    http_route {
      http_route_action {
        backend_group_id = yandex_alb_backend_group.web_bg.id
      }
    }
  }
}

# --- Application Load Balancer (L7) ---
resource "yandex_alb_load_balancer" "web_alb" {
  name               = "web-alb"
  network_id         = yandex_vpc_network.net.id
  security_group_ids = [yandex_vpc_security_group.sg_alb.id]
  description        = "Application Load Balancer for web servers"

  allocation_policy {
    location {
      zone_id   = var.zone_a
      subnet_id = yandex_vpc_subnet.public_a.id
    }
  }

  listener {
    name = "http-listener"

    endpoint {
      address {
        external_ipv4_address {
        }
      }
      ports = [80]
    }

    http {
      handler {
        http_router_id = yandex_alb_http_router.web_router.id
      }
    }
  }
}

# --- Вывод публичного IP балансировщика ---
output "alb_public_ip" {
  value = yandex_alb_load_balancer.web_alb.listener[0].endpoint[0].address[0].external_ipv4_address[0].address
}