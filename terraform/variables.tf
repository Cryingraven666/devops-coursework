variable "cloud_id" {
  type    = string
  default = "b1gge26jqhkfsc1huikt"
}
variable "folder_id" {
  type    = string
  default = "b1gkr6hfnh8vmisbfcqd"
}
variable "zone_a" {
  type    = string
  default = "ru-central1-a"
}

variable "zone_b" {
  type    = string
  default = "ru-central1-b"
}

variable "zone_d" {
  type    = string
  default = "ru-central1-d"
}

variable "public_subnet_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "private_subnet_a_cidr" {
  type    = string
  default = "10.0.2.0/24"
}

variable "private_subnet_b_cidr" {
  type    = string
  default = "10.0.3.0/24"
}

variable "my_ip" {
  type        = string
  description = "Публичный IP для доступа по SSH на bastion, в формате X.X.X.X/32"
}