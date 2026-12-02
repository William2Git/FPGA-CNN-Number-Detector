# Run from project root, with both MIF files and expected_predictions.hex.
foreach f {image.mif weights.mif expected_predictions.hex accuracy_tb.v} {
    if {![file exists $f]} {error "Missing $f in [pwd]"}
}
if {![file isdirectory work]} {vlib work}
vmap work work
vlog adder.v multiplier.v accumulator.v image_rom.v weights_rom.v convolution.v maxpool_2x2.v maxpool.v fc.v top.v accuracy_tb.v
vsim -voptargs=+acc -L altera_mf_ver work.accuracy_tb
run -all
