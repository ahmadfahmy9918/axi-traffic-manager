# AXI4 Traffic Manager

A three-port AXI4 arbiter for a shared memory port. It has runtime-programmable arbitration, starvation-preventing aging, per-port outstanding-transaction limits, QoS override and hardware performance counters. Written in SystemVerilog and integrated on a Zynq-7000 (Digilent Zybo Z7-20, `xc7z020clg400-1`) with Vivado 2025.2.

| | |
|---|---|
| **Interfaces** | 3 × AXI4 slave in, 1 × AXI4 master out, 1 × AXI4-Lite control/status (CSR) slave. 64-bit data, 32-bit address, 6-bit IDs |
| **Clock** | **142.857 MHz** in the full routed system (WNS +0.024 ns, WHS +0.015 ns). Standalone Fmax is **133.3 MHz**, with 30 % of every period reserved for the neighbouring IP on each port. The original closed at 50 MHz |
| **Area** | **2,082 LUTs** (370 used as distributed RAM), **2,906 FFs**, 0 BRAM, 0 DSP: 75 % fewer LUTs and 85 % fewer flip-flops than the original |
| **Control** | Fixed-priority or round-robin arbitration (set separately for reads and writes), aging, per-port read/write caps, QoS pass-through/override, 72 memory-mapped registers |
| **Verification** | 12 self-checking testbenches, 607 checks and AXI stability assertions. All pass in Vivado's simulator (XSIM) and in Verilator |

The design began as my M.Eng. project, *Design and Evaluation of a Runtime-Tunable AXI4 Traffic Manager for Memory Contention Control* (Toronto Metropolitan University, 2026). That version worked and was characterised on hardware, but it only closed timing at 50 MHz. This revision is about timing closure. It covers:
- why the original design was slow and large;
- the three rounds of changes that brought it to 142.857 MHz;
- what those changes cost in latency and behaviour.

---

## Contents

1. [System context](#1-system-context)
2. [Microarchitecture](#2-microarchitecture)
3. [Arbitration, aging and QoS control](#3-arbitration-aging-and-qos-control)
4. [Register map](#4-register-map)
5. [Timing closure: 50 MHz to 142.857 MHz](#5-timing-closure-50-mhz-to-142857-mhz)
6. [Results: utilization and timing](#6-results-utilization-and-timing)
7. [Verification status](#7-verification-status)
8. [Known limitations](#8-known-limitations)
9. [Roadmap](#9-roadmap)
10. [Repository layout and rebuilding](#10-repository-layout-and-rebuilding)

---

## 1. System context

Three AMD AXI Traffic Generators stand in for three classes of bus master. They compete for the Zynq's DDR through one high-performance port (HP0):

| Port | Traffic class | Burst size |
|---|---|---|
| P0 | latency-sensitive | 8 B |
| P1 | throughput-oriented | 128 B |
| P2 | background | 32 B |

The ARM cores configure the generators and the traffic manager over general-purpose port GP0.

```mermaid
flowchart LR
    PS["Zynq PS7<br/>ARM + DDR controller"]
    SC1["smartconnect_1<br/>control interconnect"]
    TG0["Traffic Gen 0<br/>(P0)"]
    TG1["Traffic Gen 1<br/>(P1)"]
    TG2["Traffic Gen 2<br/>(P2)"]
    ATM["AXI Traffic Manager<br/>(this IP)"]
    SC0["smartconnect_0<br/>AXI4 to AXI3"]
    DDR[("DDR3L")]

    PS -- "M_AXI_GP0" --> SC1
    SC1 -- "AXI-Lite" --> TG0
    SC1 -- "AXI-Lite" --> TG1
    SC1 -- "AXI-Lite" --> TG2
    SC1 -- "s_axil_ctrl" --> ATM
    TG0 -- "s_axi_in0" --> ATM
    TG1 -- "s_axi_in1" --> ATM
    TG2 -- "s_axi_in2" --> ATM
    ATM -- "m_axi_out" --> SC0
    SC0 -- "S_AXI_HP0" --> PS
    PS --- DDR
```

The whole system runs on one clock, `FCLK_CLK0`, which is now set to 142.857 MHz.

---

## 2. Microarchitecture

**Request and write-data path** (all three ingress ports share one arbiter per direction):

```mermaid
flowchart LR
    subgraph IN["Ingress port (x3)"]
        direction TB
        HOLD["AW / AR holding registers<br/>1 entry each"]
        WFIFO["W FIFO<br/>64 beats x 73 b, LUTRAM"]
    end

    ARB["AW + AR arbiters<br/>fixed / round-robin<br/>+ aging"]
    ADM["Admission control<br/>outstanding caps"]
    QOS["QoS mapper"]
    MUX["Egress mux<br/>valid gating"]
    WST["W steering FSM"]

    subgraph SL["Egress register slices"]
        direction TB
        SAW["AW slice"]
        SAR["AR slice"]
        SW["W slice"]
    end

    OUT(["m_axi_out"])
    CSR["AXI-Lite CSR bank"]
    PERF["Perf counters"]

    HOLD --> ARB --> ADM --> MUX
    ARB --> QOS --> MUX
    MUX --> SAW --> OUT
    MUX --> SAR --> OUT
    MUX -- "aw_issue" --> WST
    WFIFO --> WST --> SW --> OUT
    MUX -- "issue events" --> PERF
    CSR -. "config" .-> ARB
    PERF -. "status" .-> CSR
```

**Response path:**

```mermaid
flowchart LR
    OUT(["m_axi_out<br/>B / R"])
    SB_B["B slice"]
    SR["R slice"]
    SB["Response scoreboard<br/>ID to port / length / timestamp<br/>LUTRAM"]
    PORTS(["s_axi_in0..2<br/>B / R"])
    ADM["Admission control"]
    PIPE["Stats pipeline<br/>1 cycle"]
    PERF["Perf counters"]

    OUT --> SB_B --> SB
    OUT --> SR --> SB
    SB -- "route by ID" --> PORTS
    SB -- "completion" --> ADM
    SB -- "latency, length" --> PIPE --> PERF
```

### Request path, one transaction

1. **Ingress port** (`atm_ingress_port`, one per master)
   - Captures each AW/AR request into a one-entry holding register and tags it with its source port. `AxREADY` is the inverse of "register occupied".
   - Write data goes into a 64-beat FIFO, 73 bits wide (64 data + 8 strobe + 1 last). The FIFO is inferred as distributed RAM (LUTRAM).
2. **Arbiters** (`atm_aw_arbiter`, `atm_ar_arbiter`)
   - Each cycle, each arbiter picks one winner among ports that are requesting and enabled. Section 3 covers how.
3. **Admission control** (`atm_admission_ctrl`)
   - Blocks the winner if its port already has its cap's worth of outstanding transactions in that direction.
4. **QoS mapper** (`atm_qos_mapper`)
   - Forwards the master's `AxQOS` unchanged, or replaces it with a per-port value set in software.
5. **Egress mux** (`atm_egress_mux`)
   - Drives the request toward the egress slice. It gates `AxVALID` with: the grant, admission, the global enable bit, and (for writes) W-steering availability.
   - When the slice accepts, that handshake is the **issue** event. It clears the port's holding register and updates the arbiter, the admission counters and W steering.
   - The source port travels through the slice with the request, so the scoreboard can be written from the handshake on `m_axi_out` instead (item 8).
6. **W steering** (`atm_wdata_steer`)
   - On a write issue, it locks the W channel to the winning port for `AWLEN+1` beats and streams that port's FIFO out.
   - A new AW is issued only once the W channel is idle. W data therefore always follows AW order, and no write interleaving logic is needed.
7. **Egress register slices** (`atm_reg_slice` × 5, new in this revision)
   - A two-entry skid buffer on every egress channel, so every `m_axi_out_*` signal comes straight from a flip-flop. Section 5 explains why.
8. **Response scoreboard** (`atm_resp_scoreboard`)
   - Three 64-entry tables per direction record, against the transaction's AXI ID: the owning port, the burst length and the issue timestamp. All six tables are LUTRAM.
   - The tables are written one cycle after the AR/AW handshake on `m_axi_out`, from a register that captures it. That keeps SmartConnect's `ARREADY`/`AWREADY` off the LUTRAM write enables. It is still early enough: the fastest legal response reaches the lookup two cycles after the handshake (one cycle on the bus, one in the R/B slice).
   - Returning `RID`/`BID` index those tables to route the response to its owner and to take `RREADY`/`BREADY` from that port.
   - It also produces a completion pulse, a latency sample and the burst length for the counters.
9. **Performance counters** (`atm_perf_counters`)
   - Accumulate per-port statistics one cycle behind the datapath (see section 5.3).
   - They count only while the experiment window, opened and closed through the CSR, is active.

### Performance counters (per port unless noted)

| Counter | Meaning |
|---|---|
| `ISSUED_RD/WR` | AR/AW transactions issued |
| `COMP_RD/WR` | Completions: `RLAST` handshake, or B handshake |
| `BYTES_RD/WR` | `(len+1) × 8` bytes added per completion. This assumes full 64-bit beats |
| `STALL_ARB` | Cycles the port was requesting but not granted |
| `STALL_ADMIT` | Cycles the port was granted but blocked by its cap |
| `LAT_SUM`, `LAT_MAX` | Read latency in cycles, sum and maximum: from the AR handshake to the `RLAST` handshake, both on `m_axi_out`. Time a request spends inside this IP is excluded |
| `LAT_BIN0..3` | Read-latency histogram: ≤ 4, 5–16, 17–64, ≥ 65 cycles |
| `GLOBAL_CYCLE` | Free-running 64-bit cycle counter (one global counter) |

All counters are 32 bits and wrap around.

---

## 3. Arbitration, aging and QoS control

Reads and writes have separate arbiters with the same structure. Each cycle:

```
eligible[i] = request_valid[i] & ENABLE_MASK[i]

winner = aged port with the lowest index         if any eligible port is aged
       = first eligible port in priority order   if mode = 0 (fixed priority)
       = first eligible port after last winner   if mode = 1 (round-robin)
```

### Base policy

- **Mode:** `ARB_MODE[0]` sets the read arbiter's mode and `ARB_MODE[1]` the write arbiter's, so reads can run round-robin while writes use fixed priority.
- **Fixed-priority order:** `PRIORITY_CFG` chooses one of three preset orders, shared by both arbiters.

  | `PRIORITY_CFG` | Order |
  |---|---|
  | 0 (default) | P0 > P1 > P2 |
  | 1 | P0 > P2 > P1 |
  | 2 | P1 > P0 > P2 |
  | other | same as 0 |

- **Round-robin:** the arbiter remembers the last port granted. That pointer updates only when a grant actually **issues**, not merely when a port is selected. A port held back by admission control therefore doesn't lose its turn.

### Aging (prevents starvation)

Fixed priority can starve low-priority ports indefinitely. Aging puts a time limit on that:

- Each port has a 16-bit saturating **wait counter**. It increases every cycle the port is eligible but not being served, and resets when the port's request issues or when the port stops requesting.
- When the counter reaches `AGING_THRESH`, the port is marked **aged**. Aged ports outrank every non-aged port, whatever the mode; if several are aged, the lowest index wins.
- `AGING_THRESH = 0` turns aging off. Writes above `0xFFFF` are clamped.
- The threshold comparison is registered, so the boost starts one cycle after the threshold is crossed (in effect the threshold is the programmed value + 1). The registered flag is ANDed with the port's current request, so a port that was just granted can't win again on its stale flag.

### Admission control (outstanding caps)

- Each port has a read cap and a write cap (`RD_CAP_n`, `WR_CAP_n`), each with an 8-bit outstanding counter. The counter goes up on issue and down on completion; if both happen in the same cycle it stays the same.
- The arbiter's winner may issue only if its count is below its cap.
- For timing, each port's `count < cap` test is computed in parallel and the result is then selected by the grant index. The original multiplexed the counters first and then did one 32-bit compare after the arbiter.
- Caps reset to 255 (effectively unlimited) and are clamped to 255 when written. A cap of 0 blocks the port in that direction.
- Cycles in which the winner was blocked by its cap are counted in `STALL_ADMIT`.

### QoS

- By default the master's `AxQOS` passes through unchanged.
- Setting `QOS_CTRL[0]` replaces it with the per-port values in `ARQOS_n` / `AWQOS_n`.
- On this platform the effect can only be seen on the interface: the Zynq HP ports ignore `AxQOS`. Software uses the caps and arbitration settings to shape traffic.

### Global controls

- **`CONTROL[0]` (enable)** gates all issue. It resets to 0, so software must set it before any traffic flows.
- **`CONTROL[1]` (soft reset)** clears the admission counters and the W-steering state.
- **`CONTROL[2]` / `CONTROL[3]`** open and close the counting window. It is open after reset.

---

## 4. Register map

AXI4-Lite with a 12-bit address and 32-bit registers. One read and one write can be outstanding at a time; every response is OKAY. Writes always update the full 32-bit word (`WSTRB` is ignored). Unmapped reads return `0xDEADBEEF`.

| Offset | Name | Access | Description |
|---|---|---|---|
| `0x000` | `CONTROL` | RW | [0] enable · [1] soft reset (pulse) · [2] window start (pulse) · [3] window stop (pulse) |
| `0x004` | `ARB_MODE` | RW | [0] read arbiter mode · [1] write arbiter mode (0 = fixed, 1 = round-robin) |
| `0x008` | `ENABLE_MASK` | RW | [2:0] ports allowed to arbitrate (reset `0b111`) |
| `0x00C` | `PRIORITY_CFG` | RW | [2:0] fixed-priority order (see section 3) |
| `0x010` | `QOS_CTRL` | RW | [0] QoS override enable |
| `0x020`–`0x028` | `RD_CAP_0..2` | RW | Per-port read cap, clamped to 255 (reset 255) |
| `0x02C`–`0x034` | `WR_CAP_0..2` | RW | Per-port write cap, clamped to 255 (reset 255) |
| `0x040`–`0x048` | `ARQOS_0..2` | RW | [3:0] per-port ARQOS override value |
| `0x04C`–`0x054` | `AWQOS_0..2` | RW | [3:0] per-port AWQOS override value |
| `0x060` | `COUNTER_CTRL` | W | [0] clear all counters (pulse) · [1] snapshot (reserved) |
| `0x064` | `DEBUG_CTRL` | – | Reserved |
| `0x068` | `AGING_THRESH` | RW | Aging threshold in cycles, 0 = off, clamped to `0xFFFF` |
| `0x080` | `STATUS_FLAGS` | R | Reserved (reads 0) |
| `0x084`–`0x08C` | `RD_OUTSTANDING_0..2` | R | Current outstanding reads per port |
| `0x090`–`0x098` | `WR_OUTSTANDING_0..2` | R | Current outstanding writes per port |
| `0x09C` | `CURR_WINNERS` | R | [1:0] current read winner · [5:4] current write winner |
| `0x100`–`0x114` | `ISSUED_RD_0..2`, `ISSUED_WR_0..2` | R | Issue counts |
| `0x118`–`0x12C` | `COMP_RD_0..2`, `COMP_WR_0..2` | R | Completion counts |
| `0x130`–`0x144` | `BYTES_RD_0..2`, `BYTES_WR_0..2` | R | Byte counts |
| `0x148`–`0x15C` | `STALL_ARB_0..2`, `STALL_ADMIT_0..2` | R | Stall-cycle counts |
| `0x160`–`0x174` | `LAT_SUM_0..2`, `LAT_MAX_0..2` | R | Read latency sum / maximum (cycles) |
| `0x178` / `0x17C` | `GLOBAL_CYCLE_LO/HI` | R | 64-bit cycle counter |
| `0x200`–`0x22C` | `LAT_BIN0..3_0..2` | R | Read-latency histogram, by bin then by port |

---

## 5. Timing closure: 50 MHz to 142.857 MHz

### 5.1 What limited the original design

In the original 50 MHz build:
- Worst setup path: **17.88 ns through 27 logic levels** (slack +1.753 ns, so Fmax ≈ 54.8 MHz).
- This IP took **8,346 LUTs, 19,995 flip-flops and 6,486 slices**, which is about half of the device's slices.

The worst path went through the whole grant decision in one cycle:

```
aging_thresh (CSR) → 32-bit aging compare → winner select → metadata mux
   → 32-bit cap compare → ARVALID → issue → 32-bit outstanding-counter increment
```

Three problems made this worse:

| Problem | Effect |
|---|---|
| **Memories built from flip-flops.** The W FIFOs and the scoreboard tables were written inside always-blocks that also had a reset. Vivado can't build distributed RAM with a reset on the storage, so it used flip-flops. | 3 × 64 × 73 b + 2 × 64 × 42 b ≈ 19.4 k flip-flops, read through large multiplexers (2,213 F7 + 1,020 F8 muxes) |
| **Asynchronous reset everywhere.** One reset net reached 3,398 loads. | Large recovery/removal timing load, 457 control sets, and little freedom in placement |
| **32-bit counters on the critical path.** The outstanding and wait counters are compared in the same cycle as the grant. | Long carry chains on the slowest path |

### 5.2 Round 1: area and reset (same function, same cycle timing)

| Change | Why |
|---|---|
| Write to the W FIFO and scoreboard tables from always-blocks with no reset, marked `(* ram_style = "distributed" *)`. The tables get power-up values in their declarations. | Lets Vivado infer LUTRAM. This removed about 17.8 k flip-flops and the large read multiplexers. |
| Make all resets synchronous, driven from one locally registered reset with `(* max_fanout = 200 *)`. | Removes recovery/removal checks, lets Vivado copy the reset driver near its loads, and reduces control sets from 457 to 85 (following UG949's reset guidance). |
| Make the counter-clear synchronous. | `clear_counters` had been ORed into the asynchronous reset, which turns a register-driven pulse into an untimed, glitch-prone reset. |
| Narrow the outstanding counters to 8 bits and the wait counters to 16 bits (saturating). The CSR clamps writes to match. | Shorter carry chains. Nothing useful needed the extra width. |
| Compute each port's cap check first, then select by grant index. | Takes the 32-bit comparison out from behind the arbiter. |
| Add a missing `else` in the read arbiter. | The aging and base-policy searches had been chained in series, rather than built as alternatives. |

**Result:**

| Clock | LUTs | LUTRAM | Flip-flops |
|---|---|---|---|
| 50 MHz | 2,019 | 370 | 2,150 |
| 100 MHz | 2,031 | 370 | 2,158 |

The system's worst slack at 50 MHz went to +4.534 ns, and that path was in another IP. The same RTL then **closed at 100 MHz with the whole system clean** (WNS +0.252 ns).

### 5.3 Round 2: pipelining, valid/ready register slices (to 142.857 MHz)

At 100 MHz, the remaining paths that would fail at 7 ns were:

| Path | Delay / levels |
|---|---|
| SmartConnect R decode → `RID` → start-time LUTRAM → 32-bit latency subtract → histogram bin → counter enable | 9.35 ns, 10 levels |
| `aging_thresh` → aging compare → winner → admission → `ARVALID` → issue → wait-counter reset | 8.34 ns, 9 levels |
| W FIFO read → SmartConnect's protocol converter → `WREADY` → FIFO pop → occupancy counter | 8.15 ns |

Three changes fixed them:

| Change | What it cut | Cost |
|---|---|---|
| **Register the aging comparison** (`aged_q`) | The 16-bit comparison is out of the grant → issue loop | The boost starts 1 cycle later |
| **One-cycle stats pipeline** in front of the perf counters. Admission control still sees completions immediately. | Latency subtract and histogram decode no longer follow the response lookup in the same cycle | Counters update 1 cycle late |
| **Valid/ready register slices on all five egress channels**: a 2-entry skid buffer with registered `valid`, `data` and `ready` | Every `m_axi_out_*` comes from a flop. The W loop and the `RID` → owner lookup → `RREADY` path are broken at the IP boundary | +1 cycle per channel |

The slices also **fixed an AXI protocol violation.** In the original, `ARVALID`/`AWVALID` and their payload came straight from the arbiter. If a higher-priority port started requesting while the egress was stalled, the address could change while `VALID` was high. That breaks the AXI rule that once `VALID` is asserted it, and its payload, must stay stable until the handshake (AMBA AXI spec, section A3.2.1). The directed tests never exercised this case. With the slices, a stalled request stays fixed until it is accepted.

**Result at 142.857 MHz:**
- This IP: 2,071 LUTs, 2,864 flip-flops. The slices, stats pipeline and aging register added 706 flip-flops and 40 LUTs.
- Worst path ending in this IP: **+0.100 ns**. That path is now the AXI-Lite register read: SmartConnect's read address fans out to 221 loads, then goes through the 64-way read multiplexer.

### 5.4 Worst path ending in this IP, by build

| Build | Clock | Worst path into the IP | Delay | Levels | Slack |
|---|---|---|---|---|---|
| Original | 50 MHz | aging threshold → grant → admission → `ARVALID` → 32-bit outstanding counter | 17.88 ns | 27 | +1.753 ns |
| Round 1 | 100 MHz | SmartConnect R decode → LUTRAM lookup → latency subtract → histogram counter | 9.35 ns | 10 | +0.252 ns |
| Round 2 | 142.857 MHz | SmartConnect read address → CSR read multiplexer → `RDATA` register | 6.81 ns | 5 | +0.100 ns |
| Latency fix (5.5) | 142.857 MHz | `ENABLE_MASK` register → AW grant → granted `AWLEN` → `+1` adder → W-steering beat counter | 6.45 ns | 6 | +0.029 ns |

### 5.5 How interface timing changed (for integration and verification)

| Item | Original | Now |
|---|---|---|
| AR→R and AW→B round trip through the IP | – | +2 cycles (one slice each way); full throughput is kept |
| Measured read latency | Bus latency | Bus latency, exactly. The timestamp is taken one cycle after the AR handshake on `m_axi_out`, and the completion one cycle after the `RLAST` handshake (when it leaves the R slice). The two offsets cancel |
| Aging boost | At the threshold | At threshold + 1 cycle |
| Perf counters | Same cycle | 1 cycle late. A completion in the same cycle as a counter clear is now counted after the clear |
| Outstanding counter decrements | On the bus handshake | 1 cycle later, after the response leaves the B/R slice. This can only under-admit, never over-admit |
| `ARVALID`/`AWVALID`, payload, `RREADY`/`BREADY` | Combinational | Registered |
| Scoreboard table write | At issue | One cycle after the AR/AW handshake on `m_axi_out` |

The first pipelined version stamped the request when it entered the AR slice. Under `ARREADY` backpressure, the time it waited in the slice was then counted as memory latency: with a 3-cycle stall and a 10-cycle bus latency, `LAT_MAX` read 14. Writing the tables from the egress handshake (the scoreboard row above) made the count exactly the bus latency, the same definition as the original. It costs 42 flip-flops: the source port in each AR/AW slice, and the registered handshake with its ID, length and port.

### 5.6 Bring-up note: a build where half the IP disappeared

The first 142.857 MHz build showed **+0.625 ns** slack on this IP. But the IP was *smaller* than at 100 MHz: 920 LUTs and 1,479 flip-flops, with only one of the three W FIFOs left.

The cause was a register slice missing its `assign s_ready = !skid_valid;` line. Synthesis tied the undriven `s_ready` to 0, so no request could ever issue. It then removed everything that depended on issue: the scoreboard tables, two of the three W FIFOs, and half of every slice. A separate edit had also deleted both arbiters' wait-counter blocks, which quietly disabled aging.

Both were found from the **per-module utilization report** and confirmed with `slang`'s undriven-signal checks. Now, before reading any timing numbers, I check the size of each module against what I expect it to be.

---

## 6. Results: utilization and timing

All numbers come from Vivado 2025.2 on `xc7z020clg400-1` (speed grade -1), after place and route. There are two kinds:
- **In the full system:** the block design of section 1, with the traffic generators, SmartConnects and PS7. This is what runs on the board.
- **Standalone (out-of-context):** this IP implemented by itself, with its neighbours modelled by I/O delays. This gives an Fmax that doesn't depend on the rest of the design.

The raw reports are in [`docs/reports/`](docs/reports). `scripts/impl_reports.tcl` produces the in-system set and `scripts/ooc_build.tcl` the standalone sweep.

### This IP at 142.857 MHz (full system)

| Resource | Used | Of device |
|---|---|---|
| Slice LUTs | **2,082** | 3.91 % |
| – as logic | 1,712 | |
| – as distributed RAM (LUTRAM) | 370 | |
| Flip-flops | **2,906** | 2.73 % |
| Block RAM | **0** | |
| DSP | **0** | |
| F7 / F8 muxes | 41 / 0 | |
| Slices | 1,066 | 8.02 % |

### Timing at 142.857 MHz (7.000 ns, full system)

| Scope | Setup (worst / total negative slack) | Hold |
|---|---|---|
| Paths ending in this IP | **+0.029 ns** worst. All met | met |
| Full system | **+0.024 ns** / 0.000 ns (no failing endpoints) | +0.015 ns. All met |

- **Closed by enabling post-route physical optimisation** on top of Vivado's default implementation strategy (`set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]`). In the build before the section 5.5 change, the default flow without that step missed by −0.257 ns (TNS −1.039 ns, 10 endpoints), and every failure was inside Xilinx IP:
  - 8 inside the AXI Traffic Generators;
  - 2 on smartconnect_0's AXI4→AXI3 burst splitter going into the PS7 HP0 port.

  Post-route physical optimisation recovered that without any RTL or block-design change, and left this IP's own paths and utilization unchanged.
- **There is almost no margin at the system level.** The tightest path is still smartconnect_0's AXI4→AXI3 burst splitter into PS7 `SAXIHP0AWSIZE`: +0.024 ns now, +0.001 ns in the previous build. It is entirely inside Xilinx IP, so it moves with placement, and a later change elsewhere could tip it negative. An AXI register slice in front of HP0 would give real margin (section 9).
- Reports: [`6_latency_fix_143mhz`](docs/reports/6_latency_fix_143mhz) (this build). The build before the section 5.5 change: [`4_pipelined_143mhz`](docs/reports/4_pipelined_143mhz) (default flow) and [`5_pipelined_143mhz_postroute_physopt`](docs/reports/5_pipelined_143mhz_postroute_physopt) (with post-route physical optimisation).
- **The worst path into this IP is now +0.029 ns** (+0.100 ns before the section 5.5 change). It runs from the `ENABLE_MASK` register through the AW arbiter's grant, selects the winner's `AWLEN`, adds 1 and loads W steering's beat counter: 6 logic levels, 74 % of the delay in routing. The section 5.5 registers are not on it. The logic on it is unchanged, so this is a placement shift. In the previous build, the worst issue-path endpoint was the admission counters, at +0.114 ns.
- The previous worst, the AXI-Lite register read, is now at +0.228 ns.
- At 7 ns, +0.029 ns means roughly 143 MHz for this IP in this placement, so it sits right at the clock target.

### Standalone (out-of-context) Fmax

`scripts/ooc_build.tcl` synthesises and implements the IP on its own, once per clock period, with [`constraints/atm_ooc.xdc`](constraints/atm_ooc.xdc):
- **Inputs** arrive 30 % of the period after the clock edge (2.1 ns at 7 ns), and **outputs** must be valid 30 % of the period before the next edge. The other 30 % on each side is left for the neighbouring IP.
- Inputs change no earlier than 1.8 ns after the ideal clock edge. That approximates the neighbouring register's clock insertion delay (about 1.4 ns) plus its clock-to-output (about 0.4 ns). With 0 ns, every input path showed a fictitious −1.4 ns hold violation.
- 0.1 ns of clock uncertainty is added on top of what Vivado models.

| Period | Target | Setup slack (worst / total) | Hold slack (worst) | LUTs (LUTRAM) | Flip-flops |
|---|---|---|---|---|---|
| 8.0 ns | 125.0 MHz | +0.284 / 0 ns | +0.036 ns | 2,069 (370) | 2,906 |
| **7.5 ns** | **133.3 MHz** | **+0.104 / 0 ns** | +0.057 ns | 2,073 (370) | 2,906 |
| 7.0 ns | 142.9 MHz | −0.206 / −0.606 ns | +0.034 ns | 2,070 (370) | 2,907 |

Raw results: [`docs/reports/ooc_sweep/`](docs/reports/ooc_sweep).

**Standalone Fmax: 133.3 MHz.** An earlier sweep of the same design without the section 5.5 change continued to 6.0 ns: setup slack got steadily worse (−0.503 ns at 6.5 ns, −0.835 ns at 6.0 ns) and hold stayed clean.

**What limits it is the response outputs, not the internal logic.**
- At 7 ns, every failing path starts at the R or B slice's `RID`/`BID` register. It reads the scoreboard's owner table (LUTRAM) and drives the per-port `s_axi_in*_rvalid`/`bvalid` outputs: about 3.2 ns of logic, plus the 2.1 ns output budget.
- The worst path that stays inside the IP has +0.417 ns at 7 ns (`ingress_enable_mask` → arbiter → wait-counter reset, 7 logic levels). The IP's internal logic alone would therefore run at roughly 150 MHz.
- The AXI-Lite read path, the in-system worst, has +0.585 ns standalone.
- In the full system, those response outputs drive the traffic generators directly and meet timing at 142.857 MHz. The standalone limit comes from reserving 30 % of the period for a neighbour that, in this system, needs less.
- The obvious fix is to look up the owner on the bus-side `RID`/`BID` *before* the R/B slices, and carry the destination port in the slice payload. Every `s_axi_in*_rvalid`/`bvalid` would then come from a register through one decode gate (section 9).

These path details come from the 7 ns report of the sweep before the section 5.5 change. That change only touches how the scoreboard tables are written, not the response lookup.

---

## 7. Verification status

**Original design (50 MHz):**
- a directed sanity testbench in Vivado's simulator (XSIM);
- on-hardware characterisation on the Zybo: 14 experiments, 140 data points and 15 self-checks, measuring latency, throughput, stall and admission effects.

**This revision: 12 self-checking testbenches, 607 checks, all passing** in two simulators, XSIM (Vivado 2025.2) and Verilator 5.

| Testbench | Checks | What it covers |
|---|---|---|
| `tb_axi_traffic_manager_top` | 86 | All three ports through the whole core, with a slave model behind `m_axi_out`. Routing of every response, AR stability while arbitration changes under backpressure, reordered responses, the read-latency counter against the measured bus latency, a response arriving one cycle after the AR handshake with a reused ID |
| `tb_atm_ingress_port` | 45 | AR/AW capture and hold, W FIFO order, full and empty, simultaneous push and pop |
| `tb_atm_ar_arbiter`, `tb_atm_aw_arbiter` | 45 each | Fixed priority, round robin, enable mask, aging boost exactly at threshold + 1 cycle |
| `tb_atm_admission_ctrl` | 43 | Per-port outstanding counts, caps, simultaneous issue and completion |
| `tb_atm_qos_mapper` | 18 | Pass-through and override per port |
| `tb_atm_egress_mux` | 63 | Valid gating by grant, admission, global enable and W steering; payload and issue decode |
| `tb_atm_wdata_steer` | 61 | W ownership, `WLAST` handling, 200 random bursts against a reference model |
| `tb_atm_resp_scoreboard` | 60 | Routing by ID, several IDs in flight, backpressure, simultaneous R and B, latency sample |
| `tb_atm_perf_counters` | 63 | Every counter, histogram bin edges, experiment window, clear |
| `tb_atm_axil_csr` | 55 | Reset values, every control and status register, write clamping, one-cycle command pulses, unmapped and read-only addresses |
| `tb_atm_reg_slice` | 23 | 1-cycle latency, skid fill/drain, registered `s_ready`, full throughput, 6,000 random beats against a reference queue |

How the testbenches are built:
- **Lint first.** The RTL is lint-clean in [`slang`](https://github.com/MikePopoloski/slang), with its undriven- and unused-signal analysis enabled.
- **Race-free stimulus.** All drives and checks happen 1 ns after the clock edge or at mid-cycle. Handshake loops sample `READY` before the edge. The same tests therefore give the same answer in XSIM and Verilator, which schedule events differently.
- **Assertions.** Concurrent SystemVerilog assertions on `m_axi_out` check the AXI rule that a valid request or write beat, and its payload, stays stable until accepted (AMBA AXI spec, section A3.2.1).
- **Tests are shown to catch bugs.** Each new check was run against a deliberately broken RTL version and had to fail: a slice that doesn't hold its payload, a combinational `s_ready`, an unregistered aging compare, the old `WLAST` handling in W steering, and a scoreboard written one cycle too late.

Running them: `scripts/run_xsim.sh` (Vivado's simulator) or `scripts/run_verilator.sh`. Each runs all 12, or the testbenches named as arguments, writes logs to `sim_out/`, and prints one result line per testbench.

**Not yet done:**
- the pipelined design has not been re-run on hardware (section 9);
- a UVM environment with AXI4 agents, a transaction-level scoreboard and functional coverage of arbitration mode × aging × admission × burst length.

---

## 8. Known limitations

- **AXI IDs are passed through unchanged.**
  - The scoreboard looks up responses by ID alone, so the three masters must use non-overlapping ID ranges.
  - If one port has several transactions outstanding with the **same** ID, responses still route correctly, but the latency sample is measured from the most recent issue with that ID.
- **One write burst on W at a time.** An AW waits until the previous burst's W beats have drained. This costs one idle cycle between back-to-back write bursts (about 6 % at 16-beat bursts) and stops AW from getting ahead of W.
- **Address intake rate.** A port's one-entry address holding register can't accept a new request in the same cycle it is released, so each port takes at most one new AW (or AR) every 2 cycles.
- **Soft reset while traffic is in flight.**
  - `CONTROL[1]` clears the outstanding counters, but responses still in flight arrive afterwards and decrement them.
  - An 8-bit counter at 0 then wraps to 255 and blocks the port until a hard reset.
  - Workaround: let traffic drain before a soft reset. A fix is planned.
- **CSR:** `WSTRB` is ignored; there is no snapshot/latch; only one read and one write can be outstanding.
- **Counters:** the byte counters assume full 64-bit beats. Latency statistics cover reads only.
- **Test setup:** each AXI Traffic Generator has at most 7 transactions outstanding. That limits how much of the admission-cap range the hardware experiments can reach.

---

## 9. Roadmap

- [x] Close full-system timing at 142.857 MHz. Done by enabling post-route physical optimisation: WNS +0.024 ns in the current build.
- [x] Update the directed testbenches for the pipelined design, make them race-free, and add tests for the register slice and AXI stability (section 7).
- [x] Measure read latency from the egress handshake, so it equals the bus latency (section 5.5).
- [x] Publish a standalone (out-of-context) Fmax sweep: 133.3 MHz (section 6).
- [ ] Move the response owner lookup ahead of the R/B slices, so the per-port response outputs come from registers.
- [ ] Pipeline the CSR read (registered address, two-cycle decode) to get margin on this IP's worst in-system path.
- [ ] Build a UVM environment with AXI4 agents, SVA and functional coverage.
- [ ] Add system-level margin. Options:
  - an AXI register slice in front of HP0;
  - moving the traffic generators onto a slower clock of their own.
- [ ] Re-run the hardware sweep on the pipelined design, at 142.857 MHz instead of 50 MHz. Replace or reconfigure the traffic sources to get past the 7-outstanding limit, so admission caps can be tested across their full range.
- [ ] Fix soft-reset counter underflow, by draining in-flight transactions before the reset takes effect.
- [ ] A software controller on the ARM core that adjusts caps, priorities, the enable mask and QoS through the CSR in real time, from the live counters.
- [ ] Optionally remap IDs (prepend the source port) to remove the non-overlapping-ID requirement.
- [ ] Tidy the block design.

---

## 10. Repository layout and rebuilding

```
rtl/           SystemVerilog source (atm_pkg.sv first in compile order)
tb/            Self-checking testbenches, one per module plus the top level
constraints/   atm_ooc.xdc: standalone (out-of-context) timing constraints
scripts/       atm_bd.tcl         block design, 142.857 MHz
               impl_reports.tcl   post-implementation report set + summary
               ooc_build.tcl      standalone synth/impl sweep
               run_xsim.sh        testbenches in Vivado's simulator
               run_verilator.sh   testbenches in Verilator
ip_repo/       Vivado IP-packaged version of the core (atm_top_wrapper)
docs/reports/  Vivado reports for every build quoted in this README
```

| `rtl/` file | Role |
|---|---|
| `atm_pkg.sv` | Parameters (`ID_W=6`, `ADDR_W=32`, `DATA_W=64`, `N_INGRESS=3`) and request structs |
| `atm_top_wrapper.sv` | Flat-port wrapper for IP Integrator (top of the packaged IP) |
| `axi_traffic_manager_top.sv` | Core: connects everything, egress slices, stats pipeline |
| `atm_ingress_port.sv` | AW/AR holding registers, W FIFO |
| `atm_ar_arbiter.sv`, `atm_aw_arbiter.sv` | Arbitration + aging |
| `atm_admission_ctrl.sv` | Outstanding counters and caps |
| `atm_qos_mapper.sv` | QoS pass-through/override |
| `atm_egress_mux.sv` | Valid gating and taken decode |
| `atm_wdata_steer.sv` | W channel ownership FSM |
| `atm_resp_scoreboard.sv` | ID→port, length and timestamp tables; response routing |
| `atm_reg_slice.sv` | Two-entry valid/ready register slice |
| `atm_perf_counters.sv` | Statistics |
| `atm_axil_csr.sv` | AXI-Lite register bank |

**Rebuilding the system (Vivado 2025.2):**

1. Create a project for `xc7z020clg400-1` (Zybo Z7-20 board files).
2. Add `ip_repo/` as an IP repository (*Settings → IP → Repository*).
3. In the Tcl console, run `source scripts/atm_bd.tcl` to rebuild the block design.
4. Generate the HDL wrapper. Before implementation, enable post-route physical optimisation (`set_property STEPS.POST_ROUTE_PHYS_OPT_DESIGN.IS_ENABLED true [get_runs impl_1]`), which
   the full system needs to close at 142.857 MHz. Then run synthesis and implementation.
5. In the Tcl console, run `source scripts/impl_reports.tcl`. It writes the report set and a `summary.txt` with the headline numbers. It also warns if the run is out of date, or if the netlist doesn't contain the current RTL.

**Standalone Fmax sweep:** `vivado -mode batch -source scripts/ooc_build.tcl -tclargs 8.0 7.5 7.0` (periods in ns). Results go to `build/ooc_summary.csv`, with full reports per period in `build/ooc_<period>ns/`.

**Simulation:** `./scripts/run_xsim.sh` with Vivado's settings sourced, or `./scripts/run_verilator.sh`.

When changing `FCLK_CLK0`:
- In the IP Packager, set the `aclk` interface's `FREQ_HZ` to the **exact** frequency the PS reports, then repackage.
- Otherwise the block design's validation fails with frequency-mismatch errors.

---

*Ahmad Fahmy · M.Eng. Electrical & Computer Engineering, Toronto Metropolitan University*
