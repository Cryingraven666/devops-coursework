resource "yandex_compute_instance" "web" {
  count = 2

  name        = "web-${count.index + 1}"
  hostname    = "web-${count.index + 1}"
  platform_id = "standard-v3"

  # web[0] — зона A, web[1] — зона D (ru-central1-b недоступна)
  zone = count.index == 0 ? var.zone_a : "ru-central1-d"

  resources {
    cores         = 2
    memory        = 2
    core_fraction = 20
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.image_id
      type     = "network-hdd"
      size     = 10
    }
  }

  metadata = {
    user-data          = file("${path.module}/cloud-init-web.yml")
    serial-port-enable = 1
  }

  scheduling_policy {
    preemptible = true
  }

  network_interface {
    subnet_id = count.index == 0 ? yandex_vpc_subnet.private_a.id : yandex_vpc_subnet.private_d.id
    nat       = false
    security_group_ids = [
      yandex_vpc_security_group.sg_internal_ssh.id,
      yandex_vpc_security_group.sg_web.id
    ]
  }
}

output "web_private_ips" {
  value = yandex_compute_instance.web[*].network_interface[0].ip_address
}