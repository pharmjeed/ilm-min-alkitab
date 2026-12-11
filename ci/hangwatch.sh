#!/bin/bash
# Watches the app on the simulator while the UI tests run: when it keeps a CPU busy for ~8 s (a frozen screen — the
# main thread caught in a loop), records what every thread is doing (`sample`) into hangs/. At most 3 records.
# Usage: bash ci/hangwatch.sh &   (stops itself when the file hangs/.stop appears)
mkdir -p hangs
busy=0; n=0
while [ ! -f hangs/.stop ] && [ $n -lt 3 ]; do
  pid=$(pgrep -f "IlmMinAlKitab.app/IlmMinAlKitab" | head -1)
  if [ -n "$pid" ]; then
    cpu=$(ps -o %cpu= -p "$pid" | tr -d ' ' | cut -d. -f1)
    if [ "${cpu:-0}" -ge 85 ]; then busy=$((busy + 1)); else busy=0; fi
    if [ $busy -ge 4 ]; then
      n=$((n + 1))
      echo "hang $n: pid $pid at ${cpu}% CPU — sampling"
      sample "$pid" 4 -file "hangs/hang-$n.txt" > /dev/null 2>&1
      busy=0
      sleep 20
    fi
  fi
  sleep 2
done
