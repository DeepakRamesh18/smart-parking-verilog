# Smart Parking System (Verilog)

A Verilog FSM-based smart parking controller with a separate entrance gate, exit gate, per-slot occupancy tracking, and dedicated accessible parking handling.

## Features

- **Entrance gate FSM** — opens for an arriving car, closes automatically once the car passes or after a timeout, with a safety hold while the gate sensor detects an obstruction.
- **Exit gate FSM** — independent gate for cars leaving the lot, mirrors the entrance gate's open/close/obstruction behavior.
- **8 individually tracked slots** (`slot_sensor[7:0]`) — 2 accessible slots (`[1:0]`) and 6 normal slots (`[7:2]`), with occupied/available counts recalculated combinationally every cycle.
- **Accessible parking logic** — a car requesting accessible parking (`accessible_request`) is only routed through the accessible gate if an accessible slot is free; it falls back to a normal slot if not, and is refused entirely if neither is free. A non-accessible car is never routed into an empty accessible slot, even if normal slots are full.
- **Lot status flags** — `parking_full`, `parking_empty`, `parking_available`, `accessible_parking_available`, `normal_parking_available` are independent, non-mutually-exclusive facts about the lot (e.g. an empty lot is both "empty" and "available").
- **Driver-facing displays** — `display_status` (entrance/lot) and `exit_display_status` (exit gate) encode a single status code each cycle, prioritizing active gate motion over general lot status.

## Module I/O

| Signal | Direction | Description |
|---|---|---|
| `clk`, `rst` | input | Clock and synchronous reset |
| `car_detected` | input | Car waiting at the entrance |
| `car_passed` | input | Car has crossed the entrance gate |
| `gate_sensor` | input | Obstruction at the entrance gate |
| `exit_gate_sensor` | input | Car present / obstruction at the exit gate |
| `car_exited` | input | Car has crossed the exit gate |
| `slot_sensor[7:0]` | input | Per-slot occupancy (`1` = occupied); bits `[1:0]` accessible, `[7:2]` normal |
| `accessible_request` | input | Vehicle is authorized for accessible parking |
| `gate_open` / `gate_close` | output | Entrance gate control (normal) |
| `accessible_gate_open` / `accessible_gate_close` | output | Entrance gate control (accessible) |
| `exit_gate_open` / `exit_gate_close` | output | Exit gate control |
| `parking_full` / `parking_empty` / `parking_available` | output | Overall lot status |
| `accessible_parking_available` / `normal_parking_available` | output | Per-category availability |
| `display_status[3:0]` | output | Entrance/lot display code |
| `exit_display_status[1:0]` | output | Exit gate display code |

### Display status codes

| Code | Meaning | Applies to |
|---|---|---|
| 0 | Idle | `display_status` |
| 1 | Door opening | `display_status` |
| 2 | Door closing | `display_status` |
| 3 | Accessible door opening | `display_status` |
| 4 | Accessible door closing | `display_status` |
| 5 | Parking full | `display_status` |
| 6 | Parking empty | `display_status` |
| 7 | Accessible slot available | `display_status` |
| 8 | Normal slot available | `display_status` |
| 0 | Exit idle | `exit_display_status` |
| 1 | Exit door opening | `exit_display_status` |
| 2 | Exit door closing | `exit_display_status` |

## Files

- `smart_parking.v` — the DUT (design under test).
- `smart_parking_tb.v` — testbench exercising four scenarios.

## Testbench scenarios

1. **Normal car** — non-accessible car arrives with normal slots free; expects the normal gate to open and close.
2. **Accessible car** — car requests accessible parking with an accessible slot free; expects the accessible gate (not the normal gate) to open and close.
3. **Car exiting** — car arrives at the exit gate and drives through; expects the exit gate to open and close.
4. **Denied car** — normal slots full, accessible slots free, but the car does **not** request accessible parking; expects neither gate to open, confirming a non-accessible car can't be routed into an empty accessible slot.

## Running the simulation

```bash
iverilog -o sim.out smart_parking.v smart_parking_tb.v
vvp sim.out
```

This prints a `$monitor` trace of every state/output change and writes `output.vcd`, which can be opened in GTKWave:

```bash
gtkwave output.vcd
```

## Why the code is written this way

Each block in the code has a comment explaining it. The main reasons, so they are easy to
remember when you open the code again:

- **The slot counts are combinational, not registers.** `occupied_count` and
  `available_slots` are recalculated every cycle by adding up the `slot_sensor` bits. The sensors
  already give the truth every cycle, so nothing needs to be remembered. This replaced the old
  version-2 counter and its previous-value registers.
- **`slot_sensor[1:0]` are the accessible slots and `[7:2]` the normal ones.** The counts for each
  group are worked out separately, so the routing can ask about a group.
- **The `PARKING` state decides where a car goes.** A car with `accessible_request` gets an
  accessible slot if one is free, falls back to a normal slot, and is refused if neither is free.
  A car without the request only ever looks at the normal slots, so it is never routed into an
  empty accessible slot.
- **The entrance and exit gates are separate FSMs.** They must be able to open and close
  independently. The exit states have their own names (`EXIT_IDLE` and so on) even though the
  numbers could be reused safely, so the code is not confusing to read later. The exit gate has
  no `PARKING` equivalent because it never refuses a car that wants to leave.
- **Each gate timer only counts while its door is open and the sensor is clear.** Any other time
  it resets to 0, so an obstruction restarts the wait. The entrance timer only runs in
  `DOOR_OPEN`.
- **Each gate checks the safety sensor first.** While the sensor sees an obstruction, an open
  gate stays open, and a closing gate reopens.
- **The status flags use separate `if` statements, not `else if`.** `parking_full`,
  `parking_empty` and `parking_available` are independent facts, so more than one can be true.
  An empty lot is both "empty" and "available".
- **Outputs get defaults first.** Every combinational output is set to 0 at the top of its
  block, so nothing accidentally remembers an earlier value.
- **The display shows gate motion first.** It is the most time-critical thing for a driver to
  see. After that it shows full, then empty, then accessible available, then normal available,
  so the more specific message is never hidden by a broader one.
- **The display codes are `localparam`, not `parameter`.** They are internal constants that
  nobody should override from outside the module.

## Note

This is a personal/learning project. I used AI assistance (Claude and Chatgpt) for Verilog implementation support, syntax correction, debugging, and structuring the testbench. The system-level design decisions — including accessible parking behavior, independent lot-status logic, and display encoding — were worked through by me.

