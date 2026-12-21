# Virtual Sandbox

Isolated virtual machines in which AI agents do work for a Client, defined once and runnable either locally or in the cloud.

## Language

**Client**:
A customer organization the user does work for. Each Client's files and credentials are kept apart from every other Client's.
_Avoid_: customer, tenant, project

**Sandbox**:
A named, isolated machine definition for one Client's agentic work: its tooling, its access, and its agent. One running Sandbox is one VM.
_Avoid_: VM config, environment, box

**Base**:
The configuration shared by every Sandbox, regardless of Client or where it runs.
_Avoid_: main config, common, core

**Target**:
The place a Sandbox runs (a local microVM or a cloud VM), carrying only what that runtime requires and never tooling or access decisions.
_Avoid_: platform, backend, provider

**Workspace**:
The Client's working files a Sandbox operates on. It is the only state that matters across a reboot. Logins are gone after each restart.
_Avoid_: data dir, home, volume

**Tool Cache**:
Downloaded tools and agents kept between boots of one Sandbox only to save time. It holds no user credentials, only the Sandbox's own tailnet node identity (so the Sandbox keeps its hostname and address across restarts). It can always be thrown away: the next start joins as a new node with the Bootstrap Secret.
_Avoid_: state volume, persistent home

**Bootstrap Secret**:
A credential a Sandbox needs before anyone can log into it, such as its network join key. It is the only credential delivered automatically. All others come from interactive logins. A Sandbox that does not join the tailnet has none; the Bootstrap share then carries only the SSH public key.
_Avoid_: seed, initial secret
