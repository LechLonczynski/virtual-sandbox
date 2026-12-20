# Framework repo separate from private Client repos

This repository holds only the generic framework: Base, the Targets, a Sandbox constructor, the Terraform module and a flake template. Each Client's Sandbox lives in a separate private repository that consumes this one as a flake input, because Client names, repository URLs and folder paths are confidential. Client repositories get their mise tasks (up/down/destroy) as copies scaffolded from the flake template rather than a shared CLI. A Client repo can then adjust its tasks freely, at the cost of updating copies by hand when the framework's tasks change.

Amended by ADR-0005 (2026-12-20): tasks are flake apps, not copies; one private repo may hold several Clients.
