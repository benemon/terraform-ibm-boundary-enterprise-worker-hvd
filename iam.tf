# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

resource "ibm_iam_service_id" "node" {
  name        = "${var.friendly_name_prefix}-boundary-worker-node"
  description = "Identity the Boundary workers use to read their secret and send their logs"
  tags        = var.resource_tags
}

resource "ibm_iam_service_policy" "node_secrets" {
  iam_id = ibm_iam_service_id.node.iam_id
  roles  = ["SecretsReader"]

  resources {
    service              = "secrets-manager"
    resource_instance_id = local.sm_instance_guid
    resource_type        = "secret-group"
    resource             = var.sm_worker_secret_group_id
  }
}

resource "ibm_iam_service_policy" "node_logs" {
  iam_id = ibm_iam_service_id.node.iam_id
  roles  = ["Sender"]

  resources {
    service              = "logs"
    resource_instance_id = local.cloud_logs_instance_guid
  }
}

resource "ibm_iam_service_api_key" "node" {
  name           = "${var.friendly_name_prefix}-boundary-worker-node"
  iam_service_id = ibm_iam_service_id.node.iam_id

  depends_on = [ibm_iam_service_policy.node_secrets, ibm_iam_service_policy.node_logs]
}
