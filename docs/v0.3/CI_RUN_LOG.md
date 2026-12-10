# v0.3 CI run log

## Run 48511260019 - failed before signoff

- Branch commit: `c85ccc6720b89c8f931e4a279fc6df369e338e79`
- RTL tests: 14/14 passed
- Directed self-test tests: 7/7 passed
- Host tool tests: passed
- GDS job: failed in `Backend.DetailedRoutingDRVClosure`
- precheck, gate-level and viewer: skipped because they depend on GDS

### First actionable error

```text
[INFO RSZ-0034] Found 394 slew violations.
[INFO RSZ-0035] Found 1 fanout violations.
[WARNING RSZ-0073] driver pin fanout635/X not found in global routes
[WARNING RSZ-0073] driver pin fanout638/X not found in global routes
[WARNING RSZ-0073] driver pin fanout639/X not found in global routes
[ERROR GRT-0183] Net net639: heap underflow during 3D maze routing.
```

The first detailed route, extraction and antenna repair completed. The failure
occurred after `repair_design` modified net topology and the script tried to
finish a pre-existing incremental global-routing transaction.

### Classification and response

- Classification: backend topology state, not a timing-signoff relaxation.
- RTL and signoff limits remain unchanged.
- `detailed_routing_repair.tcl` will rebuild the complete global-routing
  topology after data and clock repairs instead of ending a stale incremental
  transaction.
- The next run must be treated as a new experiment with its own SHA and run ID.

This run is not an accepted signoff candidate and no artifact from it may be
mixed with a later successful run.
