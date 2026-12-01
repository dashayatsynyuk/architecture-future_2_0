variable "cloud_id" {
  description = "ID облака"
  type        = string
}

variable "folder_id" {
  description = "ID каталога в облаке"
  type        = string
}

variable "zone" {
  description = "Зона доступности по умолчанию"
  type        = string
  default     = "ru-central1-a"
}

variable "environment" {
  description = "Окружение (dev / prod)"
  type        = string
  default     = "prod"
}

variable "ssh_public_key_path" {
  description = "Путь к публичному SSH-ключу для доступа к ВМ"
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "image_id" {
  description = "ID базового образа ОС (Ubuntu 22.04 LTS)"
  type        = string
  default     = "fd80bm0rh4rkepi5ksdi"
}