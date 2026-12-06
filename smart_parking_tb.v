`timescale 1ns/1ps

module smart_parking_tb;

    // ---------------- INPUTS ----------------

    reg clk;
    reg rst;

    reg car_detected;
    reg car_passed;
    reg gate_sensor;

    reg exit_gate_sensor;
    reg car_exited;

    reg [7:0] slot_sensor;
    reg accessible_request;


    // ---------------- OUTPUTS ----------------

    wire gate_open;
    wire gate_close;
    wire exit_gate_open;
    wire exit_gate_close;
    wire parking_full;
    wire parking_empty;
    wire parking_available;
    wire accessible_parking_available;
    wire normal_parking_available;
    wire accessible_gate_open;
    wire accessible_gate_close;
    wire [3:0] display_status;
    wire [1:0] exit_display_status;


    // ---------------- DUT ----------------

    smart_parking DUT (
        .clk(clk),
        .rst(rst),

        .car_detected(car_detected),
        .car_passed(car_passed),
        .gate_sensor(gate_sensor),

        .exit_gate_sensor(exit_gate_sensor),
        .car_exited(car_exited),

        .slot_sensor(slot_sensor),
        .accessible_request(accessible_request),

        .gate_open(gate_open),
        .gate_close(gate_close),
        .exit_gate_open(exit_gate_open),
        .exit_gate_close(exit_gate_close),
        .parking_full(parking_full),
        .parking_empty(parking_empty),
        .parking_available(parking_available),
        .accessible_parking_available(accessible_parking_available),
        .normal_parking_available(normal_parking_available),
        .accessible_gate_open(accessible_gate_open),
        .accessible_gate_close(accessible_gate_close),
        .display_status(display_status),
        .exit_display_status(exit_display_status)
    );


    // ---------------- CLOCK ----------------

    initial begin
        clk = 0;

        forever #1 clk = ~clk;
    end


    // ---------------- WAVEFORM DUMP ----------------

    initial begin
        $dumpfile("output.vcd");
        $dumpvars(0, smart_parking_tb);
    end


    // ---------------- TESTS ----------------

    initial begin

        // Initial values
        rst = 1;

        car_detected = 0;
        car_passed   = 0;
        gate_sensor  = 0;   // no obstruction unless a test says otherwise

        exit_gate_sensor = 0;
        car_exited       = 0;

        slot_sensor        = 8'b00000000;  // all slots empty
        accessible_request = 0;


        // ---------------- RESET ----------------

        #2;
        rst = 0;


        // ==================================================
        // TEST 1: NORMAL CAR
        // Non-accessible car arrives, normal slots are free.
        // Expect: PARKING -> DOOR_OPEN -> DOOR_CLOSE -> IDLE
        // via gate_open / gate_close (not the accessible gate).
        // ==================================================

        slot_sensor        = 8'b00000000;  // everything free
        accessible_request = 0;

        @(posedge clk);
        car_detected = 1;

        @(posedge clk);
        car_detected = 0;

        // Let the entrance FSM reach DOOR_OPEN
        repeat(2) @(posedge clk);

        // Car drives through the open gate
        car_passed = 1;
        @(posedge clk);
        car_passed = 0;

        // Let it finish closing and return to IDLE
        repeat(3) @(posedge clk);


        // ==================================================
        // TEST 2: ACCESSIBLE CAR
        // A car requests accessible parking and accessible
        // slots are free.
        // Expect: PARKING -> ACCESSIBLE_DOOR_OPEN ->
        // ACCESSIBLE_DOOR_CLOSE -> IDLE via
        // accessible_gate_open / accessible_gate_close
        // (the normal gate_open/gate_close must stay low).
        // ==================================================

        slot_sensor        = 8'b00000000;  // everything free
        accessible_request = 1;

        @(posedge clk);
        car_detected = 1;

        @(posedge clk);
        car_detected = 0;

        repeat(2) @(posedge clk);

        car_passed = 1;
        @(posedge clk);
        car_passed = 0;

        repeat(3) @(posedge clk);

        accessible_request = 0;


        // ==================================================
        // TEST 3: CAR EXITING
        // A car pulls up to the exit gate and drives through.
        // Expect: EXIT_IDLE -> EXIT_DOOR_OPEN ->
        // EXIT_DOOR_CLOSE -> EXIT_IDLE via
        // exit_gate_open / exit_gate_close.
        // ==================================================

        @(posedge clk);
        exit_gate_sensor = 1;   // car detected at exit gate

        repeat(2) @(posedge clk);
        exit_gate_sensor = 0;   // car pulled forward, clear of the sensor

        car_exited = 1;
        @(posedge clk);
        car_exited = 0;

        repeat(3) @(posedge clk);


        // ==================================================
        // TEST 4: NORMAL SLOTS FULL, ACCESSIBLE SLOTS FREE,
        // NON-ACCESSIBLE CAR
        // All 6 normal slots occupied, both accessible slots
        // empty, car does NOT request accessible parking.
        // Expect: the gate must stay closed - a non-accessible
        // car is not allowed into an accessible slot even
        // though slots are technically available, so PARKING
        // falls straight back to IDLE and neither gate_open
        // nor accessible_gate_open ever assert.
        // ==================================================

        slot_sensor        = 8'b11111100; // normal slots full, accessible slots empty
        accessible_request = 0;

        @(posedge clk);
        car_detected = 1;

        @(posedge clk);
        car_detected = 0;

        // Give the FSM time to settle - both gates should
        // stay closed for the whole window.
        repeat(5) @(posedge clk);


        // ==================================================
        // END SIMULATION
        // ==================================================

        $finish;

    end


    // ---------------- MONITOR ----------------

    initial begin

        $monitor(
            "TIME=%0t | STATE=%0d | EXIT_STATE=%0d | GATE_OPEN=%b | GATE_CLOSE=%b | ACC_GATE_OPEN=%b | ACC_GATE_CLOSE=%b | EXIT_OPEN=%b | EXIT_CLOSE=%b | FULL=%b | EMPTY=%b | AVAIL=%b | ACC_AVAIL=%b | NORM_AVAIL=%b | DISPLAY=%0d | EXIT_DISPLAY=%0d",
            $time,
            DUT.state,
            DUT.exit_state,
            gate_open,
            gate_close,
            accessible_gate_open,
            accessible_gate_close,
            exit_gate_open,
            exit_gate_close,
            parking_full,
            parking_empty,
            parking_available,
            accessible_parking_available,
            normal_parking_available,
            display_status,
            exit_display_status
        );

    end

endmodule
