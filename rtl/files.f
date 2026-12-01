// RTL filelist (paths relative to the repo root)
// MAC accelerator: PE -> 2x2 block -> 4x4 array -> controller -> top
rtl/mac_unit/pe.sv
rtl/mac_unit/2_2_pe.sv
rtl/mac_unit/4_4_pe.sv
rtl/mac_unit/mac_rx_ctrl.sv
rtl/mac_unit/mac_unit_top.sv
// 5-stage RV32I core with custom MAC / VPU instructions
rtl/rv32im_core/pc.v
rtl/rv32im_core/pc_incr.v
rtl/rv32im_core/pc_mux.v
rtl/rv32im_core/fetch_block.v
rtl/rv32im_core/fd_reg.v
rtl/rv32im_core/Decoder.v
rtl/rv32im_core/regfile.v
rtl/rv32im_core/decode_block.v
rtl/rv32im_core/de_reg.v
rtl/rv32im_core/src_mux.v
rtl/rv32im_core/alusrc_bmux.v
rtl/rv32im_core/alu_ctrl.v
rtl/rv32im_core/alu.v
rtl/rv32im_core/vpu.v
rtl/rv32im_core/jubr_ctrl.v
rtl/rv32im_core/pc_adder.v
rtl/rv32im_core/excute_block.v
rtl/rv32im_core/em_reg.v
rtl/rv32im_core/lsu.v
rtl/rv32im_core/mem_sign_extend.v
rtl/rv32im_core/memory_block.v
rtl/rv32im_core/mw_reg.v
rtl/rv32im_core/write_back_mux.v
rtl/rv32im_core/hazard_unit.v
rtl/rv32im_core/core_top.v
rtl/rv32im_core/hart_core_top.v
