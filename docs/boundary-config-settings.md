# Boundary configuration settings

The startup script, [boundary_custom_data.sh.tpl](../templates/boundary_custom_data.sh.tpl), writes the worker's configuration file when a worker first boots. Some values come from this module's inputs, some from the settings the controller module stores in Secrets Manager, and some are worked out on the node.

The workers hold no data. Change a setting by changing the input and replacing each worker in turn, not by editing the file on a running node. Edit a node only to test something before making the change in code.

```shell
terraform apply -replace='module.boundary.ibm_is_instance.worker[0]'
```

## Settings reference

The [worker configuration reference](https://developer.hashicorp.com/boundary/docs/configuration/worker) lists every setting, its description and its default. To change one, look for an input for it in [variables.tf](../variables.tf). For a setting with no input, supply your own startup script through `custom_install_template`; see [Deployment customizations](./deployment-customizations.md).

## Where to look in the code

In [compute.tf](../compute.tf), the `user_data_rendered` local holds the values passed to the startup script. In the script, the `generate_boundary_config` function writes `/etc/boundary.d/worker.hcl`.
