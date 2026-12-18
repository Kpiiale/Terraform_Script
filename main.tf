# ---------------------------------------------------------------
# 1. Configuración de Terraform (bloqueo de versiones)
# ---------------------------------------------------------------
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

# ---------------------------------------------------------------
# 2. Proveedor
#    El subscription_id se toma de la variable ARM_SUBSCRIPTION_ID
# ---------------------------------------------------------------
provider "azurerm" {
  features {}
  resource_provider_registrations = "none"
}

# ---------------------------------------------------------------
# 3. Grupo de Recursos
# ---------------------------------------------------------------
resource "azurerm_resource_group" "rg" {
  name     = "rg-techustart-w3"
  location = var.azure_region

  tags = {
    Name = "rg-techustart-w3"
  }
}

# ---------------------------------------------------------------
# 4. Red básica: VNet, Subred e IP Pública
# ---------------------------------------------------------------
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-techustart"
  address_space       = ["10.0.0.0/16"]
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  tags = {
    Name = "vnet-techustart"
  }
}

resource "azurerm_subnet" "subnet" {
  name                 = "subnet-web"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_public_ip" "pip" {
  name                = "pip-techustart-web"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"

  tags = {
    Name = "pip-techustart-web"
  }
}

# ---------------------------------------------------------------
# 5. Grupo de Seguridad de Red: SOLO puerto 80 entrante
# ---------------------------------------------------------------
resource "azurerm_network_security_group" "nsg" {
  name                = "nsg-techustart-web"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  security_rule {
    name                       = "permitir-http"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "80"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  tags = {
    Name = "nsg-techustart-web"
  }
}

# ---------------------------------------------------------------
# 6. Interfaz de Red (vinculada a la subred y a la IP pública)
# ---------------------------------------------------------------
resource "azurerm_network_interface" "nic" {
  name                = "nic-techustart-web"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "ipconfig-principal"
    subnet_id                     = azurerm_subnet.subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.pip.id
  }

  tags = {
    Name = "nic-techustart-web"
  }
}

# Asociar el NSG a la tarjeta de red
resource "azurerm_network_interface_security_group_association" "nic_nsg" {
  network_interface_id      = azurerm_network_interface.nic.id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

# ---------------------------------------------------------------
# 7. Máquina Virtual Linux (Ubuntu Server de Canonical)
# ---------------------------------------------------------------
resource "azurerm_linux_virtual_machine" "vm" {
  name                  = "vm-techustart-web"
  location              = azurerm_resource_group.rg.location
  resource_group_name   = azurerm_resource_group.rg.name
  size                  = var.tamano_vm
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.nic.id]

  disable_password_authentication = true

  admin_ssh_key {
    username   = "azureuser"
    public_key = file("~/.ssh/id_rsa.pub")
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  # 8. Automatización: script Bash en Base64 que instala Apache
  custom_data = base64encode(<<-EOT
    #!/bin/bash
    sudo apt update && sudo apt install apache2 -y
    sudo systemctl enable --now apache2
  EOT
  )

  tags = {
    Name = "vm-techustart-web"
  }
}

# ---------------------------------------------------------------
# 9. Output: IP pública de la VM
# ---------------------------------------------------------------
output "ip_publica_vm" {
  description = "Dirección IP pública de la VM"
  value       = azurerm_public_ip.pip.ip_address
}
