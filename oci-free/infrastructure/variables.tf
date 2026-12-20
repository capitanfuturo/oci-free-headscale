variable "tenancy_ocid" {
  type = string
}

variable "region" {
  type = string
}

variable "instance_public_key_path" {
  type = string
}

# OCIDs of the resources already running, keyed like the import blocks in imports.tf.
# Leave empty to create everything from scratch.
variable "import_ids" {
  type    = map(string)
  default = {}
}

# CIDR allowed to reach SSH (port 22). Set to "<your-ip>/32" to lock down SSH access.
variable "ssh_allowed_cidr" {
  type    = string
  default = "0.0.0.0/0"
}
