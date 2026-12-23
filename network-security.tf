# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

resource "ibm_is_security_group" "worker" {
  name           = "${var.friendly_name_prefix}-boundary-worker"
  vpc            = var.vpc_id
  resource_group = var.resource_group_id
  tags           = var.resource_tags
}

resource "ibm_is_security_group_rule" "worker_ingress_9202_cidr" {
  count = length(var.cidr_allow_ingress_boundary_9202)

  group     = ibm_is_security_group.worker.id
  direction = "inbound"
  remote    = var.cidr_allow_ingress_boundary_9202[count.index]

  tcp {
    port_min = 9202
    port_max = 9202
  }
}

resource "ibm_is_security_group_rule" "worker_ingress_9202_sg" {
  count = length(var.sg_allow_ingress_boundary_9202)

  group     = ibm_is_security_group.worker.id
  direction = "inbound"
  remote    = var.sg_allow_ingress_boundary_9202[count.index]

  tcp {
    port_min = 9202
    port_max = 9202
  }
}

resource "ibm_is_security_group_rule" "worker_ingress_ssh_cidr" {
  count = length(var.cidr_allow_ingress_vm_ssh)

  group     = ibm_is_security_group.worker.id
  direction = "inbound"
  remote    = var.cidr_allow_ingress_vm_ssh[count.index]

  tcp {
    port_min = 22
    port_max = 22
  }
}

resource "ibm_is_security_group_rule" "worker_ingress_ssh_sg" {
  count = length(var.sg_allow_ingress_vm_ssh)

  group     = ibm_is_security_group.worker.id
  direction = "inbound"
  remote    = var.sg_allow_ingress_vm_ssh[count.index]

  tcp {
    port_min = 22
    port_max = 22
  }
}

resource "ibm_is_security_group_rule" "worker_egress_all" {
  group     = ibm_is_security_group.worker.id
  direction = "outbound"
  remote    = "0.0.0.0/0"
}
