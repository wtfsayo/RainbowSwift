#!/usr/bin/env python3
from pathlib import Path
p = Path(__file__).resolve().parent
root = p.parents[1]
rn = root.parent / 'rainbow'
util = (rn/'src/helpers/utilities.ts').read_text()
row = (rn/'src/components/asset-list/RecyclerAssetList2/FastComponents/FastBalanceCoinRow.tsx').read_text()
port = (root/'RainbowSwift/Core/Support/AmountFormatting.swift').read_text()

def fn(source, start, end):
    assert source.count(start) == 1 and source.count(end) == 1
    return start + source.split(start,1)[1].split(end,1)[0]

def swift_fn(signature):
    start = port.index(signature)
    opening = port.index('{', start)
    depth = 1
    for i in range(opening+1, len(port)):
        if port[i] == '{': depth += 1
        elif port[i] == '}':
            depth -= 1
            if depth == 0: return port[start:i+1]
    raise ValueError(signature)

significant = fn(util, 'export function toSignificantDigits(', '\nexport function truncateToDecimalsWithThreshold(').replace('export function','function',1)
formatting = fn(row, 'function formatPercentageString(', '\ninterface MemoizedBalanceCoinRowProps')
bignumber = root.parent/'tmp/rn-build/rainbow-v2.0.50/node_modules/bignumber.js/bignumber.mjs'
js = '''import BigNumber from 'BIGNUMBER';
type BigNumberish = number | string | BigNumber;
SIGNIFICANT
FORMATTING
let seed = 0x12345678;
function random() { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed / 4294967296; }
let lines = '';
const edges = ['0','-0','0.01','-0.01','0.009999999','-0.009999999','1.005','-1.005','999.5','999500000000000000000','1000000000000000000000','-1000000000000000000000','1200000000000000000000','0.000000000000001','1.234567890123456789'];
for (let i=0; i<200000+edges.length; i++) {
 const v = i < edges.length ? edges[i] : ((random() - .5) * Math.pow(10, Math.floor(random() * 19)-9)).toString();
 lines += v+'\\t'+formatPercentChange(v)+'\\n';
}
await Bun.write(process.argv[2],lines);
'''.replace('BIGNUMBER',str(bignumber)).replace('SIGNIFICANT',significant).replace('FORMATTING',formatting)
(p/'generated-format.ts').write_text(js)
funcs = '\n'.join(swift_fn('static func '+name+'(') for name in ['significantDigits','percentChange','round','plainString'])
swift = '''import Foundation
enum AmountFormatting {
 FUNCS
}
let lines = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
var mismatches = 0, n = 0
var examples = [String]()
for line in lines.split(separator:"\\n") {
 let parts = line.split(separator:"\\t", omittingEmptySubsequences:false)
 let value = Double(parts[0])!
 let result = AmountFormatting.percentChange(value)
 if result != parts[1] {
   mismatches += 1
   if examples.count < 12 { examples.append("input=\\(parts[0]) RN=\\(parts[1]) port=\\(result)") }
 }
 n += 1
}
print("row percent formatting mismatches: \\(mismatches)/\\(n)")
for example in examples { print(example) }
if mismatches > 0 { exit(1) }
'''.replace('FUNCS',funcs)
(p/'generated-format.swift').write_text(swift)
