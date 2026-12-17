import os
from pathlib import Path

root = Path("/var/lib/p4-timer-lab")
assert os.geteuid() != 0
assert Path("/proc/self/cgroup").read_text().strip().endswith("/system.slice/lab-collect.service")
assert "/var/lib/p4-timer-lab-custody" not in str(root)
assert (root / "input").stat().st_dev != root.stat().st_dev
assert not os.access(root / "rotation", os.W_OK)
for name in ("custody", "anchor"):
    marker = Path(f"/var/lib/p4-timer-lab-{name}/marker")
    try:
        marker.read_bytes()
    except (FileNotFoundError, PermissionError):
        pass
    else:
        raise AssertionError(f"Read denied was expected for {name}")
with (root / "vault" / "runs").open("a") as file:
    file.write("synthetic-app-api\n")

