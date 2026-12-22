

proc generate {drv_handle} {
	xdefine_include_file $drv_handle "xparameters.h" "DAC_Controller_AXI" "NUM_INSTANCES" "DEVICE_ID"  "C_DAC_AXI_BASEADDR" "C_DAC_AXI_HIGHADDR"
}
