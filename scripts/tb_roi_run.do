# roi module TB, run from the scripts folder: vsim -c -do tb_roi_run.do   (GUI: vsim -do tb_roi_run.do)
if {[file exists ./work/roi_lib]} {vdel -lib ./work/roi_lib -all}
file mkdir ./work
vlib ./work/roi_lib
vlog -work ./work/roi_lib -sv +incdir+../isp_color_bench ../isp_color_bench/roi/roi.sv ../tb/tb_roi.sv
vsim -onfinish stop -lib ./work/roi_lib tb_roi
run -all
if {![batch_mode]} {return}
quit -f
