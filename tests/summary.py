import sys, json, math
rows = []
for l in sys.stdin:
    if l.startswith("{"): rows.append(json.loads(l))
    elif "SCRIPT" in l or "Parse" in l or "res://" in l: print(l.rstrip())
if not rows: sys.exit("no rows")
avg = lambda rs, k: sum(r[k] for r in rs) / max(len(rs), 1)
def show(name, rs):
    if rs: print("%-12s n=%-3d win %3.0f%% (predicted %3.0f%%) | %3.0fs | lost %.1f (predicted %.1f) kia %.2f | targets left %.1f" % (name, len(rs), 100*avg(rs,"win"), 100*avg(rs,"p"), avg(rs,"time"), avg(rs,"lost"), avg(rs,"pl"), avg(rs,"kia"), avg(rs,"left")) + " | front %.0f" % avg(rs,"front"))
show("all", rows)
for lv in range(3): show("level %d" % lv, [r for r in rows if r["level"] == lv])
for lo, hi in [(0,.25),(.25,.5),(.5,.75),(.75,1.01)]: show("p %.2f-%.2f" % (lo,hi), [r for r in rows if lo <= r["p"] < hi])
for n in range(5):
    for solo in (1, 0): show("aces %d%s" % (n, " solo" if solo else " mix"), [r for r in rows if r["aces"] == n and r["solo"] == solo])
print("ms/step %.2f  bad %d  timeouts %d" % (avg(rows,"ms"), sum(r["bad"] for r in rows), sum(r["res"] == 3 for r in rows)))
keys = sorted({k for r in rows for k in r["ev"]})
print("events", {k: round(sum(r["ev"].get(k,0) for r in rows)/len(rows),1) for k in keys})
# 帶正則化的邏輯迴歸：任務成功率，以及每架飛機被擊落的機率
def fit(ys):
    X = [[1.0] + r["x"] for r in rows]
    n = len(X[0])
    w = [0.0]*n
    for _ in range(4000):
        g = [0.0]*n
        for x, y in zip(X, ys):
            p = 1/(1+math.exp(-max(-30, min(30, sum(a*b for a,b in zip(w,x))))))
            for i in range(n): g[i] += (y-p)*x[i]
        w = [a + 0.35*(b/len(rows) - 0.002*a*(i>0)) for i,(a,b) in enumerate(zip(w,g))]
    return [round(a,2) for a in w]
print("FIT ", fit([r["win"] for r in rows]))
print("LOSS", fit([r["lost"]/(4*sum(o != 0 for o in r["roles"])) for r in rows]))
