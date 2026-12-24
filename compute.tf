# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

locals {
  upstream_workers = var.boundary_upstream_from_ingress_workers ? jsondecode(nonsensitive(data.ibm_sm_arbitrary_secret.ingress_workers[0].payload)).addresses : var.boundary_upstream

  # Workers listen for other workers on 9202; controllers listen for workers on 9201.
  upstream_addresses = local.upstream_workers != null ? local.upstream_workers : local.worker_config.controller_cluster_addresses
  upstream_port      = local.upstream_workers != null ? 9202 : 9201
}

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

    initial_upstreams        = [for address in local.upstream_addresses : "${address}:${local.upstream_port}"]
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

    precondition {
      condition     = length(local.upstream_addresses) > 0
      error_message = "The workers have no upstream address. When `boundary_upstream_from_ingress_workers` is `true`, deploy the ingress workers first: their deployment publishes the addresses."
    }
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

# Named after the group, so the workers that connect to these find it without being handed anything.
resource "ibm_sm_arbitrary_secret" "worker_addresses" {
  count = var.publish_worker_addresses ? 1 : 0

  instance_id     = var.sm_instance_guid
  region          = local.region
  secret_group_id = var.sm_worker_secret_group_id
  name            = "${data.ibm_sm_secret_group.worker.name}-ingress-workers"
  description     = "Addresses of the Boundary ingress workers, for the workers that connect to them."
  payload         = jsonencode({ addresses = ibm_is_subnet_reserved_ip.worker[*].address })
}
