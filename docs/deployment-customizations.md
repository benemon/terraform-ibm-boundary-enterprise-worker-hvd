# Deployment customizations

## Upstream

| Worker | Inputs | Port it dials |
|--------|--------|---------------|
| Connects to the controllers | None: the controllers' addresses are read from the worker secret group | 9201 |
| Connects to the ingress workers | `boundary_upstream_from_ingress_workers = true`: their addresses are read from the worker secret group | 9202 |
| Connects to other workers, addresses given by hand | `boundary_upstream`: the upstream worker module's `worker_addresses` output | 9202 |

Set `publish_worker_addresses = true` on the ingress workers' deployment so that it stores their addresses in the worker secret group, and deploy it before the workers that read them. After adding ingress workers, apply their deployment and then the downstream one: new downstream workers connect to every ingress worker, and existing ones keep the upstreams they started with until they are replaced.

## Handoff from the controllers

The controller module writes one secret into the worker secret group, named after the group, with the controllers' addresses, the Key Protect endpoint, the worker-auth key's ID and the ID of the secret that holds the API key for that key. This module is given the Secrets Manager instance and the group, finds that secret by its name, and needs nothing else from the controller module. The controllers must be deployed first.

The workers trust what they find in that group, so only whoever deploys the controllers should be able to write to it. The module refuses settings whose Key Protect endpoint is not a Key Protect address.

## Public workers

```hcl
worker_is_internal               = false
cidr_allow_ingress_boundary_9202 = ["<client cidr>"]
```

Each worker has a floating IP and gives it to clients as its address. The floating IP is the worker's only public address, and 9202 is the only port the security group can open on it besides 22.

## Tags

```hcl
worker_tags = {
  type   = ["ingress"]
  region = ["eu-gb"]
}
```

Tags are written to the worker's configuration as given. Boundary matches them in a target's worker filters.

## Session recording

```hcl
enable_session_recording = true
```

The worker keeps recordings in `/opt/boundary/bsr` until it uploads them. Enable it on the workers that connect to the targets. The controller module creates the bucket and its credentials.

## SSH

The startup script refuses password logins over SSH on every worker, whatever the image's own setting: only the keys in `vm_ssh_key_ids` are accepted. Port 22 is open only to `cidr_allow_ingress_vm_ssh` and `sg_allow_ingress_vm_ssh`.

## Logs

Every worker sends its logs to the IBM Cloud Logs instance in `cloud_logs_instance_crn`, over the instance's private ingestion endpoint:

| Log | File on the worker |
|-----|--------------------|
| Startup script | `/var/log/boundary-cloud-init.log` |
| Boundary system, error and observation events | `/var/log/boundary/events.log` |

In Cloud Logs the application name is `<friendly_name_prefix>-boundary` and the subsystem name is the worker's name. Boundary rotates the events file at 100 MB or a day.

IBM does not publish the agent for Red Hat Enterprise Linux 10: the Red Hat Enterprise Linux 9 package is installed there.

## Custom startup script

Set `custom_install_template` to the name of a template in a `./templates` directory beside your configuration. It receives the same variables as the built-in script.
