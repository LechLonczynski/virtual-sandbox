# Maps a Sandbox's abstract `resources` (vcpu, memoryGiB, diskGiB) to the values
# each Target needs. Nix in IaC terms: a plain function, like a Terraform local
# that converts one variable into another form.
#
# Who reads it: framework maintainers. Clients set `resources` in their Sandbox
# file and never edit this file.
{
  # HOW-TO: change how resources map to VM settings
  #   The microvm mapper turns memoryGiB into MiB and sets the Tool Cache size
  #   from diskGiB.
  microvm = resources: {
    vcpu = resources.vcpu;
    mem = resources.memoryGiB * 1024;
    toolCacheSizeGiB = resources.diskGiB;
  };
}
