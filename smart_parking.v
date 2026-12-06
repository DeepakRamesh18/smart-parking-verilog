module smart_parking(
    input clk,
    input rst,

    // ---------------- ENTRANCE GATE ----------------
    input car_detected,      // car waiting at entrance
    input car_passed,        // car has crossed the entrance gate
    input gate_sensor,       // obstruction at entrance gate

    // ---------------- EXIT GATE (V3) ----------------
    input exit_gate_sensor,  // car present / obstruction at exit gate
    input car_exited,        // car has crossed the exit gate

    // ---------------- SLOT SENSORS (V3) ----------------
    input [7:0] slot_sensor, // 1 = that slot is occupied, 0 = empty
    input accessible_request, // 1 = vehicle is authorized to use accessible parking

    output reg gate_open,
    output reg gate_close,
    output reg exit_gate_open,
    output reg exit_gate_close,
    output reg parking_full,
    output reg parking_empty,       // V4: 1 when occupied_count == 0
    output reg parking_available,
    output reg accessible_parking_available,
    output reg normal_parking_available,
    output reg accessible_gate_open,
    output reg accessible_gate_close,

    // ---------------- DISPLAY (V5) ----------------
    output reg [3:0] display_status,      // entrance gate / lot status display
    output reg [1:0] exit_display_status  // exit gate display
);

    // =========================================================
    // ENTRANCE GATE STATES
    // =========================================================

    parameter IDLE       = 3'b000,
              DOOR_OPEN  = 3'b001,
              DOOR_CLOSE = 3'b010,
              PARKING    = 3'b011,
              ACCESSIBLE_DOOR_OPEN  = 3'b100,
              ACCESSIBLE_DOOR_CLOSE = 3'b101;

    parameter GATE_TIME   = 5;


    // =========================================================
    // EXIT GATE STATES (V3)
    // Separate parameter names from the entrance gate's states,
    // even though the numeric values could technically be reused
    // safely (they're just constants for a completely separate
    // state register) - distinct names avoid any confusion when
    // reading the code later.
    // =========================================================

    parameter EXIT_IDLE       = 2'b00,
              EXIT_DOOR_OPEN  = 2'b01,
              EXIT_DOOR_CLOSE = 2'b10;

    parameter EXIT_GATE_TIME = 5;

    parameter TOTAL_SLOTS = 8;


    // =========================================================
    // DISPLAY STATUS CODES (V5)
    // =========================================================

    localparam [3:0] IDLE_DISPLAY                  = 4'd0,
                      DOOR_OPENING                  = 4'd1,
                      DOOR_CLOSING                  = 4'd2,
                      ACCESSIBLE_DOOR_OPENING        = 4'd3,
                      ACCESSIBLE_DOOR_CLOSING        = 4'd4,
                      PARKING_FULL_DISPLAY           = 4'd5,
                      PARKING_EMPTY_DISPLAY          = 4'd6,
                      ACCESSIBLE_AVAILABLE_DISPLAY   = 4'd7,
                      NORMAL_AVAILABLE_DISPLAY       = 4'd8;

    localparam [1:0] EXIT_IDLE_DISPLAY   = 2'd0,
                      EXIT_DOOR_OPENING   = 2'd1,
                      EXIT_DOOR_CLOSING   = 2'd2;


    // =========================================================
    // REGISTERS
    // =========================================================

    reg [2:0] state, next_state;               // entrance gate FSM
    reg [1:0] exit_state, next_exit_state;      // exit gate FSM (V3)

    reg [3:0] gate_timer;
    reg [3:0] exit_gate_timer;                  // V3


    // =========================================================
    // V3: OCCUPIED / AVAILABLE SLOT COUNT
    //
    // Both are purely combinational (always @(*)), NOT registers.
    // Every cycle, occupied_count is freshly recalculated by
    // summing the individual slot_sensor bits, and available_slots
    // is freshly recalculated from that. There is nothing to
    // "remember" here - slot_sensor already tells us ground truth
    // every cycle, so no edge detection or incrementing/
    // decrementing counter is needed anymore (this replaces the
    // old V2 available_slots counter, car_passed_prev, and
    // car_exited_prev entirely).
    // =========================================================

    reg [3:0] occupied_count;
    reg [3:0] available_slots;
    reg [1:0] accessible_occupied_count;
    reg [2:0] normal_occupied_count;
    reg [1:0] accessible_available_slots;
    reg [2:0] normal_available_slots;

    always @(*) begin
        occupied_count = slot_sensor[0] + slot_sensor[1] + slot_sensor[2] + slot_sensor[3] +
                         slot_sensor[4] + slot_sensor[5] + slot_sensor[6] + slot_sensor[7];
    end

    always @(*) begin
        available_slots = TOTAL_SLOTS - occupied_count;
    end

    always @(*) begin
        accessible_occupied_count = slot_sensor[0] + slot_sensor[1];
        normal_occupied_count = slot_sensor[2] + slot_sensor[3] + slot_sensor[4] + slot_sensor[5] + slot_sensor[6] + slot_sensor[7];

        accessible_available_slots = 2 - accessible_occupied_count;
        normal_available_slots = 6 - normal_occupied_count;
    end


    // =========================================================
    // ENTRANCE GATE - STATE REGISTER
    // =========================================================

    always @(posedge clk or posedge rst) begin

        if (rst)
            state <= IDLE;

        else
            state <= next_state;

    end


    // =========================================================
    // ENTRANCE GATE - TIMER
    // =========================================================

    always @(posedge clk or posedge rst) begin

        if (rst)

            gate_timer <= 0;

        else if (state == DOOR_OPEN && gate_sensor == 0) begin

            if (gate_timer == GATE_TIME - 1)
                gate_timer <= 0;

            else
                gate_timer <= gate_timer + 1;

        end

        else

            gate_timer <= 0;

    end


    // =========================================================
    // EXIT GATE - STATE REGISTER (V3)
    // =========================================================

    always @(posedge clk or posedge rst) begin

        if (rst)
            exit_state <= EXIT_IDLE;

        else
            exit_state <= next_exit_state;

    end


    // =========================================================
    // EXIT GATE - TIMER (V3)
    // =========================================================

    always @(posedge clk or posedge rst) begin

        if (rst)

            exit_gate_timer <= 0;

        else if (exit_state == EXIT_DOOR_OPEN && exit_gate_sensor == 0) begin

            if (exit_gate_timer == EXIT_GATE_TIME - 1)
                exit_gate_timer <= 0;

            else
                exit_gate_timer <= exit_gate_timer + 1;

        end

        else

            exit_gate_timer <= 0;

    end


    // =========================================================
    // ENTRANCE GATE - NEXT STATE LOGIC
    // =========================================================

    always @(*) begin

        next_state = state;

        case (state)

            // -------------------------------------------------
            // IDLE
            // -------------------------------------------------

            IDLE: begin

                if (car_detected == 1)

                    next_state = PARKING;

                else

                    next_state = IDLE;

            end


            // -------------------------------------------------
            // PARKING
            //
            // available_slots is now derived directly from
            // slot_sensor (see above) rather than a maintained
            // counter, but the check here is unchanged.
            // -------------------------------------------------

            PARKING: begin

                if (available_slots == 0)
                    next_state = IDLE;

                else if (accessible_request == 1) begin
                    if (accessible_available_slots > 0)
                        next_state = ACCESSIBLE_DOOR_OPEN;
                    else if (normal_available_slots > 0)
                        next_state = DOOR_OPEN;
                    else
                        next_state = IDLE;
                end

                else begin
                    if (normal_available_slots > 0)
                        next_state = DOOR_OPEN;
                    else
                        next_state = IDLE;
                end

            end

            ACCESSIBLE_DOOR_OPEN: begin

                if (gate_sensor == 1)
                    next_state = ACCESSIBLE_DOOR_OPEN;
                else if (car_passed == 1)
                    next_state = ACCESSIBLE_DOOR_CLOSE;
                else if (gate_timer == GATE_TIME - 1)
                    next_state = ACCESSIBLE_DOOR_CLOSE;
                else
                    next_state = ACCESSIBLE_DOOR_OPEN;

            end

            ACCESSIBLE_DOOR_CLOSE: begin

                if (gate_sensor == 1)
                    next_state = ACCESSIBLE_DOOR_OPEN;
                else
                    next_state = IDLE;

            end


            // -------------------------------------------------
            // DOOR OPEN
            // -------------------------------------------------

            DOOR_OPEN: begin

                if (gate_sensor == 1)

                    next_state = DOOR_OPEN;

                else if (car_passed == 1)

                    next_state = DOOR_CLOSE;

                else if (gate_timer == GATE_TIME - 1)

                    next_state = DOOR_CLOSE;

                else

                    next_state = DOOR_OPEN;

            end


            // -------------------------------------------------
            // DOOR CLOSE
            // -------------------------------------------------

            DOOR_CLOSE: begin

                if (gate_sensor == 1)

                    next_state = DOOR_OPEN;

                else

                    next_state = IDLE;

            end


            default: begin

                next_state = IDLE;

            end

        endcase

    end


    // =========================================================
    // EXIT GATE - NEXT STATE LOGIC (V3)
    // Mirrors the entrance gate's structure. No PARKING-equivalent
    // state is needed - the exit gate never refuses to open for a
    // car that wants to leave.
    // =========================================================

    always @(*) begin

        next_exit_state = exit_state;

        case (exit_state)

            // -------------------------------------------------
            // EXIT_IDLE
            // A car approaching the exit gate is detected by the
            // same exit_gate_sensor used for the open-gate safety
            // check - there's no separate "car waiting" signal on
            // this side, unlike car_detected on the entrance side.
            // -------------------------------------------------

            EXIT_IDLE: begin

                if (exit_gate_sensor == 1)

                    next_exit_state = EXIT_DOOR_OPEN;

                else

                    next_exit_state = EXIT_IDLE;

            end


            // -------------------------------------------------
            // EXIT_DOOR_OPEN
            // -------------------------------------------------

            EXIT_DOOR_OPEN: begin

                if (exit_gate_sensor == 1)

                    next_exit_state = EXIT_DOOR_OPEN;

                else if (car_exited == 1)

                    next_exit_state = EXIT_DOOR_CLOSE;

                else if (exit_gate_timer == EXIT_GATE_TIME - 1)

                    next_exit_state = EXIT_DOOR_CLOSE;

                else

                    next_exit_state = EXIT_DOOR_OPEN;

            end


            // -------------------------------------------------
            // EXIT_DOOR_CLOSE
            // -------------------------------------------------

            EXIT_DOOR_CLOSE: begin

                if (exit_gate_sensor == 1)

                    next_exit_state = EXIT_DOOR_OPEN;

                else

                    next_exit_state = EXIT_IDLE;

            end


            default: next_exit_state = EXIT_IDLE;

        endcase

    end


    // =========================================================
    // ENTRANCE GATE - OUTPUT LOGIC
    //
    // V4: parking_full, parking_empty, and parking_available are
    // each independent, truthful facts about the lot - not a
    // mutually-exclusive set of categories. They are computed
    // with three separate "if" statements (not else-if), so more
    // than one can be true at once. In particular, when the lot
    // is completely empty, both parking_empty AND
    // parking_available are 1 - "available" deliberately means
    // "at least one free slot exists", which is still true when
    // every slot is free.
    // =========================================================

    always @(*) begin

        // Defaults first - required RTL habit for combinational
        // outputs, so nothing accidentally "remembers" a previous
        // value.
        gate_open          = 0;
        gate_close         = 0;
        parking_full       = 0;
        parking_empty      = 0;
        parking_available  = 0;
        accessible_parking_available = 0;
        normal_parking_available = 0;
        accessible_gate_open = 0;
        accessible_gate_close = 0;

        case (state)

            DOOR_OPEN:

                gate_open = 1;

            DOOR_CLOSE:

                gate_close = 1;

            ACCESSIBLE_DOOR_OPEN:

                accessible_gate_open = 1;

            ACCESSIBLE_DOOR_CLOSE:

                accessible_gate_close = 1;

        endcase


        // Parking lot is full whenever no slots remain
        // (derived directly from slot_sensor, see above).

        if (available_slots == 0)
            parking_full = 1;

        // Parking lot is empty whenever no slots are occupied.

        if (occupied_count == 0)
            parking_empty = 1;

        // Parking is available whenever at least one slot is free.

        if (available_slots > 0)
            parking_available = 1;

        if (accessible_available_slots > 0)
            accessible_parking_available = 1;

        if (normal_available_slots > 0)
            normal_parking_available = 1;

    end


    // =========================================================
    // EXIT GATE - OUTPUT LOGIC (V3)
    // Separate outputs from the entrance gate, since the two
    // gates must be able to open/close independently of each
    // other.
    // =========================================================

    always @(*) begin

        exit_gate_open  = 0;
        exit_gate_close = 0;

        case (exit_state)

            EXIT_DOOR_OPEN:

                exit_gate_open = 1;

            EXIT_DOOR_CLOSE:

                exit_gate_close = 1;

        endcase

    end


    // =========================================================
    // ENTRANCE / LOT DISPLAY (V5)
    //
    // Gate motion (door opening/closing) takes priority over any
    // lot-status message, since it's the more time-critical thing
    // for an approaching driver to see. Once the gate isn't
    // actively moving, fall back to lot status - full/empty first
    // (most specific facts about the whole lot), then accessible
    // availability, then normal availability. Accessible/normal
    // are checked before a generic "available" message so that
    // the more specific one is never shadowed by a broader
    // available_slots > 0 check.
    // =========================================================

    always @(*) begin

        display_status = IDLE_DISPLAY;

        case (state)

            DOOR_OPEN:
                display_status = DOOR_OPENING;

            DOOR_CLOSE:
                display_status = DOOR_CLOSING;

            ACCESSIBLE_DOOR_OPEN:
                display_status = ACCESSIBLE_DOOR_OPENING;

            ACCESSIBLE_DOOR_CLOSE:
                display_status = ACCESSIBLE_DOOR_CLOSING;

            default: begin

                if (available_slots == 0)
                    display_status = PARKING_FULL_DISPLAY;
                else if (occupied_count == 0)
                    display_status = PARKING_EMPTY_DISPLAY;
                else if (accessible_available_slots > 0)
                    display_status = ACCESSIBLE_AVAILABLE_DISPLAY;
                else if (normal_available_slots > 0)
                    display_status = NORMAL_AVAILABLE_DISPLAY;

            end

        endcase

    end


    // =========================================================
    // EXIT GATE DISPLAY (V5)
    //
    // The exit gate has no lot-status concept of its own (that's
    // shown on the entrance display) - it only ever needs to tell
    // an exiting driver what its own door is doing.
    // =========================================================

    always @(*) begin

        exit_display_status = EXIT_IDLE_DISPLAY;

        case (exit_state)

            EXIT_DOOR_OPEN:
                exit_display_status = EXIT_DOOR_OPENING;

            EXIT_DOOR_CLOSE:
                exit_display_status = EXIT_DOOR_CLOSING;

        endcase

    end

endmodule
