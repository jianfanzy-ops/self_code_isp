# sim_libs_example.do : copy to sim_libs.do, keep the libraries the DUT needs (forward slashes only)

set ANLOGIC_LIB_DIR D:/modeltech64_10.4/anlogic
set ALTERA_LIB_DIR  D:/software/ModelSim/ModelSim10.4/sim_lib_quartus_prime_standard/verilog_libs
set XILINX_LIB_DIR  D:/software/Questa/sim_vivadolib_questa

set SIM_LIBS [list \
    $ANLOGIC_LIB_DIR/PH1           \
    $ALTERA_LIB_DIR/altera_mf_ver  \
    $ALTERA_LIB_DIR/altera_ver     \
    $ALTERA_LIB_DIR/lpm_ver        \
    $ALTERA_LIB_DIR/cyclonev_ver   \
    $XILINX_LIB_DIR/unisims_ver    \
    $XILINX_LIB_DIR/unimacro_ver   \
    $XILINX_LIB_DIR/secureip       \
    $XILINX_LIB_DIR/xpm            \
]
