# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

#------------------------------------------------------------------------------
# Common
#------------------------------------------------------------------------------
variable "friendly_name_prefix" {
  type        = string
  description = "Friendly name prefix used for uniquely naming IBM Cloud resources. This should be unique across all deployments."

  validation {
    condition     = length(var.friendly_name_prefix) > 0 && length(var.friendly_name_prefix) < 17
    error_message = "Friendly name prefix must be between 1 and 16 characters."
  }
}

variable "resource_group_id" {
  type        = string
  description = "ID of the resource group to create resources in."
  nullable    = false
}

variable "resource_tags" {
  type        = list(string)
  description = "List of tags to assign to all resources that accept them. IBM Cloud stores tags in lowercase."
  default     = []

  validation {
    condition     = alltrue([for tag in var.resource_tags : tag == lower(tag)])
    error_message = "Tags must be lowercase."
  }
}

#------------------------------------------------------------------------------
# Boundary
#------------------------------------------------------------------------------
variable "boundary_version" {
  type        = string
  description = "Version of Boundary to install."
  default     = "1.2.0+ent"

  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+\\+ent$", var.boundary_version))
    error_message = "Value must be in the format `X.Y.Z+ent`."
  }
}

variable "boundary_upstream" {
  type        = list(string)
  description = "List of addresses of the upstream workers these workers connect to. When `null` and `boundary_upstream_from_ingress_workers` is `false`, the workers connect to the controllers, whose addresses are read from the worker secret group."
  default     = null

  validation {
    condition     = var.boundary_upstream == null ? true : length(var.boundary_upstream) > 0
    error_message = "At least one upstream address is required when the list is given."
  }
}

variable "boundary_upstream_from_ingress_workers" {
  type        = bool
  description = "Boolean to connect to the ingress workers, whose addresses are read from the worker secret group, where a deployment with `publish_worker_addresses` stores them. Deploy those workers first."
  default     = false

  validation {
    condition     = !(var.boundary_upstream_from_ingress_workers && var.boundary_upstream != null)
    error_message = "Set either `boundary_upstream` or `boundary_upstream_from_ingress_workers`, not both."
  }
}

variable "publish_worker_addresses" {
  type        = bool
  description = "Boolean to store these workers' addresses in the worker secret group, for the workers that connect to them."
  default     = false

  validation {
    condition     = !(var.publish_worker_addresses && var.boundary_upstream_from_ingress_workers)
    error_message = "Workers that connect to the ingress workers cannot publish their own addresses as the ingress workers'."
  }
}

variable "worker_tags" {
  type        = map(list(string))
  description = "Map of tags to add to the worker's configuration, each a list of values. They are written as given."
  default     = {}

  validation {
    condition = alltrue(flatten([
      for key, values in var.worker_tags : [
        can(regex("^[A-Za-z_][A-Za-z0-9_-]*$", key)),
        [for value in values : can(regex("^[A-Za-z0-9 _.:/@=+-]*$", value))]
      ]
    ]))
    error_message = "A tag key is a letter or underscore followed by letters, digits, underscores and hyphens. A value holds letters, digits, spaces and `_.:/@=+-`."
  }
}

variable "enable_session_recording" {
  type        = bool
  description = "Boolean to give the workers a local path to store session recordings in before they are uploaded."
  default     = false
}

variable "additional_package_names" {
  type        = set(string)
  description = "List of additional repository package names to install."
  default     = []
}

#------------------------------------------------------------------------------
# Handoff from the controllers
#------------------------------------------------------------------------------
variable "sm_instance_guid" {
  type        = string
  description = "GUID of the Secrets Manager instance that holds the worker secret group, in the region of the workers' subnets."
  nullable    = false
}

variable "sm_worker_secret_group_id" {
  type        = string
  description = "ID of the Secrets Manager secret group that holds the workers' secrets. The controller module stores there what a worker needs to join the controllers, and this module reads it; the workers can read this group and no other. The prereqs module creates the group, or the controller module does and outputs it."
  nullable    = false
}

#------------------------------------------------------------------------------
# Networking
#------------------------------------------------------------------------------
variable "vpc_id" {
  type        = string
  description = "ID of the VPC the workers are deployed into."
  nullable    = false
}

variable "worker_subnet_ids" {
  type        = list(string)
  description = "List of subnet IDs for the workers. The workers are spread over them in order."
  nullable    = false

  validation {
    condition     = length(var.worker_subnet_ids) > 0
    error_message = "At least one subnet is required."
  }
}

variable "worker_security_group_id" {
  type        = string
  description = "ID of an existing security group for the workers, to which this module adds its rules. The prereqs module creates one. When `null`, the module creates the group."
  default     = null
}

variable "worker_is_internal" {
  type        = bool
  description = "Boolean for workers that clients reach on their private addresses. When `false`, each worker has a floating IP and advertises it."
  default     = true
}

variable "cidr_allow_ingress_boundary_9202" {
  type        = list(string)
  description = "List of CIDR ranges allowed to connect to the workers on 9202: clients, and downstream workers."
  default     = []
}

variable "sg_allow_ingress_boundary_9202" {
  type        = list(string)
  description = "List of security group IDs allowed to connect to the workers on 9202, such as the downstream workers' security group."
  default     = []
}

variable "cidr_allow_ingress_vm_ssh" {
  type        = list(string)
  description = "List of CIDR ranges allowed to connect to the workers on 22."
  default     = []
}

variable "sg_allow_ingress_vm_ssh" {
  type        = list(string)
  description = "List of security group IDs allowed to connect to the workers on 22."
  default     = []
}

#------------------------------------------------------------------------------
# Compute
#------------------------------------------------------------------------------
variable "instance_count" {
  type        = number
  description = "Number of workers to deploy."
  default     = 1
}

variable "vm_os_distro" {
  type        = string
  description = "Distribution of the IBM stock image to look up for the workers when `vm_image_id` is `null`. The newest image of the newest release is used."
  default     = "ubuntu"

  validation {
    condition     = contains(["ubuntu", "rhel"], var.vm_os_distro)
    error_message = "Value must be `ubuntu` or `rhel`."
  }
}

variable "vm_image_id" {
  type        = string
  description = "Image ID for the workers, in place of the stock image looked up for `vm_os_distro`. Ubuntu and Red Hat Enterprise Linux on amd64 are supported."
  default     = null
}

variable "vm_profile" {
  type        = string
  description = "Instance profile for the workers."
  default     = "bx2-8x32"
}

variable "vm_boot_disk_configuration" {
  description = "The boot volume configuration to use for the workers"
  type = object(
    {
      volume_profile = string
      volume_size    = number
    }
  )
  default = {
    volume_profile = "general-purpose"
    volume_size    = 100
  }

  validation {
    condition     = var.vm_boot_disk_configuration.volume_size >= 100 && var.vm_boot_disk_configuration.volume_size <= 250
    error_message = "A boot volume is between 100 and 250 GB."
  }
}

variable "vm_ssh_key_ids" {
  type        = list(string)
  description = "List of SSH key IDs to use for the workers."
  default     = []
}

variable "vm_volume_encryption_key_crn" {
  type        = string
  description = "CRN of the Key Protect root key to encrypt the boot volumes with. Leave null to use provider-managed encryption."
  default     = null
}

variable "custom_install_template" {
  type        = string
  description = "Filename of a custom install script template to use in place of the built-in startup script. The file must exist within a directory named `./templates` in your current working directory."
  default     = null

  validation {
    condition     = var.custom_install_template != null ? fileexists("${path.cwd}/templates/${var.custom_install_template}") : true
    error_message = "File not found. Ensure the file exists within a directory named `./templates` relative to your current working directory."
  }
}

#------------------------------------------------------------------------------
# Logs
#------------------------------------------------------------------------------
variable "cloud_logs_instance_crn" {
  type        = string
  description = "CRN of the IBM Cloud Logs instance the workers send their startup log and Boundary's events to."
  nullable    = false

  validation {
    condition     = can(regex("^crn:v1:[a-z0-9-]+:[a-z0-9-]+:logs:[a-z0-9-]+:a/[0-9a-f]+:[0-9a-f-]+::$", var.cloud_logs_instance_crn))
    error_message = "Value must be the CRN of an IBM Cloud Logs instance."
  }
}

variable "cloud_logs_agent_version" {
  type        = string
  description = "Version of the IBM Cloud Logs agent to install on the workers."
  default     = "1.9.2"
}
