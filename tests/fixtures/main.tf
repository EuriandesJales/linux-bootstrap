variable "nome" {
  type    = string
  default = "devbox"
}

output "nome" {
  value = var.nome
}
