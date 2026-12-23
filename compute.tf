# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

locals {
  user_data_template = var.custom_install_template != null ? "${path.cwd}/templates/${var.custom_install_template}" : "${path.module}/templates/boundary_custom_data.sh.tpl"

  user_data_rendered = templatefile(local.user_data_template, {
    friendly_name_prefix     = var.friendly_name_prefix
    boundary_version         = var.boundary_version
    additional_package_names = join(" ", var.additional_package_names)

    node_api_key          = ibm_iam_service_api_key.node.apikey
    sm_region             = local.region
    sm_instance_guid      = var.sm_instance_guid
    sm_kms_api_key_secret = local.worker_config.kms_api_key_secret_id

    initial_upstreams        = [for address in coalesce(var.boundary_upstream, local.worker_config.controller_cluster_addresses) : "${address}:${var.boundary_upstream_port}"]
    worker_is_internal       = var.worker_is_internal
    worker_tags              = var.worker_tags
    enable_session_recording = var.enable_session_recording

    kms_instance_id    = local.worker_config.key_protect_instance_guid
    kms_endpoint       = local.worker_config.key_protect_endpoint
    worker_auth_key_id = local.worker_config.key_protect_worker_auth_key_id

    cloud_logs_ingress_host  = local.cloud_logs_ingress_host
    cloud_logs_agent_version = var.cloud_logs_agent_version
  })
}

# The settings come from a secret anyone who can write the worker group could replace. A worker sends its key
# service API key to the endpoint named there, so the endpoint must be Key Protect's own.
check "handoff_names_key_protect" {
  assert {
    condition     = can(regex("^https://[a-z0-9.-]+\\.kms\\.(cloud\\.ibm\\.com|appdomain\\.cloud)$", local.worker_config.key_protect_endpoint))
    error_message = "The Key Protect endpoint in the worker secret group's settings is not a Key Protect address."
  }
}

resource "ibm_is_subnet_reserved_ip" "worker" {
  count = var.instance_count

  subnet = var.worker_subnet_ids[count.index % length(var.worker_subnet_ids)]
  name   = "${var.friendly_name_prefix}-boundary-worker-${count.index}"
}

resource "ibm_is_instance" "worker" {
  count = var.instance_count

  name           = "${var.friendly_name_prefix}-boundary-worker-${count.index}"
  image          = local.vm_image_id
  profile        = var.vm_profile
  vpc            = var.vpc_id
  zone           = data.ibm_is_subnet.worker[count.index % length(var.worker_subnet_ids)].zone
  keys           = var.vm_ssh_key_ids
  resource_group = var.resource_group_id
  tags           = var.resource_tags

  user_data = local.user_data_rendered

  # A worker with a floating IP reads it from the metadata service, to advertise it.
  metadata_service {
    enabled = !var.worker_is_internal
  }

  boot_volume {
    encryption = var.vm_volume_encryption_key_crn
    profile    = var.vm_boot_disk_configuration.volume_profile
    size       = var.vm_boot_disk_configuration.volume_size
  }

  primary_network_interface {
    subnet          = var.worker_subnet_ids[count.index % length(var.worker_subnet_ids)]
    security_groups = [local.worker_security_group_id]

    primary_ip {
      reserved_ip = ibm_is_subnet_reserved_ip.worker[count.index].reserved_ip
    }
  }

  # A new stock image is published for every worker at once. A worker takes a new startup script and a new
  # image when it is replaced.
  lifecycle {
    ignore_changes = [user_data, image]
  }

  depends_on = [ibm_is_security_group_rule.worker_egress_all]
}

resource "ibm_is_floating_ip" "worker" {
  count = var.worker_is_internal ? 0 : var.instance_count

  name           = "${var.friendly_name_prefix}-boundary-worker-${count.index}"
  target         = ibm_is_instance.worker[count.index].primary_network_interface[0].id
  resource_group = var.resource_group_id
  tags           = var.resource_tags
}
