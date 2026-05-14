# Transport Interface Contract

**Feature**: 001-personal-pipeline-inference  
**Principle**: Transport MUST be interchangeable without changing inference behavior.

## Transport Targets

### 1. Localhost

```
address: "127.0.0.1"
port: <worker_port>
```

**Setup**: None. Workers listen on localhost gRPC ports.

**YAML example**:
```yaml
workers:
  - id: w0
    address: "127.0.0.1"
    port: 5530
    ...
```

### 2. ngrok TCP

```
address: "<ngrok_public_host>"
port: <ngrok_public_port>
```

**Setup**:
```bash
# On the machine running the worker to expose:
ngrok tcp <local_port>
# ngrok prints: Forwarding tcp://0.tcp.ngrok.io:XXXXX -> localhost:<local_port>
```

**YAML example**:
```yaml
workers:
  - id: w0
    address: "127.0.0.1"
    port: 5530
    ...
  - id: w1
    address: "0.tcp.ngrok.io"
    port: 12345    # from ngrok output
    ...
```

**Constraints**:
- Only the gRPC port is tunneled. No SSH, HTTP, or shell access.
- ngrok auth token must NOT appear in logs, YAML files, or terminal output.
- The ngrok public host and port are the only transport-identifying fields in the YAML.

### 3. Future: Cloudflare Tunnel (deferred)

Not in scope for this feature. May be considered later only if `cloudflared` supports the required gRPC transport mode (HTTP/2 with h2c or TLS ALPN).

## Transport Abstraction Rule

The same `client.py --config <yaml>` invocation works for localhost, ngrok TCP, and future transports. The only change is the `address` and `port` fields in the YAML:

```
ClusterConfig
├── model: {id, hidden_size, num_blocks, wire_dtype}
├── workers:
│   ├── WorkerConfig {id, address, port, layer_range, sub_gguf_path, mode}
│   └── ...
```

The client:
1. Reads `address:port` from YAML
2. Opens gRPC channel to `address:port`
3. Calls `Info` RPC to validate worker identity
4. Executes the chain

No code changes in `client.py`, `worker.py`, or the daemon are needed to switch transports. gRPC handles TCP connection establishment identically regardless of whether the IP is localhost or a tunnel endpoint.

## Transport Test Protocol

For each transport target, run this exact test:

1. **Localhost baseline**: Run 2-worker chain on localhost → record `selected_token_id`
2. **Transport variant**: Change one worker's `address:port` to the tunnel endpoint → run same chain
3. **Compare**: `remote_selected_token_id == localhost_selected_token_id`
4. **Document**: Save full terminal output to `docs/terminal-execution/` with transport type in filename

**Pass condition**: Token match AND no transport-level errors masking inference errors.

**Fail conditions** (must be reported separately from inference failures):
- gRPC connection refused / timeout → Transport failure
- gRPC error with status `UNAVAILABLE` / `DEADLINE_EXCEEDED` → Transport failure
- Token mismatch with clean localhost → Inference failure (not transport)
- Token match after transport hiccup (retry) → Transport pass (with note about retry)

## Security Boundaries

| What | Exposed? | Constraint |
|------|----------|------------|
| gRPC port | Yes | Only the minimum RPCs (Info, Forward) |
| Shell access | NEVER | No SSH or remote exec tunneling |
| File system | NEVER | No file-serving endpoints |
| ngrok web UI | No | Only TCP tunnel, no HTTP inspection |
| Auth tokens | NEVER | Provided manually in private env, never in logs |

## Connectivity Validation

Before running inference, validate each worker is reachable:

```bash
python scripts/validate_cluster.py --config scripts/cluster.yaml
```

This calls `Info` on every worker at their configured `address:port`. A successful validation means:
- The gRPC channel opened
- The worker responded with valid layer range and hidden_size
- The partition is contiguous

Exit codes:
- 0: All workers reachable, partition valid
- 1: YAML schema error
- 2: One or more workers unreachable (transport issue)
- 3: Workers reachable but partition invalid (config issue)
