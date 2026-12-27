# The web model: Flying Prismania's picture in a browser, without simulating the chip.
#
#   make             the page, in build/site: the model as WebAssembly, the flash's image, the
#                    page's files and the sources it shows
#   make check       the C model against the Python model, pixel for pixel (the chip's own show,
#                    both buttons, every program from the flash), then the WebAssembly build
#                    against the C model (checksums of the same frames)
#   make check_rtl   the C model against the RTL in Verilator, for what the Python model does not
#                    say: the first frames after reset, frozen frames, changes of program
#   make time        how long a frame of each program takes: compiled for this machine, and as
#                    WebAssembly under Node
#   make serve       serve build/site at http://localhost:8017/ (PORT=... for another)
#   make clean
#
# The model is made from the chip's own files (its Python model, its pictures, its Verilog), which
# are in the chip's repository and not in this one:
#
#   https://github.com/kdp1965/ttihp27a_um_flying_prismania
#
# CHIP is where that is checked out: by default a directory of that name beside this one.  Say
# another on the command line (make CHIP=path/to/it), or in a file config.mk here, which git
# ignores and which can set any of the names below:
#
#   CHIP   = ../my-checkout-of-the-chip
#   PYTHON = ../my-venv/bin/python
#
# Needs: a Python with numpy and Pillow (what the chip's model runs in), a C compiler, Emscripten
# (emcc) and Node; check_rtl needs Verilator as well (it builds the benches of the chip's rtl/).
-include config.mk

CHIP   ?= ../ttihp27a_um_flying_prismania
PYTHON ?= python3
CC     ?= cc
EMCC   ?= emcc
NODE   ?= node
PORT   ?= 8017

# Without the chip's repository there is nothing to build from: say so, and how to get it.
ifneq ($(MAKECMDGOALS),clean)
ifeq ($(wildcard $(CHIP)/model/prismania.py),)
$(error The chip's repository is not at $(CHIP) (no model/prismania.py there).  Clone https://github.com/kdp1965/ttihp27a_um_flying_prismania beside this directory, or say where it is with CHIP=path/to/it: see the README)
endif
endif

# The scripts find the chip's repository by this (chip_files.py), wherever they are run from.
export FP_CHIP := $(abspath $(CHIP))

# What the page and the benches call in the model.
EXPORTS = _fp_init,_fp_reset,_fp_render,_fp_step,_fp_picture,_fp_rgba,_fp_frame,_fp_frame_number,_fp_light_age,_fp_flash,_fp_flash_size,_fp_flash_present,_fp_program,_fp_set_cycle_frames

MODEL    = fp_model.c fp_model.h build/fp_tables.h
SITE     = $(wildcard site/*)
SOURCES  = $(wildcard $(CHIP)/src/*.v $(CHIP)/src/*.vh) $(CHIP)/info.yaml
PICTURES = $(wildcard $(CHIP)/model/sprites/*.png $(CHIP)/model/sprites/*.txt)
# What the chip's Python model reads when it is loaded: the wings' tables, the sky, the reference's numbers.
PYMODEL  = $(CHIP)/model/prismania.py $(wildcard $(CHIP)/art/*.npy) $(CHIP)/ref/sky.png $(CHIP)/ref/info.json

all: build/site/fp_model.wasm build/site/flash.bin.gz build/site/index.html

# The model's tables, read out of the chip's Python model.
build/fp_tables.h: gen_tables.py chip_files.py $(PYMODEL)
	@mkdir -p build
	$(PYTHON) gen_tables.py build/fp_tables.h

# The flash's image, as the QSPI Pmod is given it: what programs 1 to 7 are read from.
build/flash.bin: $(CHIP)/model/flash_image.py $(PYMODEL) $(PICTURES)
	@mkdir -p build
	$(PYTHON) $(CHIP)/model/flash_image.py build/flash.bin

# The same for the page, packed: 8 MB that is mostly empty.
build/site/flash.bin.gz: build/flash.bin
	@mkdir -p build/site
	gzip -9 -n -c build/flash.bin > build/site/flash.bin.gz

# The model compiled for this machine: the bench that the checks and the timing use.
build/fp_native: $(MODEL) fp_native.c
	$(CC) -O2 -Wall -Wextra -Wno-missing-braces -Ibuild -o build/fp_native fp_model.c fp_native.c

# The model as WebAssembly: one file with nothing to import, which the page loads itself.
build/site/fp_model.wasm: $(MODEL)
	@mkdir -p build/site
	$(EMCC) -O3 -Wall -Wno-missing-braces -Ibuild fp_model.c -o build/site/fp_model.wasm --no-entry \
	    -sSTANDALONE_WASM=1 -sINITIAL_MEMORY=50331648 -sEXPORTED_FUNCTIONS=$(EXPORTS)

# The page's own files and the chip's Verilog that it shows.
build/site/index.html: $(SITE) $(SOURCES) make_site.py chip_files.py
	$(PYTHON) make_site.py build/site

check: build/fp_native build/flash.bin build/site/fp_model.wasm
	$(PYTHON) check_web.py
	sh check_wasm.sh $(NODE)

# The benches are the chip's, built in its rtl/ by its own Makefile with its own settings.
# MAKEOVERRIDES is emptied so that names given on this command line (PYTHON=..., a path that is
# relative to this directory) are not handed on to that Makefile, where they would mean another.
MAKEOVERRIDES =
check_rtl: build/fp_native build/flash.bin
	$(MAKE) -C $(CHIP)/rtl build/obj_player/Vfp_player_tb build/obj_cycle/Vfp_player_tb
	$(PYTHON) check_rtl.py

time: build/fp_native build/flash.bin build/site/fp_model.wasm
	@for program in 0 1 2 3 4 5 6 7; do \
	    echo "program $$program, compiled for this machine, then as WebAssembly under Node:"; \
	    ./build/fp_native flash=build/flash.bin program=$$program time 2400; \
	    $(NODE) time_wasm.mjs build/site/fp_model.wasm flash=build/flash.bin program=$$program time 2400; \
	done

serve: all
	$(PYTHON) -m http.server $(PORT) --bind 127.0.0.1 --directory build/site

clean:
	rm -rf build

.PHONY: all check check_rtl time serve clean
