from pathlib import Path
import sys
sys.path.insert(0,"tests/integration")
from host import DSN, command, run
from listener import listener
calls = [command("INIT"), command("CAPTURE"), command("CAPTURE")]
with listener(200, {"X-Sentry-Rate-Limits": "4:span;error;unknown:org"}) as (dsn, seen):
    rows = run(calls, dsn)
    assert rows[1].wait == 4000 and rows[2].status == 7 and len(seen) == 1
