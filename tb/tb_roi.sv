`timescale 1ns/1ps
////////////////////////////////////////////////////////////////////////////
// Module Name           :       tb_roi
// Description           :       roi testbench: frames of pixel indexes go through roi, a model gives every output beat
//                               (data, SOF / SOL / EOL / EOF, tuser high bits = frame status that changes every input
//                               beat and is final at the input EOF). Cases run in order, everything on the rising edge.
//                               Run: scripts/tb_roi_run.do
//-------------------- Modification History -----------------------------------
//2026/12/10            v1.0     :     File Created
module tb_roi #(
    parameter PIXEL_TAP_NUM         = 2 ,//pixels per beat, ROI x settings of the cases are in beats
    parameter PIXEL_AXIS_USER_WIDTH = 9 ,//[3:0] SOF SOL EOL EOF, [8:4] frame status
    parameter LINE_GAP              = 4 ,//unit: clocks between two lines
    parameter FRAME_GAP             = 8  //unit: clocks between two frames
);
    localparam PIXEL_WIDTH = 16;                          //{frame[3:0], y[5:0], x[5:0]}
    localparam STW         = PIXEL_AXIS_USER_WIDTH - 4;   //frame status bits
    localparam SOF = 0, SOL = 1, EOL = 2, EOF = 3;

    typedef logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] data_t;
    typedef struct {
        data_t                            data;
        logic [PIXEL_AXIS_USER_WIDTH-1:0] user;
    } beat_t;

    logic                             clk        = 0;
    logic                             rst_n      = 0;
    logic [15:0]                      roi_width  = 0;
    logic [15:0]                      roi_height = 0;
    logic [15:0]                      x_offset   = 0;
    logic [15:0]                      y_offset   = 0;
    logic                             s_tvalid   = 0;
    logic                             s_tready      ;
    data_t                            s_tdata    = '0;
    logic [PIXEL_AXIS_USER_WIDTH-1:0] s_tuser    = '0;
    logic                             m_tvalid      ;
    logic                             m_tready   = 0;
    data_t                            m_tdata       ;
    logic [PIXEL_AXIS_USER_WIDTH-1:0] m_tuser       ;

    int                               tb_case_id   = -1;
    logic [8*32-1:0]                  tb_case_name = '0;//ASCII in the waveform
    bit                               rand_valid   = 0;
    bit                               rand_ready   = 0;
    beat_t                            exp_q[$];
    int                               err_cnt      = 0;
    int                               out_cnt      = 0;
    int                               fail_cases   = 0;

    always #5 clk = ~clk;

    roi #(
        .PIXEL_WIDTH           (PIXEL_WIDTH          ),
        .PIXEL_TAP_NUM         (PIXEL_TAP_NUM        ),
        .PIXEL_AXIS_USER_WIDTH (PIXEL_AXIS_USER_WIDTH)
    ) u_roi (
        .i_pixel_clk     (clk       ),
        .i_pixel_rst_n   (rst_n     ),
        .i_roi_width     (roi_width ),
        .i_roi_height    (roi_height),
        .i_x_offset      (x_offset  ),
        .i_y_offset      (y_offset  ),
        .i_s_axis_tvalid (s_tvalid  ),
        .o_s_axis_tready (s_tready  ),
        .i_s_axis_tdata  (s_tdata   ),
        .i_s_axis_tuser  (s_tuser   ),
        .o_m_axis_tvalid (m_tvalid  ),
        .i_m_axis_tready (m_tready  ),
        .o_m_axis_tdata  (m_tdata   ),
        .o_m_axis_tuser  (m_tuser   )
    );

    //--------------------------------------------------------------------------
    // stimulus helpers
    //--------------------------------------------------------------------------
    function automatic data_t pix(int f, int y, int x);
        for(int i=0;i<PIXEL_TAP_NUM;i++) begin
            pix[i] = {4'(f), 6'(y), 6'(x+i)};
        end
    endfunction

    function automatic logic [STW-1:0] st(int f, int k);//frame status of input beat k
        return STW'(k*3 + f + 1);
    endfunction

    task automatic set_tb_case(int id, string name);
        tb_case_id   = id;
        tb_case_name = '0;
        for(int i=0;i<name.len() && i<32;i++) begin
            tb_case_name[8*(name.len()-1-i) +: 8] = name[i];
        end
    endtask

    //expected output of one frame: w / xo / rw in beats, h / yo / rh in lines
    task automatic push_frame(int f, int w, int h, int xo, int rw, int yo, int rh);
        int xe    = xo + rw;
        int ye    = yo + rh;
        int ylast = ((ye < h) ? ye : h) - 1;
        int xlast = ((xe < w) ? xe : w) - 1;
        beat_t b;
        if(yo >= h || xo >= w) return;
        for(int y=yo;y<=ylast;y++) begin
            for(int x=xo;x<=xlast;x++) begin
                int ks = y*w + x;                                       //input beat giving the frame status
                if(x == xlast) ks = (y == ylast) ? h*w-1 : y*w+w-1;     //line end: input EOF on the last line, else input EOL
                b.data       = pix(f, y, x*PIXEL_TAP_NUM);
                b.user       = '0;
                b.user[SOF]  = (x == xo) && (y == yo);
                b.user[SOL]  = (x == xo);
                b.user[EOL]  = (x == xlast);
                b.user[EOF]  = (x == xlast) && (y == ylast);
                b.user[PIXEL_AXIS_USER_WIDTH-1:4] = st(f, ks);
                exp_q.push_back(b);
            end
        end
    endtask

    task automatic send_frame(int f, int w, int h);
        for(int y=0;y<h;y++) begin
            for(int x=0;x<w;x++) begin
                if(rand_valid)
                    while($urandom_range(0,2) == 0) begin
                        s_tvalid <= 1'b0;
                        @(posedge clk);
                    end
                s_tvalid <= 1'b1;
                s_tdata  <= pix(f, y, x*PIXEL_TAP_NUM);
                s_tuser  <= {st(f, y*w+x), 1'((y == h-1) && (x == w-1)), 1'(x == w-1), 1'(x == 0), 1'((y == 0) && (x == 0))};
                @(posedge clk);
                while(!s_tready) @(posedge clk);
            end
            s_tvalid <= 1'b0;
            repeat(LINE_GAP) @(posedge clk);
        end
        repeat(FRAME_GAP) @(posedge clk);
    endtask

    //one case: ROI x in beats, frames sent back to back, then all expected beats must come out
    task automatic run_case(int id, string name, int w, int h, int xo, int rw, int yo, int rh, int frames, bit rv, bit rr);
        int err0 = err_cnt;
        int out0 = out_cnt;
        int t    = 0;
        set_tb_case(id, name);
        rand_valid = rv;
        rand_ready = rr;
        x_offset   <= 16'(xo*PIXEL_TAP_NUM);
        roi_width  <= 16'(rw*PIXEL_TAP_NUM);
        y_offset   <= 16'(yo);
        roi_height <= 16'(rh);
        @(posedge clk);
        for(int f=0;f<frames;f++) begin
            push_frame(f, w, h, xo, rw, yo, rh);
            send_frame(f, w, h);
        end
        while(exp_q.size() != 0 && t < 5000) begin
            @(posedge clk);
            t++;
        end
        if(exp_q.size() != 0) begin
            $display("  case %0d: %0d expected beats never came out", id, exp_q.size());
            err_cnt += exp_q.size();
            exp_q.delete();
        end
        repeat(20) @(posedge clk);                                  //late extra beats are errors too
        if(err_cnt != err0) fail_cases++;
        $display("case %2d %-28s: %4d beats, %0d errors -> %s", id, name, out_cnt-out0, err_cnt-err0,
                 (err_cnt == err0) ? "PASS" : "FAIL");
    endtask

    //--------------------------------------------------------------------------
    // output side: tready and the checker
    //--------------------------------------------------------------------------
    always @ (posedge clk) begin
        m_tready <= rand_ready ? 1'($urandom) : 1'b1;
    end

    always @ (posedge clk) begin : CHECK
        beat_t e;
        if(rst_n && m_tvalid && m_tready) begin
            if(exp_q.size() == 0) begin
                err_cnt++;
                $display("  [%0t] case %0d: unexpected beat data %h user %b", $time, tb_case_id, m_tdata, m_tuser);
            end
            else begin
                e = exp_q.pop_front();
                out_cnt++;
                if(m_tdata !== e.data || m_tuser !== e.user) begin
                    err_cnt++;
                    if(err_cnt <= 30)
                        $display("  [%0t] case %0d: got data %h user %b, expected data %h user %b",
                                 $time, tb_case_id, m_tdata, m_tuser, e.data, e.user);
                end
            end
        end
    end

    //--------------------------------------------------------------------------
    // cases: frame w (beats) x h, ROI x offset / width (beats), y offset / height, frames, random tvalid, random tready
    //--------------------------------------------------------------------------
    initial begin
        repeat(5) @(posedge clk);
        rst_n <= 1'b1;
        repeat(5) @(posedge clk);
        run_case( 0, "full_frame"               , 8, 4, 0, 8, 0, 4, 2, 0, 0);
        run_case( 1, "crop_right_bottom"        , 8, 6, 2, 3, 1, 3, 2, 0, 0);
        run_case( 2, "to_right_edge_crop_bottom", 8, 6, 3, 5, 0, 4, 2, 0, 0);
        run_case( 3, "narrow_input_crop_bottom" , 4, 6, 1, 5, 1, 3, 2, 0, 0);
        run_case( 4, "short_input"              , 8, 3, 2, 3, 1, 5, 2, 0, 0);
        run_case( 5, "narrow_and_short_input"   , 4, 3, 1, 5, 1, 5, 2, 0, 0);
        run_case( 6, "input_above_roi"          , 8, 2, 2, 3, 3, 2, 2, 0, 0);
        run_case( 7, "one_beat_roi"             , 8, 4, 2, 1, 1, 2, 2, 0, 0);
        run_case( 8, "rand_crop_right_bottom"   , 8, 6, 2, 3, 1, 3, 3, 1, 1);
        run_case( 9, "rand_narrow_crop_bottom"  , 4, 6, 1, 5, 1, 3, 3, 1, 1);
        run_case(10, "rand_narrow_and_short"    , 4, 3, 1, 5, 1, 5, 3, 1, 1);
        run_case(11, "rand_full_frame"          , 8, 4, 0, 8, 0, 4, 3, 1, 1);
        run_case(12, "rand_one_beat_roi"        , 8, 4, 2, 1, 1, 2, 3, 1, 1);
        $display("> tb_roi done: %0d beats checked, %0d errors, %0d failed cases -> %s",
                 out_cnt, err_cnt, fail_cases, (err_cnt == 0) ? "PASS" : "FAIL");
        $finish;
    end

    initial begin
        #2ms;
        $display("> tb_roi timeout -> FAIL");
        $finish;
    end

endmodule
