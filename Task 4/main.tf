terraform {
  required_version = ">= 1.5.0"
  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "~> 0.105.0"
    }
  }
}

provider "yandex" {
  cloud_id  = var.cloud_id
  folder_id = var.folder_id
  zone      = var.zone
}

data "yandex_compute_image" "ubuntu" {
  family = "ubuntu-2204-lts"
}

# 1. Сеть и маршрутизация (VPC, NAT, Subnets)
resource "yandex_vpc_network" "future_vpc" {
  name = "future20-${var.environment}-vpc"
}

resource "yandex_vpc_gateway" "nat_gateway" {
  name = "future20-${var.environment}-nat-gw"
  shared_egress_gateway {}
}

resource "yandex_vpc_route_table" "private_rt" {
  name       = "future20-${var.environment}-private-rt"
  network_id = yandex_vpc_network.future_vpc.id

  static_route {
    destination_prefix = "0.0.0.0/0"
    gateway_id         = yandex_vpc_gateway.nat_gateway.id
  }
}

resource "yandex_vpc_subnet" "public_subnet" {
  name           = "public-subnet"
  zone           = var.zone
  network_id     = yandex_vpc_network.future_vpc.id
  v4_cidr_blocks = ["10.10.1.0/24"]
}

resource "yandex_vpc_subnet" "private_data_subnet" {
  name           = "private-data-subnet"
  zone           = var.zone
  network_id     = yandex_vpc_network.future_vpc.id
  v4_cidr_blocks = ["10.10.2.0/24"]
  route_table_id = yandex_vpc_route_table.private_rt.id
}

# 2. Группы безопасности (Security Groups)
resource "yandex_vpc_security_group" "data_platform_sg" {
  name        = "data-platform-sg"
  description = "Правила безопасности для Dremio, Airflow и Nessie"
  network_id  = yandex_vpc_network.future_vpc.id

  ingress {
    protocol       = "TCP"
    description    = "SSH доступ только из внутренней сети (Bastion)"
    v4_cidr_blocks = ["10.10.1.0/24"]
    port           = 22
  }

  ingress {
    protocol       = "TCP"
    description    = "Dremio Web UI & Arrow Flight"
    v4_cidr_blocks = ["10.10.0.0/16"]
    from_port      = 9047
    to_port        = 32010
  }

  ingress {
    protocol       = "TCP"
    description    = "Airflow UI & Nessie REST API"
    v4_cidr_blocks = ["10.10.0.0/16"]
    from_port      = 8080
    to_port        = 19120
  }

  egress {
    protocol       = "ANY"
    description    = "Разрешён весь исходящий трафик через NAT"
    v4_cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. Объектное хранилище S3 для Data Lakehouse (Apache Iceberg)
resource "yandex_iam_service_account" "lakehouse_sa" {
  name        = "lakehouse-sa-${var.environment}"
  description = "Сервисный аккаунт для доступа Airflow и Dremio к S3"
}

resource "yandex_resourcemanager_folder_iam_member" "sa_editor" {
  folder_id = var.folder_id
  role      = "storage.admin"
  member    = "serviceAccount:${yandex_iam_service_account.lakehouse_sa.id}"
}

resource "yandex_iam_service_account_static_access_key" "sa_static_key" {
  service_account_id = yandex_iam_service_account.lakehouse_sa.id
  description        = "Ключ доступа к бакету Data Lakehouse"
}

resource "yandex_storage_bucket" "lakehouse_bucket" {
  bucket     = "future20-lakehouse-${var.environment}-data-01"
  access_key = yandex_iam_service_account_static_access_key.sa_static_key.access_key
  secret_key = yandex_iam_service_account_static_access_key.sa_static_key.secret_key
  acl        = "private"

  versioning {
    enabled = true
  }

  depends_on = [
    yandex_resourcemanager_folder_iam_member.sa_editor
  ]
}

# 4. Виртуальные машины (адаптировано под квоты ru-central1-a)
resource "yandex_compute_instance" "bastion" {
  name        = "bastion-host"
  platform_id = "standard-v3"

  resources {
    cores  = 2
    memory = 2
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 15
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id = yandex_vpc_subnet.public_subnet.id
    nat       = true
  }

  metadata = {
    ssh-keys = "ubuntu:${file(var.ssh_public_key_path)}"
  }
}

resource "yandex_compute_instance" "dremio_node" {
  name        = "dremio-engine-01"
  platform_id = "standard-v3"

  resources {
    cores  = 2
    memory = 8
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 20
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private_data_subnet.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.data_platform_sg.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${file(var.ssh_public_key_path)}"
  }
}

resource "yandex_compute_instance" "airflow_nessie_node" {
  name        = "airflow-nessie-01"
  platform_id = "standard-v3"

  resources {
    cores  = 2
    memory = 4
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 30
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private_data_subnet.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.data_platform_sg.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${file(var.ssh_public_key_path)}"
  }
}

resource "yandex_compute_instance" "kafka_node" {
  name        = "kafka-broker-01"
  platform_id = "standard-v3"

  resources {
    cores  = 2
    memory = 4
  }

  boot_disk {
    initialize_params {
      image_id = data.yandex_compute_image.ubuntu.id
      size     = 30
      type     = "network-hdd"
    }
  }

  network_interface {
    subnet_id          = yandex_vpc_subnet.private_data_subnet.id
    nat                = false
    security_group_ids = [yandex_vpc_security_group.data_platform_sg.id]
  }

  metadata = {
    ssh-keys = "ubuntu:${file(var.ssh_public_key_path)}"
  }
}