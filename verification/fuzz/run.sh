#!/bin/bash
set -u
export PYTHONDONTWRITEBYTECODE=1
cd "$(dirname "$0")"
cleanup() { rm -f generated.swift generated-tab.swift generated.js pan-check tab-check cases.tsv generated-format.ts generated-format.swift format-check format-cases.tsv generated-warning.ts generated-warning.swift warning-check warning-cases.tsv generated-native.ts generated-native.swift native-check native-cases.tsv generated-chart.ts generated-chart.swift chart-check chart-cases.tsv generated-perps.ts generated-perps.swift perps-check perps-cases.tsv; }
trap cleanup EXIT
python3 generate.py || exit 1
python3 format_generate.py || exit 1
python3 warning_generate.py || exit 1
python3 native_generate.py || exit 1
python3 chart_generate.py || exit 1
python3 perps_generate.py || exit 1
swiftc -O generated.swift -o pan-check || exit 1
swiftc -O generated-tab.swift -o tab-check || exit 1
swiftc -O generated-format.swift -o format-check || exit 1
swiftc -O generated-warning.swift -o warning-check || exit 1
swiftc -O generated-native.swift -o native-check || exit 1
swiftc -O generated-chart.swift -o chart-check || exit 1
swiftc -O generated-perps.swift -o perps-check || exit 1
bun generated.js cases.tsv || exit 1
bun generated-format.ts format-cases.tsv || exit 1
bun generated-warning.ts warning-cases.tsv || exit 1
bun generated-native.ts native-cases.tsv || exit 1
bun generated-chart.ts chart-cases.tsv || exit 1
bun generated-perps.ts perps-cases.tsv || exit 1
status=0
./pan-check || status=1
./tab-check cases.tsv || status=1
./format-check format-cases.tsv || status=1
./warning-check warning-cases.tsv || status=1
./native-check native-cases.tsv || status=1
./chart-check chart-cases.tsv || status=1
./perps-check perps-cases.tsv || status=1
exit "$status"
