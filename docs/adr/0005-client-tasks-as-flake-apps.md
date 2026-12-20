# Client tasks as framework flake apps

Client repositories run the Sandbox tasks (`up`, `down`, `destroy`, `status`) as flake apps that the framework exports, not as copies scaffolded from the template. The tasks live in the framework's `tasks/` folder and are packaged as one derivation, `client-tasks`. A Client's `mise.toml` calls `nix run` on its own flake, which re-exports the apps, so the tasks change only when `flake.lock` moves to a newer framework revision. A private Client repository may hold several Clients, each in a folder under `sandboxes/<client>/`, and its flake discovers every Sandbox file in them.

Symbolic links from a Client repository to the framework's files were tested and rejected: pure evaluation refuses an absolute path outside the flake, and Nix does not see an untracked link.
