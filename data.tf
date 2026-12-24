# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

data "ibm_is_subnet" "worker" {
  count = length(var.worker_subnet_ids)

  identifier = var.worker_subnet_ids[count.index]
}

locals {
  # eu-gb-1 is a zone of the region eu-gb.
  region = regex("^(.+)-[0-9]+$", data.ibm_is_subnet.worker[0].zone)[0]
}

data "ibm_sm_secret_group" "worker" {
  instance_id     = var.sm_instance_guid
  region          = local.region
  secret_group_id = var.sm_worker_secret_group_id
}

# The controller module names this secret after the group, so it is found without being handed over.
data "ibm_sm_arbitrary_secret" "worker_config" {
  instance_id       = var.sm_instance_guid
  region            = local.region
  secret_group_name = data.ibm_sm_secret_group.worker.name
  name              = "${data.ibm_sm_secret_group.worker.name}-config"
}

# The ingress workers' deployment names this secret after the group, as the controller module names its own.
data "ibm_sm_arbitrary_secret" "ingress_workers" {
  count = var.boundary_upstream_from_ingress_workers ? 1 : 0

  instance_id       = var.sm_instance_guid
  region            = local.region
  secret_group_name = data.ibm_sm_secret_group.worker.name
  name              = "${data.ibm_sm_secret_group.worker.name}-ingress-workers"
}

data "ibm_is_images" "stock" {
  count = var.vm_image_id == null ? 1 : 0

  visibility = "public"
  status     = "available"
}

locals {
  # The base images of each distribution, e.g. red-10-amd64 and ubuntu-26-04-amd64, not the SAP or AI variants.
  vm_image_os_pattern = var.vm_os_distro == "rhel" ? "^red-[0-9]+-amd64$" : "^ubuntu-[0-9]+-[0-9]+-amd64$"

  # Stock image names end in version and build numbers, e.g. ibm-redhat-10-2-minimal-amd64-4. The numbers are
  # zero-padded so that the newest image of the newest release sorts last.
  stock_images = var.vm_image_id == null ? {
    for image in data.ibm_is_images.stock[0].images :
    join("-", [for number in regexall("[0-9]+", image.name) : format("%05d", tonumber(number))]) => image.id
    if can(regex(local.vm_image_os_pattern, image.os))
  } : {}
  vm_image_id = var.vm_image_id != null ? var.vm_image_id : local.stock_images[reverse(sort(keys(local.stock_images)))[0]]
}
