# Tailnet policy

Every Sandbox with `access.tailscale` on (the default) joins the tailnet as a node tagged `tag:sandbox`. The policy below lets only the user reach those nodes, and lets Sandboxes reach nothing on the tailnet. Merge the snippet into your existing policy file in the Tailscale admin console. Replace `you@example.com` with your own login.

```hujson
{
  "tagOwners": {
    "tag:sandbox": ["you@example.com"],
  },
  "acls": [
    // Only the user reaches the SSH port of Sandboxes.
    {"action": "accept", "src": ["you@example.com"], "dst": ["tag:sandbox:22", "tag:sandbox:443"]},
  ],
  "ssh": [
    {
      "action": "accept",
      "src": ["you@example.com"],
      "dst": ["tag:sandbox"],
      "users": ["autogroup:nonroot"],
    },
  ],
}
```

Port 443 is Rex over Tailscale Serve, which needs MagicDNS and HTTPS certificates on (Admin console, DNS page); keep `you@example.com` as the only `src` of that rule, because anyone it admits can act as the Sandbox user through Rex.

There is deliberately no rule with `tag:sandbox` as the source. Because the `acls` array is present, Tailscale denies any traffic from a Sandbox that no rule allows.

## Bootstrap Secret: tagged auth key

The Bootstrap Secret is a Tailscale auth key. It must be:

- **reusable**: the same key serves every Sandbox and every re-join after a node was removed;
- **not ephemeral**: an ephemeral node is deleted while the Sandbox is stopped. The Sandbox keeps its node across `down` and `up`, and `destroy` logs it out; a tagged node is not deleted by that, so remove the machine in the admin console when `destroy` prints the hint;
- **preauthorized**: the Sandbox joins without manual approval;
- **tagged** `tag:sandbox`.

### Create the key

1. In the Tailscale admin console, open Settings, then Keys, then Generate auth key.
2. Set Reusable and Preauthorized on. Leave Ephemeral off.
3. Under Tags, select `tag:sandbox`.
4. Choose an expiry. The expiry only affects new joins (the first `up` of a Sandbox, or the first `up` after `destroy`), not restarts of an existing one. When the key expires, new joins fail until you generate a new key and store it under the same 1Password reference.
5. Copy the key. It is shown once.

### Store the key in 1Password

Create a 1Password item (for example in a vault named for the framework) and put the key in its `credential` field. Note the reference, `op://<vault>/<item>/credential`. The Client repository's `fnox.toml` points `TAILSCALE_AUTH_KEY` at this reference.

Check that the reference resolves without printing the key:

```sh
op read 'op://<vault>/<item>/credential' >/dev/null && echo ok
```

Do not commit the key, and do not paste it into any file in a repository.
