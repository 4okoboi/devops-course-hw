variable "libvirt_uri" {
  type    = string
  default = "qemu:///system"
}

variable "vm_name" {
  type    = string
  default = "iac-web-vm"
}

variable "vm_memory" {
  type    = number
  default = 1024
}

variable "vm_vcpu" {
  type    = number
  default = 2
}

variable "disk_size_gb" {
  type    = number
  default = 10
}

variable "base_image_source" {
  type    = string
  default = "/var/lib/libvirt/images/ubuntu-24.04-amd64.img"
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "vm_type" {
  type    = string
  default = "qemu"
}

variable "vm_arch" {
  type    = string
  default = "x86_64"
}

variable "vm_machine" {
  type    = string
  default = "pc"
}
