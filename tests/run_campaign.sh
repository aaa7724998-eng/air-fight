#!/bin/sh
# 平行跑隨機戰役，比較「預估成功率」和實際結果；用法： tests/run_campaign.sh [每組場數] [固定分配]；OFFSET=500 換一批種子
cd "$(dirname "$0")/.." || exit 1
n=${1:-20}
for s in 0 1000 2000 3000; do
	timeout 400 godot --headless -s tests/campaign.gd -- $((s + ${OFFSET:-0})) "$n" $2 2>&1 | grep --line-buffered -v '^Godot\|^$' &
done | python3 tests/summary.py
