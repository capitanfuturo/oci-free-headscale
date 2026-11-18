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
