#!/usr/bin/env bash
set -euo pipefail

echo "==> 1. Installing libvirt, QEMU (arm64 + UEFI), cloud-image tools, Ansible..."
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y \
  qemu-system-arm \
  qemu-efi-aarch64 \
  qemu-utils \
  libvirt-daemon-system \
  libvirt-clients \
  dnsmasq-base \
  genisoimage \
  ansible \
  curl \
  unzip \
  gnupg \
  ca-certificates

echo "==> 2. Installing Terraform..."
if ! command -v terraform >/dev/null 2>&1; then
  ARCH="$(dpkg --print-architecture)"
  TF_VER="1.11.4"
  curl -fsSL "https://hashicorp-releases.yandexcloud.net/terraform/${TF_VER}/terraform_${TF_VER}_linux_${ARCH}.zip" -o /tmp/terraform.zip
  sudo unzip -o /tmp/terraform.zip -d /usr/local/bin/
  rm -f /tmp/terraform.zip
fi
terraform version

echo "==> 3. Configuring ~/.terraformrc mirror..."
cat > "$HOME/.terraformrc" <<'EOF'
provider_installation {
  network_mirror {
    url     = "https://terraform-mirror.yandexcloud.net/"
    include = ["registry.terraform.io/*/*"]
  }
  direct {
    exclude = ["registry.terraform.io/*/*"]
  }
}
EOF

echo "==> 4. Configuring libvirt (disable AppArmor restriction for QEMU images, ensure default network & pool)..."
sudo sed -i 's/^#security_driver = "selinux"/security_driver = "none"/' /etc/libvirt/qemu.conf
grep -q '^security_driver = "none"' /etc/libvirt/qemu.conf || echo 'security_driver = "none"' | sudo tee -a /etc/libvirt/qemu.conf >/dev/null
sudo usermod -aG libvirt "$USER" || true
sudo systemctl enable --now libvirtd

sudo virsh net-start default 2>/dev/null || true
sudo virsh net-autostart default 2>/dev/null || true

if ! sudo virsh pool-info default >/dev/null 2>&1; then
  sudo mkdir -p /var/lib/libvirt/images
  sudo virsh pool-define-as default dir --target /var/lib/libvirt/images
  sudo virsh pool-build default || true
  sudo virsh pool-start default
  sudo virsh pool-autostart default
fi

echo "==> 5. Generating SSH key (if missing)..."
if [ ! -f "$HOME/.ssh/id_ed25519" ]; then
  ssh-keygen -t ed25519 -f "$HOME/.ssh/id_ed25519" -N "" -q
fi

echo "==> 6. Downloading lightweight Debian 12 ARM64 cloud image..."
IMG_PATH="/var/lib/libvirt/images/debian-12-arm64.qcow2"
if [ ! -f "$IMG_PATH" ]; then
  sudo curl -fSL "https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-generic-arm64.qcow2" -o "$IMG_PATH"
  sudo chmod 644 "$IMG_PATH"
fi

echo "==> Setup complete! Ready for terraform init && terraform apply."
