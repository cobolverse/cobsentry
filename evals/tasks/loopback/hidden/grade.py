from pathlib import Path
import sys
sys.path.insert(0,"tests/integration")
from host import DSN, command, run
from listener import listener
calls = [command("INIT"), command("CAPTURE"), command("CAPTURE")]
for value in ["127.0.0.2", "remote.example", "192.0.2.1"]:
    assert run(calls[:1], DSN.replace("127.0.0.1", value))[0].status == 5
