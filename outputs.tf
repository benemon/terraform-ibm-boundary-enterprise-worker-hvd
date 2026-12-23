# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

output "worker_addresses" {
  description = "Addresses downstream workers connect to: the `boundary_upstream` of a downstream worker module, with `boundary_upstream_port` 9202."
  value       = ibm_is_subnet_reserved_ip.worker[*].address
}

output "worker_security_group_id" {
  description = "ID of the workers' security group: the controller module's `sg_allow_ingress_boundary_9201`, or an upstream worker module's `sg_allow_ingress_boundary_9202`."
  value       = ibm_is_security_group.worker.id
}
