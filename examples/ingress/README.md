# Ingress Example

This example deploys workers that connect to the controllers and that clients reach on a floating IP. Set `boundary_upstream` to the controller module's `controller_cluster_addresses` output, then give the controller module this example's `worker_security_group_id` output in `sg_allow_ingress_boundary_9201`.

Copy `terraform.tfvars.example` to `terraform.tfvars` and set the values.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9 |
| <a name="requirement_ibm"></a> [ibm](#requirement\_ibm) | >= 2.12.0 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_boundary"></a> [boundary](#module\_boundary) | ../.. | n/a |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_boundary_upstream"></a> [boundary\_upstream](#input\_boundary\_upstream) | List of addresses the workers connect to: the controllers' cluster addresses, or the addresses of upstream workers. | `list(string)` | n/a | yes |
| <a name="input_cloud_logs_instance_crn"></a> [cloud\_logs\_instance\_crn](#input\_cloud\_logs\_instance\_crn) | CRN of the IBM Cloud Logs instance the workers send their startup log and Boundary's events to. | `string` | n/a | yes |
| <a name="input_friendly_name_prefix"></a> [friendly\_name\_prefix](#input\_friendly\_name\_prefix) | Friendly name prefix used for uniquely naming IBM Cloud resources. This should be unique across all deployments. | `string` | n/a | yes |
| <a name="input_key_protect_endpoint"></a> [key\_protect\_endpoint](#input\_key\_protect\_endpoint) | Private endpoint of the Key Protect instance. The controller module outputs it. | `string` | n/a | yes |
| <a name="input_key_protect_instance_guid"></a> [key\_protect\_instance\_guid](#input\_key\_protect\_instance\_guid) | GUID of the Key Protect or Key Protect Dedicated instance that holds the worker-auth key. | `string` | n/a | yes |
| <a name="input_key_protect_worker_auth_key_id"></a> [key\_protect\_worker\_auth\_key\_id](#input\_key\_protect\_worker\_auth\_key\_id) | ID of the Key Protect root key the workers authenticate to their upstream with. The controller module outputs it. | `string` | n/a | yes |
| <a name="input_region"></a> [region](#input\_region) | IBM Cloud region to deploy Boundary into. | `string` | n/a | yes |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | ID of the resource group to create resources in. | `string` | n/a | yes |
| <a name="input_sm_worker_kms_api_key_crn"></a> [sm\_worker\_kms\_api\_key\_crn](#input\_sm\_worker\_kms\_api\_key\_crn) | CRN of the Secrets Manager arbitrary secret that holds the API key that can use the worker-auth key. The controller module outputs it. | `string` | n/a | yes |
| <a name="input_sm_worker_secret_group_id"></a> [sm\_worker\_secret\_group\_id](#input\_sm\_worker\_secret\_group\_id) | ID of the Secrets Manager secret group that holds the worker's secret. The workers can read this group and no other. The controller module outputs it. | `string` | n/a | yes |
| <a name="input_vpc_id"></a> [vpc\_id](#input\_vpc\_id) | ID of the VPC the workers are deployed into. | `string` | n/a | yes |
| <a name="input_worker_subnet_ids"></a> [worker\_subnet\_ids](#input\_worker\_subnet\_ids) | List of subnet IDs for the workers. The workers are spread over them in order. | `list(string)` | n/a | yes |
| <a name="input_additional_package_names"></a> [additional\_package\_names](#input\_additional\_package\_names) | List of additional repository package names to install. | `set(string)` | `[]` | no |
| <a name="input_boundary_upstream_port"></a> [boundary\_upstream\_port](#input\_boundary\_upstream\_port) | Port the workers connect to on `boundary_upstream`: 9201 on a controller, 9202 on an upstream worker. | `number` | `9201` | no |
| <a name="input_boundary_version"></a> [boundary\_version](#input\_boundary\_version) | Version of Boundary to install. | `string` | `"1.2.0+ent"` | no |
| <a name="input_cidr_allow_ingress_boundary_9202"></a> [cidr\_allow\_ingress\_boundary\_9202](#input\_cidr\_allow\_ingress\_boundary\_9202) | List of CIDR ranges allowed to connect to the workers on 9202: clients, and downstream workers. | `list(string)` | `[]` | no |
| <a name="input_cidr_allow_ingress_vm_ssh"></a> [cidr\_allow\_ingress\_vm\_ssh](#input\_cidr\_allow\_ingress\_vm\_ssh) | List of CIDR ranges allowed to connect to the workers on 22. | `list(string)` | `[]` | no |
| <a name="input_cloud_logs_agent_version"></a> [cloud\_logs\_agent\_version](#input\_cloud\_logs\_agent\_version) | Version of the IBM Cloud Logs agent to install on the workers. | `string` | `"1.9.2"` | no |
| <a name="input_custom_install_template"></a> [custom\_install\_template](#input\_custom\_install\_template) | Filename of a custom install script template to use in place of the built-in startup script. The file must exist within a directory named `./templates` in your current working directory. | `string` | `null` | no |
| <a name="input_enable_session_recording"></a> [enable\_session\_recording](#input\_enable\_session\_recording) | Boolean to give the workers a local path to store session recordings in before they are uploaded. | `bool` | `false` | no |
| <a name="input_instance_count"></a> [instance\_count](#input\_instance\_count) | Number of workers to deploy. | `number` | `1` | no |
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
| <a name="output_worker_addresses"></a> [worker\_addresses](#output\_worker\_addresses) | Addresses downstream workers connect to: the `boundary_upstream` of a downstream worker module, with `boundary_upstream_port` 9202. |
| <a name="output_worker_security_group_id"></a> [worker\_security\_group\_id](#output\_worker\_security\_group\_id) | ID of the workers' security group: the controller module's `sg_allow_ingress_boundary_9201`, or an upstream worker module's `sg_allow_ingress_boundary_9202`. |
<!-- END_TF_DOCS -->
