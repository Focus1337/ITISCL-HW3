output "ssh_command" {
  description = "SSH command for the VM (the local private key stays outside Terraform)."
  value       = "ssh -i ~/.ssh/${local.vm_name} yc-user@${yandex_compute_instance.bookstore.network_interface[0].nat_ip_address}"
}

output "app_url" {
  description = "Public Jmix Bookstore URL."
  value       = "http://${yandex_compute_instance.bookstore.network_interface[0].nat_ip_address}:8080"
}
