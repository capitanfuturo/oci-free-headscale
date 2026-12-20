terraform {
  required_version = ">= 1.7"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 10.0"
    }
  }
}

# Credentials come from ~/.oci/config (written by the container entrypoint).
provider "oci" {
  region = var.region
}

locals {
  tag      = "oci-free"
  all_ip   = "0.0.0.0/0"
  vcn_cidr = "10.10.10.0/24"
  # TCP ingress ports open to the world: http, https
  tcp_ports = { 80 = "HTTP", 443 = "HTTPS" }

  vm_os_name        = "Canonical Ubuntu"
  vm_os_version     = "24.04"
  vm_shape          = "VM.Standard.A1.Flex"
  vm_ram_size       = 12 # GB
  vm_cpus_num       = 2
  vm_boot_disk_size = 100 # GB
}

resource "oci_identity_compartment" "this" {
  compartment_id = var.tenancy_ocid
  name           = local.tag
  description    = "Free tier OCI stack"
  enable_delete  = true
}

resource "oci_core_vcn" "this" {
  compartment_id = oci_identity_compartment.this.id
  cidr_blocks    = [local.vcn_cidr]
  display_name   = "${local.tag}-vcn"
  dns_label      = "vcn"
  is_ipv6enabled = false
}

resource "oci_core_internet_gateway" "this" {
  compartment_id = oci_identity_compartment.this.id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${local.tag}-ig"
}

resource "oci_core_default_route_table" "this" {
  manage_default_resource_id = oci_core_vcn.this.default_route_table_id
  display_name               = "${local.tag}-rt"
  route_rules {
    network_entity_id = oci_core_internet_gateway.this.id
    description       = "Default route table for OCI free"
    destination       = local.all_ip
  }
}

resource "oci_core_default_security_list" "this" {
  manage_default_resource_id = oci_core_vcn.this.default_security_list_id

  dynamic "ingress_security_rules" {
    for_each = local.tcp_ports
    content {
      protocol    = "6"
      source      = local.all_ip
      description = "${ingress_security_rules.value} from any origin"
      tcp_options {
        min = ingress_security_rules.key
        max = ingress_security_rules.key
      }
    }
  }

  ingress_security_rules {
    protocol    = "6"
    source      = var.ssh_allowed_cidr
    description = "SSH from allowed CIDR"
    tcp_options {
      min = 22
      max = 22
    }
  }

  ingress_security_rules {
    protocol    = "17"
    source      = local.all_ip
    description = "Headscale embedded DERP relay from any origin"
    udp_options {
      min = 3478
      max = 3478
    }
  }

  egress_security_rules {
    destination = local.all_ip
    protocol    = "all"
    description = "All traffic to any destination"
  }
}

resource "oci_core_subnet" "this" {
  compartment_id = oci_identity_compartment.this.id
  vcn_id         = oci_core_vcn.this.id
  cidr_block     = local.vcn_cidr
  display_name   = "${local.tag}-subnet"
  dns_label      = "subnet"
}

resource "oci_core_network_security_group" "this" {
  compartment_id = oci_identity_compartment.this.id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${local.tag}-sg"
}

resource "oci_core_network_security_group_security_rule" "icmp" {
  network_security_group_id = oci_core_network_security_group.this.id
  direction                 = "INGRESS"
  protocol                  = "1"
  source                    = local.all_ip
}

data "oci_core_images" "ubuntu_arm" {
  compartment_id           = oci_identity_compartment.this.id
  operating_system         = local.vm_os_name
  operating_system_version = local.vm_os_version
  shape                    = local.vm_shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
  state                    = "AVAILABLE"
  filter {
    name   = "display_name"
    values = ["^.*-aarch64-.*$"]
    regex  = true
  }
}

data "oci_identity_availability_domains" "this" {
  compartment_id = var.tenancy_ocid
}

resource "oci_core_instance" "this" {
  availability_domain  = data.oci_identity_availability_domains.this.availability_domains[0].name
  compartment_id       = oci_identity_compartment.this.id
  shape                = local.vm_shape
  display_name         = "${local.tag}-instance"
  preserve_boot_volume = false

  metadata = {
    ssh_authorized_keys = file(var.instance_public_key_path)
  }

  agent_config {
    are_all_plugins_disabled = true
    is_management_disabled   = true
    is_monitoring_disabled   = true
  }

  availability_config {
    is_live_migration_preferred = false
  }

  create_vnic_details {
    assign_public_ip = false
    display_name     = "${local.tag}-instance"
    hostname_label   = "${local.tag}-instance"
    nsg_ids          = [oci_core_network_security_group.this.id]
    subnet_id        = oci_core_subnet.this.id
  }

  shape_config {
    memory_in_gbs = local.vm_ram_size
    ocpus         = local.vm_cpus_num
  }

  source_details {
    source_id               = data.oci_core_images.ubuntu_arm.images[0].id
    source_type             = "image"
    boot_volume_size_in_gbs = local.vm_boot_disk_size
  }

  # The server already exists: a newer Ubuntu image or a changed key must not recreate it.
  lifecycle {
    ignore_changes = [source_details[0].source_id, metadata, create_vnic_details, availability_domain]
  }
}

data "oci_core_private_ips" "instance" {
  ip_address = oci_core_instance.this.private_ip
  subnet_id  = oci_core_subnet.this.id
}

resource "oci_core_public_ip" "this" {
  compartment_id = oci_identity_compartment.this.id
  lifetime       = "RESERVED"
  display_name   = "${local.tag}-pub-ip"
  private_ip_id  = data.oci_core_private_ips.instance.private_ips[0].id
}

resource "oci_core_volume_backup_policy" "daily" {
  compartment_id = oci_identity_compartment.this.id
  display_name   = "Daily 1"
  schedules {
    backup_type       = "INCREMENTAL"
    hour_of_day       = 1
    offset_type       = "STRUCTURED"
    period            = "ONE_DAY"
    retention_seconds = 86400
    time_zone         = "REGIONAL_DATA_CENTER_TIME"
  }
}

resource "oci_core_volume_backup_policy_assignment" "boot" {
  asset_id  = oci_core_instance.this.boot_volume_id
  policy_id = oci_core_volume_backup_policy.daily.id
}

output "instance_public_ip" {
  value = oci_core_public_ip.this.ip_address
}
