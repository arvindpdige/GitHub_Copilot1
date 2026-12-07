# GitHub_Copilot1

## VM health check

`vm-health.sh` reports CPU, memory, and root-filesystem disk utilization on Ubuntu. The VM is healthy only when all three measurements are below 60%; a value of 60% or higher makes it not healthy.

```bash
./vm-health.sh
./vm-health.sh explain
```

The `explain` argument adds a per-metric explanation and summarizes why the VM is healthy or not healthy.