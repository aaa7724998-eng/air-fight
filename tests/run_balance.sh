#!/bin/sh
# 平行跑 4 組批次對戰並彙整；用法： tests/run_balance.sh [每組場數]
cd "$(dirname "$0")/.." || exit 1
n=${1:-40}
for job in "none 0" "none 1000" "smart 0" "smart 1000"; do
	timeout 110 godot --headless -s tests/balance.gd -- $job "$n" 2>&1 | grep -v '^Godot\|^$' &
done | python3 -c '
import sys, json
rows = {}
for l in sys.stdin:
    if not l.startswith("{"): print(l.rstrip()); continue
    d = json.loads(l); rows.setdefault(d["mode"], []).append(d)
for m, ds in sorted(rows.items()):
    n = sum(d["n"] for d in ds); t = lambda k: sum(d[k] for d in ds)
    ev = {k: round(sum(d["ev"].get(k, 0) for d in ds) / n, 1) for d in ds for k in d["ev"]}
    print(m, "n=%d win %.0f%% lose %.0f%% draw %.0f%% | lost/battle %.2f kia %.2f | %.0fs avg, %d short | orders %.1f | bad %d" % (n, 100*t("win")/n, 100*t("lose")/n, 100*t("draw")/n, t("lost_pilots")/n, t("kia")/n, sum(d["time"]*d["n"] for d in ds)/n, t("short"), t("orders")/n, t("bad")))
    print("  events", ev)
    for k in ("pilot_kills", "pilot_lost"): print("  ", k, {p: sum(d[k].get(p, 0) for d in ds) for p in ("vet", "rookie", "ace", "care")})
if len(rows) != 2 or any(len(v) != 2 for v in rows.values()): sys.exit("missing runs")
'
