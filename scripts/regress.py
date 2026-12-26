#!/usr/bin/env python3
"""Build software and run RTL simulation using Vivado XSim."""

from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "build" / "xsim"
FAILURE = re.compile(r"^(?:ERROR:|(?:Fatal|Error):|\[FAIL\])", re.MULTILINE)
UNITS = {
    "alu_tb": "ALL TESTS PASSED",
    "controller_tb": "ALL CONTROLLER TESTS PASSED",
    "decoder_tb": "All decoder tests passed!",
    "imm_gen_tb": "ALL TESTS PASSED",
    "pc_tb": "Testbench finished",
    "ram_tb": "[UNIT PASS] ram_tb",
    "regfile_tb": "ALL TESTS PASSED",
    "uart_rx_tb": "[UNIT PASS] uart_rx_tb",
    "uart_tx_tb": "ALL UART TX TESTS PASSED",
}


def run(args, logfile, success=None):
    log_path = OUTPUT / logfile
    with log_path.open("w", encoding="utf-8") as log:
        result = subprocess.run(args, cwd=OUTPUT, stdout=log, stderr=subprocess.STDOUT)
    result_text = log_path.read_text(encoding="utf-8", errors="replace")
    if result.returncode or FAILURE.search(result_text) or (success and success not in result_text):
        raise RuntimeError(f"{logfile} failed. See {log_path}\n{result_text[-2500:]}")


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for kind, source_dir in (("asm", "test_S"), ("c", "test_C")):
        run(["make", "-B", "-C", str(ROOT / "Test" / source_dir)], f"build_{kind}.log")

    package = ROOT / "rtl" / "cpu_pkg.sv"
    rtl = sorted(path for path in package.parent.glob("*.sv") if path != package)
    testbenches = [ROOT / "sim" / f"{name}.sv" for name in (*UNITS, "top_tb")]
    run(["xvlog", "-sv", str(package), *map(str, rtl + testbenches)], "compile.log")

    for name, marker in UNITS.items():
        run(["xelab", name, "-s", name], f"elab_{name}.log")
        run(["xsim", name, "-runall"], f"{name}.log", marker)
        print(f"PASS {name}", flush=True)

    run(["xelab", "top_tb", "-s", "top_tb"], "elab_top_tb.log")
    programs = {
        "asm": sorted((ROOT / "Test" / "test_S").glob("test_*.S")),
        "c": sorted((ROOT / "Test" / "test_C" / "code").glob("test_*.c")),
    }
    for kind, sources in programs.items():
        for source in sources:
            name = source.stem
            case = f"{name}_{kind}" if name == "test_06_mem_word" else name
            image = ROOT / "build" / kind / f"{name}.hex"
            run(
                ["xsim", "top_tb", "-runall", "-testplusarg", f"HEX={image}",
                 "-testplusarg", f"CASE={case}"],
                f"{case}.log",
                f"[SYSTEM PASS] {case} ",
            )
            print(f"PASS {case}", flush=True)
    print(f"PASS {len(UNITS)} unit and {sum(map(len, programs.values()))} system cases")


if __name__ == "__main__":
    try:
        main()
    except (OSError, RuntimeError) as exc:
        sys.exit(str(exc))
