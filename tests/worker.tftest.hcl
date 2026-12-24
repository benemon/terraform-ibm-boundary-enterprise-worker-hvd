# Copyright IBM Corp. 2026
# SPDX-License-Identifier: MPL-2.0

mock_provider "ibm" {
  # The startup script takes the node API key, which is known after apply.
  mock_resource "ibm_iam_service_api_key" {
    override_during = plan
    defaults = {
      apikey = "mock-api-key"
    }
  }

  mock_resource "ibm_is_security_group" {
    override_during = plan
    defaults = {
      id = "r018-mock-security-group"
    }
  }
}

override_data {
  target = data.ibm_sm_secret_group.worker
  values = {
    name = "test-boundary-worker"
  }
}

override_data {
  target = data.ibm_sm_arbitrary_secret.worker_config
  values = {
    payload = "{\"controller_cluster_addresses\":[\"10.0.1.10\",\"10.0.17.10\",\"10.0.33.10\"],\"key_protect_instance_guid\":\"cccccccc-0000-0000-0000-000000000001\",\"key_protect_endpoint\":\"https://mock-instance.api.private.eu-gb.kms.appdomain.cloud\",\"key_protect_worker_auth_key_id\":\"dddddddd-0000-0000-0000-000000000001\",\"kms_api_key_secret_id\":\"eeeeeeee-0000-0000-0000-000000000001\"}"
  }
}

override_data {
  target = data.ibm_is_subnet.worker[0]
  values = {
    zone = "eu-gb-1"
  }
}

override_data {
  target = data.ibm_is_subnet.worker[1]
  values = {
    zone = "eu-gb-2"
  }
}

variables {
  friendly_name_prefix      = "test"
  resource_group_id         = "0123456789abcdef0123456789abcdef"
  sm_instance_guid          = "11111111-2222-3333-4444-555555555555"
  sm_worker_secret_group_id = "ffffffff-0000-0000-0000-000000000001"
  vpc_id                    = "r018-00000000-0000-0000-0000-000000000000"
  worker_subnet_ids         = ["0000-00000000-0000-0000-0000-000000000001", "0000-00000000-0000-0000-0000-000000000002"]
  vm_image_id               = "r018-00000000-0000-0000-0000-000000000001"
  vm_ssh_key_ids            = ["r018-00000000-0000-0000-0000-000000000002"]
  cloud_logs_instance_crn   = "crn:v1:bluemix:public:logs:eu-gb:a/0123456789abcdef0123456789abcdef:77777777-2222-3333-4444-555555555555::"
}

run "startup_script_shell_safety" {
  command = plan

  assert {
    condition     = strcontains(local.user_data_rendered, "set -Eeuo pipefail") && !can(regex("set -[a-zA-Z]*x", local.user_data_rendered))
    error_message = "The startup script must use set -Eeuo pipefail and must not enable shell tracing."
  }
}

run "upstreams_are_the_given_addresses_and_port" {
  command = plan

  assert {
    condition     = strcontains(local.user_data_rendered, "initial_upstreams = [\"10.0.1.10:9201\",\"10.0.17.10:9201\",\"10.0.33.10:9201\"]")
    error_message = "The worker connects to each given upstream on the given port."
  }
}

run "upstream_worker_port" {
  command = plan

  variables {
    boundary_upstream = ["10.0.2.20"]
  }

  assert {
    condition     = strcontains(local.user_data_rendered, "initial_upstreams = [\"10.0.2.20:9202\"]")
    error_message = "A downstream worker connects to its upstream worker on 9202."
  }
}

run "an_upstream_is_required" {
  command = plan

  variables {
    boundary_upstream = []
  }

  expect_failures = [var.boundary_upstream]
}

run "private_workers_have_no_public_address" {
  command = plan

  assert {
    condition     = length(ibm_is_floating_ip.worker) == 0 && alltrue([for instance in ibm_is_instance.worker : instance.metadata_service[0].enabled == false])
    error_message = "A private worker has no floating IP and no metadata service."
  }

  assert {
    condition     = !strcontains(local.user_data_rendered, "api.metadata.cloud.ibm.com") && can(regex("function get_public_addr \\{\n  hostname -I ", local.user_data_rendered))
    error_message = "A private worker advertises its own address and does not read the metadata service."
  }
}

run "public_workers_advertise_their_floating_ip" {
  command = plan

  variables {
    worker_is_internal = false
    instance_count     = 2
  }

  assert {
    condition     = length(ibm_is_floating_ip.worker) == 2 && alltrue([for instance in ibm_is_instance.worker : instance.metadata_service[0].enabled == true])
    error_message = "Each public worker has a floating IP and the metadata service."
  }

  assert {
    condition     = strcontains(local.user_data_rendered, ".network_interfaces[0].floating_ips[0].address // empty") && strcontains(local.user_data_rendered, "No floating IP appeared in the metadata service within 300 seconds.") && !can(regex("function get_public_addr \\{\n  hostname -I ", local.user_data_rendered))
    error_message = "A public worker advertises the floating IP it reads from the metadata service, and fails without one."
  }
}

run "workers_spread_over_the_subnets" {
  command = plan

  variables {
    instance_count = 3
  }

  assert {
    condition     = [for instance in ibm_is_instance.worker : instance.zone] == ["eu-gb-1", "eu-gb-2", "eu-gb-1"]
    error_message = "Workers are placed in the subnets in order."
  }
}

run "tags_render_as_given" {
  command = plan

  variables {
    worker_tags = {
      type   = ["Ingress", "eu-gb:Zone-1"]
      Region = ["EU"]
    }
  }

  assert {
    condition     = strcontains(local.user_data_rendered, "  tags {\n    Region = [\"EU\"]\n    type = [\"Ingress\",\"eu-gb:Zone-1\"]\n  }\n")
    error_message = "Worker tags are written as given: case and punctuation kept, a list per key."
  }
}

run "worker_authenticates_with_the_worker_auth_key" {
  command = plan

  assert {
    condition     = length(regexall("kms \"ibmkp\"", local.user_data_rendered)) == 1 && can(regex("purpose     = \"worker-auth\"\n  api_key     = \"\\$\\(cat \\$BOUNDARY_DIR_CONFIG/kms-api-key\\)\"\n  instance_id = \"cccccccc-0000-0000-0000-000000000001\"\n  key_id      = \"dddddddd-0000-0000-0000-000000000001\"\n  endpoint    = \"https://mock-instance.api.private.eu-gb.kms.appdomain.cloud\"", local.user_data_rendered))
    error_message = "The worker has one KMS stanza, worker-auth, with the given key and endpoint and the API key read on the node."
  }

  assert {
    condition     = strcontains(local.user_data_rendered, "retrieve_secret_from_sm \"eeeeeeee-0000-0000-0000-000000000001\" \"payload\" \"$BOUNDARY_DIR_CONFIG/kms-api-key\"") && strcontains(local.user_data_rendered, "chmod 400 \"$BOUNDARY_CONFIG_PATH\"")
    error_message = "The API key is read from the given secret and the configuration is readable by Boundary alone."
  }
}

run "node_identity_reads_the_worker_group_and_sends_logs" {
  command = plan

  assert {
    condition     = length(ibm_iam_service_policy.node_secrets.roles) == 1 && contains(ibm_iam_service_policy.node_secrets.roles, "SecretsReader") && one(ibm_iam_service_policy.node_secrets.resources).resource_type == "secret-group" && one(ibm_iam_service_policy.node_secrets.resources).resource == "ffffffff-0000-0000-0000-000000000001" && one(ibm_iam_service_policy.node_secrets.resources).resource_instance_id == "11111111-2222-3333-4444-555555555555"
    error_message = "The node identity reads the worker secret group and no other."
  }

  assert {
    condition     = length(ibm_iam_service_policy.node_logs.roles) == 1 && contains(ibm_iam_service_policy.node_logs.roles, "Sender") && one(ibm_iam_service_policy.node_logs.resources).service == "logs" && one(ibm_iam_service_policy.node_logs.resources).resource_instance_id == "77777777-2222-3333-4444-555555555555"
    error_message = "The node identity holds Sender on the given Cloud Logs instance and no other."
  }
}

run "user_data_holds_one_credential" {
  command = plan

  assert {
    condition     = length(regexall("mock-api-key", local.user_data_rendered)) == 1 && can(regex("function get_iam_token \\{[^}]*\ndata-urlencode = \"apikey=mock-api-key\"\n", local.user_data_rendered))
    error_message = "The node API key appears once, in the token request, and never in a URL."
  }
}

run "logs_go_to_cloud_logs" {
  command = plan

  assert {
    condition     = can(regex("Target_Host         77777777-2222-3333-4444-555555555555\\.ingress\\.private\\.eu-gb\\.logs\\.cloud\\.ibm\\.com\n  Target_Port         3443", local.user_data_rendered)) && can(regex("sha256sum -c \"\\$package\\.sha256\"\\)\n  if", local.user_data_rendered))
    error_message = "The agent's package is checked and it sends to the instance's private ingestion endpoint."
  }

  assert {
    condition     = strcontains(local.user_data_rendered, "Path              $LOGFILE,$BOUNDARY_DIR_LOGS/*.log\n") && length(regexall("\\[INPUT\\]", local.user_data_rendered)) == 1 && can(regex("(?s)\n  install_logs_agent \"\\$OS_DISTRO\"\n.*\n  checksum_verify ", local.user_data_rendered))
    error_message = "The agent reads the startup log and the event directory through one file input, and is installed before the binary and the secret are handled."
  }

  assert {
    condition     = length(regexall("rotate_bytes     = 104857600\n      rotate_duration  = \"24h\"\n      rotate_max_files = ", local.user_data_rendered)) == 1
    error_message = "The event file is bounded by size, by day and by count."
  }
}

run "ssh_accepts_keys_only" {
  command = plan

  assert {
    condition     = can(regex("00-key-only\\.conf <<EOF\nPasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin prohibit-password\nEOF", local.user_data_rendered)) && can(regex("  sshd -t\n  systemctl reload-or-restart ssh", local.user_data_rendered))
    error_message = "The startup script refuses password logins, checks the setting and reloads sshd."
  }
}

run "no_ingress_is_open_by_default" {
  command = plan

  assert {
    condition     = length(ibm_is_security_group_rule.worker_ingress_9202_cidr) == 0 && length(ibm_is_security_group_rule.worker_ingress_9202_sg) == 0 && length(ibm_is_security_group_rule.worker_ingress_ssh_cidr) == 0 && length(ibm_is_security_group_rule.worker_ingress_ssh_sg) == 0
    error_message = "No port is open to anyone until an allow-list is given."
  }
}

run "proxy_port_opens_to_the_given_clients" {
  command = plan

  variables {
    cidr_allow_ingress_boundary_9202 = ["203.0.113.0/24"]
    sg_allow_ingress_boundary_9202   = ["r018-downstream-workers"]
  }

  assert {
    condition     = ibm_is_security_group_rule.worker_ingress_9202_cidr[0].remote == "203.0.113.0/24" && ibm_is_security_group_rule.worker_ingress_9202_cidr[0].tcp[0].port_min == 9202 && ibm_is_security_group_rule.worker_ingress_9202_cidr[0].tcp[0].port_max == 9202 && ibm_is_security_group_rule.worker_ingress_9202_sg[0].remote == "r018-downstream-workers" && length(ibm_is_security_group_rule.worker_ingress_ssh_cidr) == 0
    error_message = "The proxy port opens to the given ranges and groups, and nothing else opens with it."
  }
}

run "no_recording_path_by_default" {
  command = plan

  assert {
    condition     = !strcontains(local.user_data_rendered, "recording_storage_path")
    error_message = "A recording path is configured only on request."
  }
}

run "session_recording" {
  command = plan

  variables {
    enable_session_recording = true
  }

  assert {
    condition     = strcontains(local.user_data_rendered, "recording_storage_path                       = \"$BOUNDARY_DIR_BSR\"") && strcontains(local.user_data_rendered, "$BOUNDARY_DIR_LOGS $BOUNDARY_DIR_BSR )")
    error_message = "With session recording the worker has a recording path, in a directory the script creates."
  }
}

run "given_image_is_used_without_a_lookup" {
  command = plan

  assert {
    condition     = length(data.ibm_is_images.stock) == 0 && alltrue([for instance in ibm_is_instance.worker : instance.image == var.vm_image_id])
    error_message = "A given image ID is used as it is, with no stock image lookup."
  }
}

run "tags_that_the_shell_would_change_are_rejected" {
  command = plan

  variables {
    worker_tags = {
      type = ["$(hostname)"]
    }
  }

  expect_failures = [var.worker_tags]
}

run "ssh_opens_to_the_given_sources" {
  command = plan

  variables {
    cidr_allow_ingress_vm_ssh = ["10.0.9.0/24"]
  }

  assert {
    condition     = ibm_is_security_group_rule.worker_ingress_ssh_cidr[0].remote == "10.0.9.0/24" && ibm_is_security_group_rule.worker_ingress_ssh_cidr[0].tcp[0].port_min == 22 && ibm_is_security_group_rule.worker_ingress_ssh_cidr[0].tcp[0].port_max == 22 && length(ibm_is_security_group_rule.worker_ingress_9202_cidr) == 0
    error_message = "SSH opens on 22 alone to the given ranges."
  }
}

run "given_security_group_is_used" {
  command = plan

  variables {
    worker_security_group_id       = "r018-given-workers"
    sg_allow_ingress_boundary_9202 = ["r018-downstream-workers"]
  }

  assert {
    condition     = length(ibm_is_security_group.worker) == 0 && alltrue([for instance in ibm_is_instance.worker : one(instance.primary_network_interface).security_groups == toset(["r018-given-workers"])]) && ibm_is_security_group_rule.worker_ingress_9202_sg[0].group == "r018-given-workers" && ibm_is_security_group_rule.worker_egress_all.group == "r018-given-workers" && output.worker_security_group_id == "r018-given-workers"
    error_message = "The workers and the rules use the given group, and none is created."
  }
}

run "security_group_is_created_when_none_is_given" {
  command = plan

  assert {
    condition     = length(ibm_is_security_group.worker) == 1
    error_message = "With no group given the module creates its own."
  }
}

run "settings_are_found_in_the_worker_secret_group" {
  command = plan

  assert {
    condition     = data.ibm_sm_arbitrary_secret.worker_config.name == "test-boundary-worker-config" && data.ibm_sm_arbitrary_secret.worker_config.secret_group_name == "test-boundary-worker" && data.ibm_sm_secret_group.worker.secret_group_id == "ffffffff-0000-0000-0000-000000000001"
    error_message = "The workers' settings are read from the secret named after the given group, in that group."
  }
}

run "ingress_workers_publish_their_addresses" {
  command = plan

  variables {
    instance_count           = 2
    publish_worker_addresses = true
  }

  override_resource {
    target          = ibm_is_subnet_reserved_ip.worker
    override_during = plan
    values = {
      address = "10.0.5.5"
    }
  }

  assert {
    condition     = ibm_sm_arbitrary_secret.worker_addresses[0].name == "test-boundary-worker-ingress-workers" && ibm_sm_arbitrary_secret.worker_addresses[0].secret_group_id == var.sm_worker_secret_group_id && jsondecode(nonsensitive(ibm_sm_arbitrary_secret.worker_addresses[0].payload)) == { addresses = ["10.0.5.5", "10.0.5.5"] }
    error_message = "The ingress workers' addresses are one secret in the worker group, named after the group, and nothing else."
  }

  assert {
    condition     = strcontains(local.user_data_rendered, ":9201\"")
    error_message = "Workers that publish their addresses still connect to the controllers on 9201."
  }
}

run "nothing_is_published_by_default" {
  command = plan

  assert {
    condition     = length(ibm_sm_arbitrary_secret.worker_addresses) == 0 && length(data.ibm_sm_arbitrary_secret.ingress_workers) == 0
    error_message = "No address secret is written or read unless asked for."
  }
}

run "egress_workers_read_the_ingress_workers_addresses" {
  command = plan

  variables {
    boundary_upstream_from_ingress_workers = true
  }

  override_data {
    target = data.ibm_sm_arbitrary_secret.ingress_workers
    values = {
      payload = "{\"addresses\":[\"10.0.7.7\",\"10.0.8.8\"]}"
    }
  }

  assert {
    condition     = strcontains(local.user_data_rendered, "initial_upstreams = [\"10.0.7.7:9202\",\"10.0.8.8:9202\"]")
    error_message = "Workers told to use the ingress workers connect to every published address on 9202."
  }
}

run "egress_workers_refuse_an_empty_address_list" {
  command = plan

  variables {
    boundary_upstream_from_ingress_workers = true
  }

  override_data {
    target = data.ibm_sm_arbitrary_secret.ingress_workers
    values = {
      payload = "{\"addresses\":[]}"
    }
  }

  expect_failures = [ibm_is_instance.worker]
}

run "upstream_is_given_one_way" {
  command = plan

  variables {
    boundary_upstream                      = ["10.0.2.20"]
    boundary_upstream_from_ingress_workers = true
  }

  expect_failures = [var.boundary_upstream_from_ingress_workers]
}

run "handoff_endpoint_must_be_key_protect" {
  command = plan

  override_data {
    target = data.ibm_sm_arbitrary_secret.worker_config
    values = {
      payload = "{\"controller_cluster_addresses\":[\"10.0.1.10\"],\"key_protect_instance_guid\":\"cccccccc-0000-0000-0000-000000000001\",\"key_protect_endpoint\":\"https://kms.example.net\",\"key_protect_worker_auth_key_id\":\"dddddddd-0000-0000-0000-000000000001\",\"kms_api_key_secret_id\":\"eeeeeeee-0000-0000-0000-000000000001\"}"
    }
  }

  expect_failures = [check.handoff_names_key_protect]
}
