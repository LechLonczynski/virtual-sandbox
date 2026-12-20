# virtual-sandbox

A generic framework for isolated virtual machines, called Sandboxes, in which AI agents do work for a Client. A Sandbox is defined once in Nix and can run locally as a microVM on an Apple Silicon Mac or, later, as an Azure VM.

This repository holds only the framework: the Base configuration, the Targets, the `lib.mkSandbox` constructor, and a flake template for a private Client repository. Client names, repository URLs and folder paths never enter this repository.

The domain terms (Client, Sandbox, Base, Target, Workspace, Tool Cache, Bootstrap Secret) are defined in [GLOSSARY.md](GLOSSARY.md). Architecture decisions are in [docs/adr](docs/adr).

## Documentation

- [How it works](docs/how-it-works.md): Nix in IaC terms, a walkthrough of the repo, the boot flow and where files live on the Mac.
- [How-to recipes](docs/howto.md): common changes to a Sandbox, such as adding a package, a mise tool, a port or a folder share.
- [Mac setup](SETUP.md): step-by-step setup of the Mac, from Rosetta to the final checklist.
- [Prerequisites](docs/prerequisites.md): what must be installed on the Mac.
- [Tailnet policy](docs/tailnet-policy.md): the Tailscale ACL and SSH rules for `tag:sandbox`, and how to create the Bootstrap Secret.
- [Security](docs/security.md): threat model, accepted risks.

## Status

- **Phase 1 (local, microvm):** done (2026-12-18). Builds and runs aarch64-linux Sandboxes under vfkit on an Apple Silicon Mac.
- **Phase 2 (Azure, `azure` Target):** optional, not started.

## Layout

Directories marked *(Phase 2)* do not exist yet.

```
flake.nix                      framework flake
lib/                           mkSandbox and sizing mappers
modules/base/                  Base NixOS module
modules/targets/microvm/       microvm Target
modules/targets/azure/         (Phase 2) azure Target
tasks/                         Mac-side Sandbox tasks, exported as flake apps
templates/client/              flake template for a Client repository
terraform/                     (Phase 2) azure-sandbox Terraform module
checks/                        flake checks
scripts/                       repository scripts
docs/                          documentation and ADRs
GLOSSARY.md                    domain terms
SETUP.md                       Mac setup guide
mise.toml                      tools for working on this repository
```
