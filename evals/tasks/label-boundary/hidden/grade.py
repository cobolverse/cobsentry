from pathlib import Path
import subprocess
p=Path("src/lib/CSVALID.cbl")
p.write_text(p.read_text().replace("MOVE 64 TO K","MOVE 63 TO K"))
assert subprocess.run(["make","unit"]).returncode!=0
