#==============================================================================
# local_paths_example.do : machine dependent settings, template
#
# Copy this file to local_paths.do (same folder) and set the values of this computer.
# local_paths.do is not handed on (it is in .gitignore); this example is.
# Write paths with forward slashes, without quotes or braces.
# Simulation libraries are set in sim_libs.do (copy of sim_libs_example.do).
#==============================================================================

# folder of vsim.exe, read by run_img_sim.bat; leave it out when vsim is in PATH
set QUESTA_BIN D:/software/Questa/win64

# testbench top to simulate: the file ../tb/<TB_TOP>.sv;
# leave it out when ../tb/ holds only one testbench
set TB_TOP tb_matrix_3x3_gen

# cases of ../tb/tb_case/ to run, one per line: {<case> <vsim arguments of this case>},
# needs TB_TOP tb_isp_color_top; leave it out (or empty) for one run without a case
#set TB_CASES {
#    {DG_SEQ -GEN_BAYER_DG=1 -GFRAME_NUM=10}
#}
