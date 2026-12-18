# An example Sandbox for Example Corp. Copy it to add a Sandbox. The fields are
# the arguments of lib.mkSandbox, the framework function that builds the Sandbox.
{
  # The Sandbox name, letters, digits, `_` or `-`, starting with a letter or digit.
  # The guest hostname is `sandbox-<name>`. `up` also names the state folder and
  # the SSH config file after it.
  name = "example";

  # Sizes for the VM.
  #   vcpu: virtual CPUs.
  #   memoryGiB: guest memory in GiB.
  #   diskGiB: size of the Tool Cache in GiB. It holds the mise installs and the
  #   Tailscale state. `up` creates the Tool Cache image once, so a new size needs
  #   `destroy` first.
  resources = {
    vcpu = 2;
    memoryGiB = 4;
    diskGiB = 20;
  };

  # The Workspace: a folder on the Mac, shared into the guest at /workspace.
  # `up` checks that it exists and is an absolute path.
  workspace.localPath = "/Users/you/Clients/example-corp";

  # Tools that mise installs in the guest, as tool name = version, for example
  # `{ claude = "latest"; node = "22"; }`. They install on first use. An entry
  # named `claude` replaces the default `claude = "latest"`.
  agents = { };
}
