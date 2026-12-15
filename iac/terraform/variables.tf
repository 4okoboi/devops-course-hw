variable "libvirt_uri" {
  description = "Libvirt connection URI"
  type        = string
  default     = "qemu:///system"
}

variable "vm_name" {
  description = "Name of the libvirt virtual machine"
  type        = string
  default     = "iac-web-vm"
}

variable "vm_memory" {
  description = "RAM in MiB"
  type        = number
  default     = 1024
}

variable "vm_vcpu" {
  description = "Number of vCPUs"
  type        = number
  default     = 2
}

variable "disk_size_gb" {
  description = "Root disk size in GiB"
  type        = number
  default     = 10
}

variable "base_image_source" {
  description = "Local path or URL to base cloud image (qcow2/img)"
  type        = string
  default     = "/var/lib/libvirt/images/ubuntu-24.04-amd64.img"
}

variable "ssh_public_key_path" {
  description = "Path to SSH public key injected via cloud-init"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "vm_type" {
  description = "Libvirt domain virtualization type (kvm or qemu)"
  type        = string
  default     = "qemu"
}

variable "vm_arch" {
  description = "VM CPU architecture"
  type        = string
  default     = "x86_64"
}

variable "vm_machine" {
  description = "QEMU machine type"
  type        = string
  default     = "pc"
}
