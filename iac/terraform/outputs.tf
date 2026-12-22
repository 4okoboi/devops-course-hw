output "vm_name" {
  description = "Created libvirt VM name"
  value       = libvirt_domain.vm.name
}

output "vm_ip" {
  description = "IP address assigned to the VM via libvirt DHCP"
  value       = try(libvirt_domain.vm.network_interface[0].addresses[0], "")
}
