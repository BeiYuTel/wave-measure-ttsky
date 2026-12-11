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

## Run 48514317523 - failed at the same net after topology rebuild

- Branch commit: `58e743f19bf39a4eab279a1cc44879a3d06f42b9`
- RTL, directed and host tool tests passed.
- First detailed route reached 0 DRC and 0 antenna violations.
- After routed-parasitic `repair_design`, the repaired database still failed
  with `[GRT-0183] Net net639: heap underflow`.
- The full-global-route experiment was therefore necessary but not sufficient.
- Placement utilization reached 82.755%, and GPL reported that target density
  0.60 was too low for the available free area.
- Next single-variable experiment: set `PL_TARGET_DENSITY_PCT` from 60 to 70.
  No RTL or signoff constraint changes.

## Run 48517021156 - failed at the same net after density increase

- Branch commit: `5dc00015d8e1f7b876099feae769092de84a3c04`
- RTL, directed and host tool tests passed.
- `PL_TARGET_DENSITY_PCT=70` still produced
  `[GRT-0183] Net net639: heap underflow`.
- Density was therefore not the deciding cause.

### Re-scope decision

The first Stage A bundle exceeded the practical 2x2 routing margin. UART error
counters were removed from the first accepted hardware revision and moved back
to the deferred backlog. Identity, scratch, boot status and heartbeat remain.
No signoff threshold was changed.

## Run 48519672405 - reached final signoff but failed max slew

- Branch commit: `6796c1aa873400012d3e791504782d7ca57ae6ec`
- RTL, directed and host tool tests passed.
- Detailed routing completed and antenna checks reached zero.
- Final post-PnR STA reported five max-slew violations in each of
  `nom_ss_100C_1v60` and `max_ss_100C_1v60`.
- Max capacitance produced no violations; this is now a narrow slow-corner
  transition issue rather than a routing-topology crash.
- Next single-variable experiment: tighten the PnR process constraint
  `MAX_TRANSITION_CONSTRAINT` from 0.50 ns to 0.45 ns. The formal signoff limit
  remains 0.75 ns.

## Run 48524880201 - slew closed, one fanout remained

- Branch commit: `c9c44f58450890026952ad0923cec674ef7f5d9a`
- The 0.45 ns process constraint removed all final max-slew and max-cap
  violations at every signoff corner.
- Final signoff still reported one max-fanout violation in every corner.
- Next single-variable experiment: in the routed-parasitics repair pass only,
  tighten max fanout from the formal value 10 to 9. Formal signoff remains 10.

## Run 48528828632 - fanout closed, one slow-corner slew remained

- Branch commit: `b4576985a4ae173f36becbd39c2bcde2caef9047`
- Detailed-parasitic fanout target 9 removed all final fanout violations.
- Final signoff retained one max-slew violation only at
  `max_ss_100C_1v60`.
- Together with the previous run, the accepted region lies between repair
  fanout 9 and 10. Final boundary experiment: use 9.5, still stricter than the
  formal signoff limit 10.

## Run 48533178597 - 9.5 still left one slow-corner slew

- Branch commit: `bf5d27e041456b5e7002a96ccd2fdce5879902a4`
- Repair fanout 9.5 cleared all fanout violations but retained the same single
  max-slew violation at `max_ss_100C_1v60`.
- Numeric fanout search is now closed. The next experiment is structural:
  pipeline the register-read multiplexer into a 32-bit read-data register,
  removing the long `reg_addr -> UART response_data` combinational path. UART
  byte timing leaves the address stable for many clocks, so this does not
  change the external protocol.

## Run 48571591834 - read pipeline caused a new topology error

- Branch commit: `d2e8f6189100fff0021e37d2fc982d2df3fefd41`
- RTL and directed tests passed.
- The pipeline produced `RSZ-0073 fanout647/X not found in global routes`
  followed by
  `ODB-1200 Load pin '_3473_/D_N' is not connected to net 'net654'`.
- The pipeline was reverted. It is not an acceptable topology fix for this
  backend.
- The final-DRT step now contains diagnostic-only OpenSTA reporting wrapped in
  `catch`, using final routed parasitics when available. The next run is for
  object identification, not for claiming signoff.

## Run 48600992843 - signoff-limit object report

- Branch commit: `a26d809cbca0176f787812c84dc1f9c19d97bb46`
- `report_check_types -max_slew -max_fanout -violators` worked.
- `report_constraint` does not exist in this pinned OpenSTA build.
- At formal limits `0.75 ns / 0.20 pF / fanout 10`, the slow corner reported
  this transition chain:

```text
_4085_/B1       0.81 vs 0.75
fanout142/A     0.81 vs 0.75
fanout140/A     0.81 vs 0.75
_3850_/Y        0.81 vs 0.75
wire645/A       0.75 vs 0.75
fanout99/A      0.75 vs 0.75
load_slew646/X  0.75 vs 0.75
```

- Next experiment: collect the unique nets attached to these pins and run
  `rsz::repair_net_cmd` only on those nets, followed by legalization, full GRT
  and final DRT. This is a targeted experiment; the known pin names are valid
  because RTL topology is unchanged from the diagnostic run.
