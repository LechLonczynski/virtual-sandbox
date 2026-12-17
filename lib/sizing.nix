{
  microvm = resources: {
    vcpu = resources.vcpu;
    mem = resources.memoryGiB * 1024;
    toolCacheSizeGiB = resources.diskGiB;
  };
}
