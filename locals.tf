# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

locals {
  # crn:v1:bluemix:public:secrets-manager:<region>:a/<account>:<instance guid>:secret:<secret id>
  sm_worker_kms_api_key = split(":", var.sm_worker_kms_api_key_crn)
  sm_region             = local.sm_worker_kms_api_key[5]
  sm_instance_guid      = local.sm_worker_kms_api_key[7]

  # crn:v1:bluemix:public:logs:<region>:a/<account>:<instance guid>::
  cloud_logs               = split(":", var.cloud_logs_instance_crn)
  cloud_logs_instance_guid = local.cloud_logs[7]
  # The private ingestion endpoint, reached from a VPC over the service endpoint network on port 3443.
  cloud_logs_ingress_host = "${local.cloud_logs_instance_guid}.ingress.private.${local.cloud_logs[5]}.logs.cloud.ibm.com"
}
