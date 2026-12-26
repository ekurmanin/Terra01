variable "vm_host" {
  description = "IP-адрес или DNS-имя ВМ с Docker daemon"
  type        = string
}

variable "vm_user" {
  description = "SSH-пользователь на ВМ"
  type        = string
  default     = "ubuntu"
}

variable "vm_ssh_port" {
  description = "SSH-порт на ВМ"
  type        = number
  default     = 22
}

variable "vm_ssh_key" {
  description = "Путь к приватному SSH-ключу на рабочей станции (допустимо ~)"
  type        = string
  default     = "~/.ssh/id_ed25519"
}
