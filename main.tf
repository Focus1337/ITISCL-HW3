terraform {
  required_version = ">= 1.5.0"

  required_providers {
    yandex = {
      source  = "yandex-cloud/yandex"
      version = "0.250.0"
    }
  }

  backend "local" {}
}

# Authentication: YC_TOKEN, YC_CLOUD_ID, YC_FOLDER_ID from the current CLI profile.
provider "yandex" {
  zone = local.zone
}

variable "folder_name" {
  type        = string
  description = "Name of the assigned Yandex Cloud folder, also the resource prefix."
  default     = "ipiris13"

  validation {
    condition     = can(regex("^ipiris[0-9]+$", var.folder_name))
    error_message = "Use the assigned ipirisNN educational folder name."
  }
}

# The provider looks up this name inside YC_CLOUD_ID. All managed objects
# explicitly use the resolved folder, never an unrelated default folder.
data "yandex_resourcemanager_folder" "course" {
  name = var.folder_name
}

locals {
  zone        = "ru-central1-d"
  vm_name     = "${var.folder_name}-docker-engine"
  subnet_cidr = "192.168.10.0/24"

  # container-optimized-image-v20261214 from the public standard-images folder.
  # Pin the image so a family update does not change the plan or boot disk.
  coi_image_id = "fd8img6ltcsjo3hb6ue6"

  labels = {
    "managed-by" = "itis-hw3-jmix"
  }

  ssh_public_key = sensitive(trimspace(file(pathexpand("~/.ssh/${local.vm_name}.pub"))))

  cloud_init = "#cloud-config\n${yamlencode({
    ssh_pwauth = false
    users = [{
      name                = "yc-user"
      shell               = "/bin/bash"
      sudo                = "ALL=(ALL) NOPASSWD:ALL"
      ssh_authorized_keys = [local.ssh_public_key]
    }]
  })}"
}

resource "yandex_vpc_network" "bookstore" {
  name      = "${var.folder_name}-network"
  folder_id = data.yandex_resourcemanager_folder.course.id
  labels    = local.labels
}

resource "yandex_vpc_subnet" "bookstore" {
  name           = "${var.folder_name}-subnet"
  folder_id      = data.yandex_resourcemanager_folder.course.id
  network_id     = yandex_vpc_network.bookstore.id
  zone           = local.zone
  v4_cidr_blocks = [local.subnet_cidr]
  labels         = local.labels
}

resource "yandex_compute_disk" "boot" {
  name      = "${local.vm_name}-boot-disk"
  folder_id = data.yandex_resourcemanager_folder.course.id
  zone      = local.zone
  type      = "network-ssd"
  size      = 25
  image_id  = local.coi_image_id
  labels    = local.labels
}

resource "yandex_compute_instance" "bookstore" {
  name        = local.vm_name
  hostname    = local.vm_name
  folder_id   = data.yandex_resourcemanager_folder.course.id
  platform_id = "standard-v3"
  zone        = local.zone
  labels      = local.labels

  resources {
    cores         = 2
    core_fraction = 20
    memory        = 8
  }

  scheduling_policy {
    preemptible = true
  }

  boot_disk {
    disk_id     = yandex_compute_disk.boot.id
    auto_delete = false
  }

  network_interface {
    subnet_id = yandex_vpc_subnet.bookstore.id
    nat       = true
  }

  metadata = {
    "user-data"      = local.cloud_init
    "docker-compose" = file("${path.module}/docker-compose.yaml")
  }
}
