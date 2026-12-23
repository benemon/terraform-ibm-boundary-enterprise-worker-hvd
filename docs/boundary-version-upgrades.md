# Version upgrades

See the [Boundary release notes](https://developer.hashicorp.com/boundary/docs/release-notes) before upgrading. Upgrade the controllers first, with the controller module, then the workers.

1. Set `boundary_version` and apply. Nothing changes yet: a running worker keeps the version it booted with.

1. Replace the workers, one at a time:

   ```shell
   terraform apply -replace='module.boundary.ibm_is_instance.worker[0]'
   ```

Sessions through a worker end when it is replaced.
