# Boundary Enterprise Worker HVD on IBM Cloud VPC

Terraform module aligned with HashiCorp Validated Designs (HVD) to deploy Boundary Enterprise workers on IBM Cloud VPC virtual server instances. This module is designed to work with the complementary [Boundary Enterprise Controller HVD on IBM Cloud VPC](https://github.com/hashicorp/terraform-ibm-boundary-enterprise-controller-hvd) module.

## Prerequisites

* Terraform CLI `>= 1.9` installed on workstations
* `Git` CLI and Visual Studio Code editor installed on workstations are strongly recommended
* IBM Cloud account that Boundary will be hosted in with permissions to provision these [resources](#resources) via Terraform CLI
* Boundary controllers deployed with the controller module. It stores what a worker needs to join them in the worker secret group, where this module reads it: the controllers' addresses, the worker-auth key and the API key that can use it.
* A VPC with subnets for the workers, with outbound internet access
* An [IBM Cloud Logs](https://cloud.ibm.com/docs/cloud-logs) instance, which the workers send their logs to

## Supported operating systems

| Distribution | Architecture | Image source |
|--------------|--------------|--------------|
| Ubuntu 26.04 LTS | amd64 | IBM stock image: the newest for `vm_os_distro = "ubuntu"`, or `vm_image_id` |
| Red Hat Enterprise Linux 10 | amd64 | IBM stock image: the newest for `vm_os_distro = "rhel"`, or `vm_image_id` |

## Architecture

* `instance_count` workers, spread over `worker_subnet_ids`. Each has a reserved address that it keeps when it is replaced.
* A worker connects to every address in `boundary_upstream` and authenticates with the worker-auth key in Key Protect.
* With `worker_is_internal = false` each worker has a floating IP, which is the address it gives to clients. Otherwise it gives its private address.
* No load balancer. Clients and downstream workers connect to each worker on 9202.
* No port is open to anyone until an allow-list input names them.

## Usage

Deploy the module once for each kind of worker.

| Example | Upstream | Clients |
|---------|----------|---------|
| [ingress](./examples/ingress) | The controllers, on 9201, found in the worker secret group | Reach the workers' floating IPs on 9202 |
| [egress](./examples/egress) | The ingress workers, on 9202 | None. The workers dial their upstream and need no inbound rule for Boundary. |

The `terraform-ibm-prereqs` module writes `boundary-ingress-worker.auto.tfvars` and `boundary-egress-worker.auto.tfvars`, which set this module's inputs for everything it created, including each kind of worker's security group and the groups it admits. An egress worker's `boundary_upstream`, the ingress workers' addresses, is set by hand.

Without the prereqs module's security groups, the module creates its own: after the ingress workers are deployed, apply the controller module again with their `worker_security_group_id` in its `sg_allow_ingress_boundary_9201`, and give the ingress workers the egress workers' `worker_security_group_id` in `sg_allow_ingress_boundary_9202`.

Each worker's startup script writes `/var/log/boundary-cloud-init.log`, which is also sent to Cloud Logs. The script ends when the Boundary process is running, not when the worker has connected: a worker that cannot reach or authenticate to its upstream still reports a successful start. A connected worker is listed by `boundary workers list`.

## Replacing a worker

```shell
terraform apply -replace='module.boundary.ibm_is_instance.worker[0]'
```

The new instance has the same name and private address. A running instance keeps the startup script and the image it booted with: a change to the module's inputs, or a newer stock image, reaches a worker only when it is replaced. Sessions through a worker end when it is replaced.

## Docs

* [Deployment customizations](./docs/deployment-customizations.md)
* [Version upgrades](./docs/boundary-version-upgrades.md)
* [Configuration settings](./docs/boundary-config-settings.md)

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_ibm"></a> [ibm](#requirement\_ibm) | >= 2.12.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_ibm"></a> [ibm](#provider\_ibm) | >= 2.12.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [ibm_iam_service_api_key.node](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/iam_service_api_key) | resource |
| [ibm_iam_service_id.node](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/iam_service_id) | resource |
| [ibm_iam_service_policy.node_logs](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/iam_service_policy) | resource |
| [ibm_iam_service_policy.node_secrets](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/iam_service_policy) | resource |
| [ibm_is_floating_ip.worker](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_floating_ip) | resource |
| [ibm_is_instance.worker](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_instance) | resource |
| [ibm_is_security_group.worker](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_security_group) | resource |
| [ibm_is_security_group_rule.worker_egress_all](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_security_group_rule) | resource |
| [ibm_is_security_group_rule.worker_ingress_9202_cidr](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_security_group_rule) | resource |
| [ibm_is_security_group_rule.worker_ingress_9202_sg](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_security_group_rule) | resource |
| [ibm_is_security_group_rule.worker_ingress_ssh_cidr](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_security_group_rule) | resource |
| [ibm_is_security_group_rule.worker_ingress_ssh_sg](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_security_group_rule) | resource |
| [ibm_is_subnet_reserved_ip.worker](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/is_subnet_reserved_ip) | resource |
| [ibm_sm_arbitrary_secret.worker_addresses](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/sm_arbitrary_secret) | resource |
| [ibm_is_images.stock](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/data-sources/is_images) | data source |
| [ibm_is_subnet.worker](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/data-sources/is_subnet) | data source |
| [ibm_sm_arbitrary_secret.ingress_workers](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/data-sources/sm_arbitrary_secret) | data source |
| [ibm_sm_arbitrary_secret.worker_config](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/data-sources/sm_arbitrary_secret) | data source |
| [ibm_sm_secret_group.worker](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/data-sources/sm_secret_group) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cloud_logs_instance_crn"></a> [cloud\_logs\_instance\_crn](#input\_cloud\_logs\_instance\_crn) | CRN of the IBM Cloud Logs instance the workers send their startup log and Boundary's events to. | `string` | n/a | yes |
| <a name="input_friendly_name_prefix"></a> [friendly\_name\_prefix](#input\_friendly\_name\_prefix) | Friendly name prefix used for uniquely naming IBM Cloud resources. This should be unique across all deployments. | `string` | n/a | yes |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | ID of the resource group to create resources in. | `string` | n/a | yes |
| <a name="input_sm_instance_guid"></a> [sm\_instance\_guid](#input\_sm\_instance\_guid) | GUID of the Secrets Manager instance that holds the worker secret group, in the region of the workers' subnets. | `string` | n/a | yes |
| <a name="input_sm_worker_secret_group_id"></a> [sm\_worker\_secret\_group\_id](#input\_sm\_worker\_secret\_group\_id) | ID of the Secrets Manager secret group that holds the workers' secrets. The controller module stores there what a worker needs to join the controllers, and this module reads it; the workers can read this group and no other. The prereqs module creates the group, or the controller module does and outputs it. | `string` | n/a | yes |
| <a name="input_vpc_id"></a> [vpc\_id](#input\_vpc\_id) | ID of the VPC the workers are deployed into. | `string` | n/a | yes |
| <a name="input_worker_subnet_ids"></a> [worker\_subnet\_ids](#input\_worker\_subnet\_ids) | List of subnet IDs for the workers. The workers are spread over them in order. | `list(string)` | n/a | yes |
| <a name="input_additional_package_names"></a> [additional\_package\_names](#input\_additional\_package\_names) | List of additional repository package names to install. | `set(string)` | `[]` | no |
| <a name="input_boundary_upstream"></a> [boundary\_upstream](#input\_boundary\_upstream) | List of addresses of the upstream workers these workers connect to. When `null` and `boundary_upstream_from_ingress_workers` is `false`, the workers connect to the controllers, whose addresses are read from the worker secret group. | `list(string)` | `null` | no |
| <a name="input_boundary_upstream_from_ingress_workers"></a> [boundary\_upstream\_from\_ingress\_workers](#input\_boundary\_upstream\_from\_ingress\_workers) | Boolean to connect to the ingress workers, whose addresses are read from the worker secret group, where a deployment with `publish_worker_addresses` stores them. Deploy those workers first. | `bool` | `false` | no |
| <a name="input_boundary_version"></a> [boundary\_version](#input\_boundary\_version) | Version of Boundary to install. | `string` | `"1.2.0+ent"` | no |
| <a name="input_cidr_allow_ingress_boundary_9202"></a> [cidr\_allow\_ingress\_boundary\_9202](#input\_cidr\_allow\_ingress\_boundary\_9202) | List of CIDR ranges allowed to connect to the workers on 9202: clients, and downstream workers. | `list(string)` | `[]` | no |
| <a name="input_cidr_allow_ingress_vm_ssh"></a> [cidr\_allow\_ingress\_vm\_ssh](#input\_cidr\_allow\_ingress\_vm\_ssh) | List of CIDR ranges allowed to connect to the workers on 22. | `list(string)` | `[]` | no |
| <a name="input_cloud_logs_agent_version"></a> [cloud\_logs\_agent\_version](#input\_cloud\_logs\_agent\_version) | Version of the IBM Cloud Logs agent to install on the workers. | `string` | `"1.9.2"` | no |
| <a name="input_custom_install_template"></a> [custom\_install\_template](#input\_custom\_install\_template) | Filename of a custom install script template to use in place of the built-in startup script. The file must exist within a directory named `./templates` in your current working directory. | `string` | `null` | no |
| <a name="input_enable_session_recording"></a> [enable\_session\_recording](#input\_enable\_session\_recording) | Boolean to give the workers a local path to store session recordings in before they are uploaded. | `bool` | `false` | no |
| <a name="input_instance_count"></a> [instance\_count](#input\_instance\_count) | Number of workers to deploy. | `number` | `1` | no |
| <a name="input_publish_worker_addresses"></a> [publish\_worker\_addresses](#input\_publish\_worker\_addresses) | Boolean to store these workers' addresses in the worker secret group, for the workers that connect to them. | `bool` | `false` | no |
| <a name="input_resource_tags"></a> [resource\_tags](#input\_resource\_tags) | List of tags to assign to all resources that accept them. IBM Cloud stores tags in lowercase. | `list(string)` | `[]` | no |
| <a name="input_sg_allow_ingress_boundary_9202"></a> [sg\_allow\_ingress\_boundary\_9202](#input\_sg\_allow\_ingress\_boundary\_9202) | List of security group IDs allowed to connect to the workers on 9202, such as the downstream workers' security group. | `list(string)` | `[]` | no |
| <a name="input_sg_allow_ingress_vm_ssh"></a> [sg\_allow\_ingress\_vm\_ssh](#input\_sg\_allow\_ingress\_vm\_ssh) | List of security group IDs allowed to connect to the workers on 22. | `list(string)` | `[]` | no |
| <a name="input_vm_boot_disk_configuration"></a> [vm\_boot\_disk\_configuration](#input\_vm\_boot\_disk\_configuration) | The boot volume configuration to use for the workers | <pre>object(<br/>    {<br/>      volume_profile = string<br/>      volume_size    = number<br/>    }<br/>  )</pre> | <pre>{<br/>  "volume_profile": "general-purpose",<br/>  "volume_size": 100<br/>}</pre> | no |
| <a name="input_vm_image_id"></a> [vm\_image\_id](#input\_vm\_image\_id) | Image ID for the workers, in place of the stock image looked up for `vm_os_distro`. Ubuntu and Red Hat Enterprise Linux on amd64 are supported. | `string` | `null` | no |
| <a name="input_vm_os_distro"></a> [vm\_os\_distro](#input\_vm\_os\_distro) | Distribution of the IBM stock image to look up for the workers when `vm_image_id` is `null`. The newest image of the newest release is used. | `string` | `"ubuntu"` | no |
| <a name="input_vm_profile"></a> [vm\_profile](#input\_vm\_profile) | Instance profile for the workers. | `string` | `"bx2-8x32"` | no |
| <a name="input_vm_ssh_key_ids"></a> [vm\_ssh\_key\_ids](#input\_vm\_ssh\_key\_ids) | List of SSH key IDs to use for the workers. | `list(string)` | `[]` | no |
| <a name="input_vm_volume_encryption_key_crn"></a> [vm\_volume\_encryption\_key\_crn](#input\_vm\_volume\_encryption\_key\_crn) | CRN of the Key Protect root key to encrypt the boot volumes with. Leave null to use provider-managed encryption. | `string` | `null` | no |
| <a name="input_worker_is_internal"></a> [worker\_is\_internal](#input\_worker\_is\_internal) | Boolean for workers that clients reach on their private addresses. When `false`, each worker has a floating IP and advertises it. | `bool` | `true` | no |
| <a name="input_worker_security_group_id"></a> [worker\_security\_group\_id](#input\_worker\_security\_group\_id) | ID of an existing security group for the workers, to which this module adds its rules. The prereqs module creates one. When `null`, the module creates the group. | `string` | `null` | no |
| <a name="input_worker_tags"></a> [worker\_tags](#input\_worker\_tags) | Map of tags to add to the worker's configuration, each a list of values. They are written as given. | `map(list(string))` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_worker_addresses"></a> [worker\_addresses](#output\_worker\_addresses) | Addresses downstream workers connect to: the `boundary_upstream` of a downstream worker module. |
| <a name="output_worker_security_group_id"></a> [worker\_security\_group\_id](#output\_worker\_security\_group\_id) | ID of the workers' security group: the controller module's `sg_allow_ingress_boundary_9201`, or an upstream worker module's `sg_allow_ingress_boundary_9202`. |
<!-- END_TF_DOCS -->
