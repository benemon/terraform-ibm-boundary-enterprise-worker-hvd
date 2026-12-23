# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

locals {
  # What the controller module left for workers. It holds addresses and identifiers, no credential.
  worker_config = jsondecode(nonsensitive(data.ibm_sm_arbitrary_secret.worker_config.payload))

  # crn:v1:bluemix:public:logs:<region>:a/<account>:<instance guid>::
  cloud_logs               = split(":", var.cloud_logs_instance_crn)
  cloud_logs_instance_guid = local.cloud_logs[7]
  # The private ingestion endpoint, reached from a VPC over the service endpoint network on port 3443.
  cloud_logs_ingress_host = "${local.cloud_logs_instance_guid}.ingress.private.${local.cloud_logs[5]}.logs.cloud.ibm.com"
}
