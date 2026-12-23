# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

terraform {
  required_version = ">= 1.9"

  required_providers {
    ibm = {
      source  = "IBM-Cloud/ibm"
      version = ">= 2.12.0"
    }
  }
}

provider "ibm" {
  region = var.region
}

module "boundary" {
  source = "../.."

  #------------------------------------------------------------------------------
  # Common
  #------------------------------------------------------------------------------
  friendly_name_prefix = var.friendly_name_prefix
  resource_group_id    = var.resource_group_id
  resource_tags        = var.resource_tags

  #------------------------------------------------------------------------------
  # Boundary
  #------------------------------------------------------------------------------
  boundary_version         = var.boundary_version
  boundary_upstream        = var.boundary_upstream
  boundary_upstream_port   = var.boundary_upstream_port
  worker_tags              = var.worker_tags
  enable_session_recording = var.enable_session_recording
  additional_package_names = var.additional_package_names

  #------------------------------------------------------------------------------
  # Keys
  #------------------------------------------------------------------------------
  key_protect_instance_guid      = var.key_protect_instance_guid
  key_protect_endpoint           = var.key_protect_endpoint
  key_protect_worker_auth_key_id = var.key_protect_worker_auth_key_id
  sm_worker_kms_api_key_crn      = var.sm_worker_kms_api_key_crn
  sm_worker_secret_group_id      = var.sm_worker_secret_group_id

  #------------------------------------------------------------------------------
  # Networking
  #------------------------------------------------------------------------------
  vpc_id                           = var.vpc_id
  worker_subnet_ids                = var.worker_subnet_ids
  worker_is_internal               = var.worker_is_internal
  cidr_allow_ingress_boundary_9202 = var.cidr_allow_ingress_boundary_9202
  sg_allow_ingress_boundary_9202   = var.sg_allow_ingress_boundary_9202
  cidr_allow_ingress_vm_ssh        = var.cidr_allow_ingress_vm_ssh
  sg_allow_ingress_vm_ssh          = var.sg_allow_ingress_vm_ssh

  #------------------------------------------------------------------------------
  # Compute
  #------------------------------------------------------------------------------
  instance_count               = var.instance_count
  vm_os_distro                 = var.vm_os_distro
  vm_image_id                  = var.vm_image_id
  vm_profile                   = var.vm_profile
  vm_boot_disk_configuration   = var.vm_boot_disk_configuration
  vm_ssh_key_ids               = var.vm_ssh_key_ids
  vm_volume_encryption_key_crn = var.vm_volume_encryption_key_crn
  custom_install_template      = var.custom_install_template

  #------------------------------------------------------------------------------
  # Logs
  #------------------------------------------------------------------------------
  cloud_logs_instance_crn  = var.cloud_logs_instance_crn
  cloud_logs_agent_version = var.cloud_logs_agent_version
  worker_security_group_id = var.worker_security_group_id
}
