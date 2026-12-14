# One Azure VM per Sandbox, no nested virtualization

A local microVM and an Azure VM are two peer Targets for the same Sandbox definition. An Azure VM is never a host that runs microVMs inside it. Nested virtualization on Azure works only on some VM sizes, is slower and adds a second hypervisor layer to operate. Making each cloud VM one Sandbox keeps a single NixOS system definition that boots the same way on either Target.

## Considered Options

- Azure VM as a NixOS host running several microVMs (nested virtualization): rejected for the reasons above.
