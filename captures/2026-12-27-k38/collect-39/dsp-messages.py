#!/usr/bin/env python3
"""Reads the recorder's messages (collect-39.sh) and says how fast the audio DSP answers.

    python3 dsp-messages.py FILE
"""
import collections
import re
import sys

NAMES = {"0x1001000": "graph open", "0x1001001": "graph prepare", "0x1001002": "graph start",
         "0x1001003": "graph stop", "0x1001004": "graph close", "0x1001006": "set config",
         "0x1001021": "get state", "0x100100f": "clock request", "0x1001010": "clock release"}
ev = []
for line in open(sys.argv[1], errors="replace"):
    m = re.match(r"\s*(.+?)-(\d+)\s+\[(\d+)\]\s+\S+\s+([\d.]+): (\w+): (.*)", line)
    if m:
        ev.append((float(m[4]), m[5], m[6], m[3]))
# Each CPU has its own ring buffer and the busiest one forgets first: only the
# time that all of them still cover counts.
first = {}
for e in ev:
    first.setdefault(e[3], e[0])
busiest = collections.Counter(e[3] for e in ev).most_common(1)[0][0]
ev = [e for e in ev if e[0] >= first[busiest]]
print(f"{len(ev)} messages, {ev[0][0]:.1f} to {ev[-1][0]:.1f} s")
for name, n in collections.Counter(e[1] for e in ev).most_common():
    print(f"  {name} {n}")
sent, times, refused, other = {}, collections.defaultdict(list), collections.Counter(), collections.Counter()
tx = done = 0
for t, name, rest, _ in ev:
    if name == "qcom_glink_cmd_tx_data" and rest.startswith("tx"):
        tx += 1
    if name == "qcom_glink_cmd_rx_done" and rest.startswith("rx"):
        done += 1
    op = re.search(r"\bop=(0x\w+)", rest)
    if not op:
        continue
    if name.startswith("to_dsp"):
        sent[op[1]] = sent.get(op[1], []) + [t]
        continue
    about, status = re.search(r"about=(0x\w+)", rest)[1], re.search(r"status=(0x\w+)", rest)[1]
    if op[1] in ("0x2001005", "0x2001006", "0x2001007") and sent.get(about):
        # Commands of one kind can overlap (settings of two graphs): oldest first
        times[about].append((t - sent[about].pop(0)) * 1000)
        if status != "0x0":
            refused[about, status] += 1
    else:
        other[name, op[1]] += 1
print("command, answers, median / 99th percentile / longest in ms")
for op, v in sorted(times.items()):
    v.sort()
    print(f"  {op} {NAMES.get(op, ''):14} {len(v):6}  {v[len(v) // 2]:.2f} / {v[int(len(v) * .99)]:.2f} / {v[-1]:.2f}")
print("answers with an error:", dict(refused) or "none")
print("other messages from the DSP:", dict(other))
print("sent, without a matched answer:", {k: len(v) for k, v in sent.items() if v} or "none")
print(f"transport: {tx} sent, {done} taken by the DSP")
