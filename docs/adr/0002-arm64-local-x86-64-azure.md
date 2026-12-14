# arm64 locally, x86_64 on Azure

Local Sandboxes run as aarch64-linux microVMs on an Apple Silicon Mac under vfkit, which can only run guests of the host's architecture. Azure Sandboxes run on x86_64, which has the widest choice of VM sizes. So every Sandbox is built for two architectures and the modules must not assume one. The x86_64 systems and Azure images are built on the Mac through a Rosetta-backed Linux builder rather than CI or a remote builder, so no extra infrastructure is needed.

## Consequences

- Packages that break on only one architecture surface only on that Target, so both builds need checking.
