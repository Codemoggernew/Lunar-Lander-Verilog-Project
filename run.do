onerror {quit -code 1 -f}
vlib work
vlog rtl/trials_world.v rtl/trials_pilot.v rtl/pilot_sqrt.v rtl/trials_flight.v rtl/trials_paths.v rtl/trials_raster.v rtl/crater_scan.v rtl/terrain_scan.v rtl/landing_check.v
vlog -sv sim/tb_final.v
vsim -onfinish stop work.tb_final
run -all
quit -f
