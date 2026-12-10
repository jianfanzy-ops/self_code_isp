////////////////////////////////////////////////////////////////////////////
// Company               :       INOVANCE
// Engineer              :       yangzhaopeng 
//                       
// Creat Date            :       2025/5/6 
// Module Name           :       demosaic_bilinear_interpolation
// Tool Versions         :       modelsim 10.4d
// Description           :       demosaic_bilinear_interpolation    
// Vresion 1.0           :       File Created     

//-------------------- Modification History -----------------------------------
//2025/5/6            v1.0     :     File Created                     yangzhaopeng  



module demosaic_bilinear_interpolation #(
    parameter PIXEL_WIDTH       = 8,
    parameter PIXEL_TAP_NUM     = 8,
    parameter PIXEL_AXIS_USER_WIDTH = 4
)(
    input  logic                            i_pixel_clk,
    input  logic                            i_pixel_rst_n,
    input  logic                            i_demosaic_en,
    input  logic [1:0]                      i_bayer_format,
    input  logic [15:0]                     i_x_width,
    input  logic [15:0]                     i_y_height,
    
    // AXIS Input
    input  logic                            i_s_axis_tvalid,
    output logic                            o_s_axis_tready,
    input  logic [PIXEL_TAP_NUM-1:0][PIXEL_WIDTH-1:0] i_s_axis_tdata,
    input  logic [PIXEL_AXIS_USER_WIDTH-1:0] i_s_axis_tuser,
    
    // AXIS Output
    output logic                            o_m_axis_tvalid,
    input  logic                            i_m_axis_tready,
    output logic [PIXEL_TAP_NUM-1:0][3*PIXEL_WIDTH-1:0] o_m_axis_tdata,
    output logic [PIXEL_AXIS_USER_WIDTH-1:0] o_m_axis_tuser
);
  `include "./../define_isp.sv"
  
logic [PIXEL_TAP_NUM-1:0][8:0][PIXEL_WIDTH-1:0] matrix_3x3;
logic matrix_tvalid;

parameter    PIXEL_LINE_WIDTH_MAX     = 9344 ;

matrix_3x3_gen #(
    .PIXEL_WIDTH(PIXEL_WIDTH),
    .PIXEL_TAP_NUM(PIXEL_TAP_NUM),
    .PIXEL_AXIS_USER_WIDTH(PIXEL_AXIS_USER_WIDTH),
    .PIXEL_LINE_WIDTH_MAX(PIXEL_LINE_WIDTH_MAX)
) u_matrix_3x3 (
    .i_pixel_clk(i_pixel_clk),
    .i_pixel_rst_n(i_pixel_rst_n),
    .i_x_width(i_x_width),
    .i_y_height(i_y_height),
    .i_s_axis_tvalid(i_s_axis_tvalid),
    .o_s_axis_tready(o_s_axis_tready),
    .i_s_axis_tdata(i_s_axis_tdata),
    .i_s_axis_tuser(i_s_axis_tuser),
    .o_m_axis_tvalid(matrix_tvalid),
    .i_m_axis_tready(i_m_axis_tready),
    .o_m_axis_tdata(matrix_3x3),
    .o_m_axis_tuser(o_m_axis_tuser)
);

// row col cnt
logic [15:0] current_row;
logic [15:0] current_col[PIXEL_TAP_NUM];
logic [1:0] format_phase;

always@(posedge i_pixel_clk) begin
    if (!i_pixel_rst_n) begin
        current_row <= 0;
        for (int i=0; i<PIXEL_TAP_NUM; i++)
            current_col[i] <= i; 
    end else if (matrix_tvalid && i_m_axis_tready) begin
        if (o_m_axis_tuser[`EOL]) begin
            current_row <= current_row + 1;
            for (int i=0; i<PIXEL_TAP_NUM; i++)
                current_col[i] <= i;
        end else begin
            for (int i=0; i<PIXEL_TAP_NUM; i++)
                current_col[i] <= current_col[i] + PIXEL_TAP_NUM;
        end
    end
end

typedef enum {R_POS, Gr_POS, Gb_POS, B_POS} pixel_pos_t;
pixel_pos_t pixel_pos[PIXEL_TAP_NUM];

always_comb begin
    format_phase = i_bayer_format;
    for (int t=0; t<PIXEL_TAP_NUM; t++) begin
        logic row_parity, col_parity;
        
        case(format_phase)
            2'b00: begin // RGGB
                row_parity = current_row[0];
                col_parity = current_col[t][0];
            end
            2'b01: begin // GRBG
                row_parity = current_row[0];
                col_parity = ~current_col[t][0];
            end 
            2'b10: begin // BGGR
                row_parity = ~current_row[0];
                col_parity = ~current_col[t][0];
            end
            2'b11: begin // GBRG
                row_parity = ~current_row[0];
                col_parity = current_col[t][0];
            end
        endcase

        case({row_parity, col_parity})
            2'b00: pixel_pos[t] = (format_phase[1] ? B_POS : R_POS);
            2'b01: pixel_pos[t] = (format_phase[1] ? Gb_POS : Gr_POS);
            2'b10: pixel_pos[t] = (format_phase[1] ? Gr_POS : Gb_POS);
            2'b11: pixel_pos[t] = (format_phase[1] ? R_POS : B_POS);
        endcase
    end
end

always@(posedge i_pixel_clk) if (i_demosaic_en && i_m_axis_tready) begin
    for (int t=0; t<PIXEL_TAP_NUM; t++) begin
        logic [PIXEL_WIDTH-1:0] R, G, B;
        logic signed [PIXEL_WIDTH+3:0] sum;
        logic [3:0] valid_count;
        
        // 修正边界判断
        automatic logic is_top    = (current_row == 0);
        automatic logic is_bottom = (current_row >= i_y_height-1);
        automatic logic is_left   = (current_col[t] == 0);
        automatic logic is_right  = (current_col[t] >= i_x_width-1);

        case(pixel_pos[t])
            R_POS: begin
                R = matrix_3x3[t][4];
                
                // G插值
                sum = 0;
                valid_count = 0;
                if (!is_top) begin
                    sum += matrix_3x3[t][1];
                    valid_count++;
                end
                if (!is_bottom) begin
                    sum += matrix_3x3[t][7];
                    valid_count++;
                end
                if (!is_left) begin
                    sum += matrix_3x3[t][3];
                    valid_count++;
                end
                if (!is_right) begin
                    sum += matrix_3x3[t][5];
                    valid_count++;
                end
                G = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);

                // B插值
                sum = 0;
                valid_count = 0;
                if (!is_top && !is_left) begin
                    sum += matrix_3x3[t][0];
                    valid_count++;
                end
                if (!is_top && !is_right) begin
                    sum += matrix_3x3[t][2];
                    valid_count++;
                end
                if (!is_bottom && !is_left) begin
                    sum += matrix_3x3[t][6];
                    valid_count++;
                end
                if (!is_bottom && !is_right) begin
                    sum += matrix_3x3[t][8];
                    valid_count++;
                end
                B = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);
            end
            
            Gr_POS: begin
                G = matrix_3x3[t][4];
                
                // R插值
                sum = 0;
                valid_count = 0;
                if (!is_left) begin
                    sum += matrix_3x3[t][3];
                    valid_count++;
                end
                if (!is_right) begin
                    sum += matrix_3x3[t][5];
                    valid_count++;
                end
                R = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);

                // B插值
                sum = 0;
                valid_count = 0;
                if (!is_top) begin
                    sum += matrix_3x3[t][1];
                    valid_count++;
                end
                if (!is_bottom) begin
                    sum += matrix_3x3[t][7];
                    valid_count++;
                end
                B = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);
            end
            
            Gb_POS: begin
                G = matrix_3x3[t][4];
                
                // R插值
                sum = 0;
                valid_count = 0;
                if (!is_top) begin
                    sum += matrix_3x3[t][1];
                    valid_count++;
                end
                if (!is_bottom) begin
                    sum += matrix_3x3[t][7];
                    valid_count++;
                end
                R = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);

                // B插值
                sum = 0;
                valid_count = 0;
                if (!is_left) begin
                    sum += matrix_3x3[t][3];
                    valid_count++;
                end
                if (!is_right) begin
                    sum += matrix_3x3[t][5];
                    valid_count++;
                end
                B = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);
            end
            
            B_POS: begin
                B = matrix_3x3[t][4];
                
                // G插值
                sum = 0;
                valid_count = 0;
                if (!is_top) begin
                    sum += matrix_3x3[t][1];
                    valid_count++;
                end
                if (!is_bottom) begin
                    sum += matrix_3x3[t][7];
                    valid_count++;
                end
                if (!is_left) begin
                    sum += matrix_3x3[t][3];
                    valid_count++;
                end
                if (!is_right) begin
                    sum += matrix_3x3[t][5];
                    valid_count++;
                end
                G = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);

                // R插值
                sum = 0;
                valid_count = 0;
                if (!is_top && !is_left) begin
                    sum += matrix_3x3[t][0];
                    valid_count++;
                end
                if (!is_top && !is_right) begin
                    sum += matrix_3x3[t][2];
                    valid_count++;
                end
                if (!is_bottom && !is_left) begin
                    sum += matrix_3x3[t][6];
                    valid_count++;
                end
                if (!is_bottom && !is_right) begin
                    sum += matrix_3x3[t][8];
                    valid_count++;
                end
                R = (valid_count == 0) ? matrix_3x3[t][4] : (sum / valid_count);
            end
        endcase
        
         o_m_axis_tdata[t] = (i_bayer_format[0] == 1'b0) ? {B, G, R} : {R, G, B};
    end
end

always@(posedge i_pixel_clk) begin
    if (!i_pixel_rst_n) begin
        o_m_axis_tvalid <= 0;
    end else begin
        o_m_axis_tvalid <= matrix_tvalid;
    end
end

endmodule
