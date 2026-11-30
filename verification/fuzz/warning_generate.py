#!/usr/bin/env python3
from pathlib import Path
import re
p = Path(__file__).resolve().parent
root = p.parents[1]
rn = (root.parent/'rainbow/src/__swaps__/screens/Swap/hooks/useSwapWarning.ts').read_text()
port = (root/'RainbowSwift/Features/Swap/SwapScreen.swift').read_text()
def between(s, a, b):
    assert s.count(a)==1 and s.count(b)==1, (a,b)
    return s.split(a,1)[1].split(b,1)[0]
enum = 'enum SwapWarningType {' + between(rn,'export enum SwapWarningType {','\n}\n\nexport interface SwapWarning') + '\n}'
codes = re.findall(r'^\s*\w+\s*=\s*(\d+)\s*,', enum, re.MULTILINE)
assert codes
block = 'const quoteError = quote as QuoteError;' + between(rn,'const quoteError = quote as QuoteError;','\n\n      // missing asset native price')
js = '''ENUM
type QuoteError = { error: boolean, error_code?: number };
const I18N_WARNINGS = {titles: new Proxy({}, {get: (_, k) => SwapWarningType[k as any]})};
const colorMap = {};
function warning(quote: QuoteError) { BLOCK }
let seed = 0x8512;
let text = '';
const curated = [0, CODES, 500, -1, 999];
for(let i=0;i<200000;i++) {
 seed = (Math.imul(seed,1664525)+1013904223) >>> 0;
 const code = i < curated.length ? curated[i] : (seed % 1100)-100;
 const result = warning({error:true,error_code:code});
 const type = SwapWarningType[result!.type as any] ?? 'undefined';
 text += `${code}\\t${type}\\n`;
}
await Bun.write(process.argv[2],text);
'''.replace('ENUM',enum).replace('BLOCK',block).replace('CODES', ','.join(codes))
(p/'generated-warning.ts').write_text(js)
switch = 'switch code {' + between(port, 'switch code {', '\n      return (L.t("exchange.quote_errors.')
swift = '''import Foundation
func warning(_ code: Int) -> String {
 let key: String
 SWITCH
 return key
}
let text = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
var outOfDomain=0, n=0, known=0, knownInputs=0; var example=""
for row in text.split(separator:"\\n") {
 let fields=row.split(separator:"\\t"); let code=Int(fields[0])!; let actual=warning(code)
 let inDomain = code == 0 || [CODES].contains(code)
 if inDomain { knownInputs += 1 }
 if actual != fields[1] {
   if inDomain { known += 1 }
   else { outOfDomain += 1; if example.isEmpty { example="code=\\(code) RN=\\(fields[1]) port=\\(actual)" } }
 }
 n += 1
}
print("quote error mappings, named codes and zero: \\(known)/\\(knownInputs) mismatches")
print("quote error mappings, other codes (ungated): \\(outOfDomain)/\\(n-knownInputs) mismatches; \\(example)")
if known > 0 { exit(1) }
'''.replace('SWITCH',switch).replace('CODES', ','.join(codes))
(p/'generated-warning.swift').write_text(swift)
