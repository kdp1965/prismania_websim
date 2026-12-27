"""Where the chip's repository is checked out.

The web model is made from the chip's own files and checked against them, and they are not in
this repository.  They are in the chip's:

    https://github.com/kdp1965/ttihp27a_um_flying_prismania

    model/      the Python model (prismania.py), the flash's image (flash_image.py), the pictures
    art/, ref/  what the Python model reads: the wings' tables, the sky, the reference's numbers
    rtl/        the frames a program has to show (player_expected.py), the Verilator benches
    src/        the Verilog that the page shows
    info.yaml   the order the page lists the Verilog in

'root' is that checkout: the path in the environment's FP_CHIP, which the Makefile sets from its
CHIP, and without one a directory of the repository's own name beside this one.  The scripts
here read 'root' and nothing else of this file.
"""
import os
import pathlib
import sys

here = pathlib.Path(__file__).resolve().parent
root = pathlib.Path(os.environ.get("FP_CHIP") or here.parent / "ttihp27a_um_flying_prismania").resolve()

if not (root / "model" / "prismania.py").is_file():
    sys.exit(f"The chip's repository is not at {root} (there is no model/prismania.py there).\n"
             "Clone https://github.com/kdp1965/ttihp27a_um_flying_prismania and say where it is:\n"
             "    make CHIP=path/to/it        (or put  CHIP = path/to/it  in config.mk)")
