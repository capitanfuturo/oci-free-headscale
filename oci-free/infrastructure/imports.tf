# Adopt the existing server into Terraform state on the first `terraform apply`.
# Each block is skipped when its key is missing from var.import_ids.

import {
  for_each = { for k, v in var.import_ids : k => v if k == "compartment" }
  to       = oci_identity_compartment.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "vcn" }
  to       = oci_core_vcn.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "internet_gateway" }
  to       = oci_core_internet_gateway.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "route_table" }
  to       = oci_core_default_route_table.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "security_list" }
  to       = oci_core_default_security_list.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "subnet" }
  to       = oci_core_subnet.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "nsg" }
  to       = oci_core_network_security_group.this
  id       = each.value
}

# id format: networkSecurityGroups/<nsg_ocid>/securityRules/<rule_id>
import {
  for_each = { for k, v in var.import_ids : k => v if k == "nsg_rule" }
  to       = oci_core_network_security_group_security_rule.icmp
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "instance" }
  to       = oci_core_instance.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "public_ip" }
  to       = oci_core_public_ip.this
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "backup_policy" }
  to       = oci_core_volume_backup_policy.daily
  id       = each.value
}

import {
  for_each = { for k, v in var.import_ids : k => v if k == "backup_policy_assignment" }
  to       = oci_core_volume_backup_policy_assignment.boot
  id       = each.value
}
