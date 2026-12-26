terraform {
  required_version = "~>1.12.0"

  required_providers {
    docker = {
      source = "kreuzwerker/docker"
    }
    random = {
      source = "hashicorp/random"
    }
  }
}

# Подключение к Docker daemon на удалённой ВМ через SSH
# (документация провайдера kreuzwerker/docker, раздел Remote Hosts).
provider "docker" {
  host = "ssh://${var.vm_user}@${var.vm_host}:${var.vm_ssh_port}"
  ssh_opts = [
    "-i", pathexpand(var.vm_ssh_key),
    "-o", "IdentitiesOnly=yes",
    "-o", "StrictHostKeyChecking=accept-new",
  ]
}

# Два независимых пароля: для root и для прикладного пользователя wordpress.
resource "random_password" "mysql_root" {
  length           = 24
  special          = true
  override_special = "-_"
}

resource "random_password" "mysql_user" {
  length           = 28
  special          = true
  override_special = "-_"
}

# Суффикс имени контейнера: имя уникально и не содержит пароль.
resource "random_string" "suffix" {
  length  = 6
  special = false
  upper   = false
}

resource "docker_image" "mysql" {
  name         = "mysql:8"
  keep_locally = true
}

resource "docker_container" "mysql" {
  name  = "mysql_${random_string.suffix.result}"
  image = docker_image.mysql.image_id

  env = [
    "MYSQL_ROOT_PASSWORD=${random_password.mysql_root.result}",
    "MYSQL_DATABASE=wordpress",
    "MYSQL_USER=wordpress",
    "MYSQL_PASSWORD=${random_password.mysql_user.result}",
    "MYSQL_ROOT_HOST=%",
  ]

  ports {
    internal = 3306
    external = 3306
    ip       = "127.0.0.1"
  }
}
