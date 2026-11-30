#!/usr/bin/env python3
from pathlib import Path
from native_generate import model, swift_fn
p=Path(__file__).resolve().parent; root=p.parents[1]; rn=root.parent/'rainbow'
price=(rn/'src/helpers/formatAssetPrice.ts').read_text()
strings=(rn/'src/helpers/strings.ts').read_text()
prefix=(p/'generated-native.ts').read_text().split('let seed=123456789;',1)[0]
safe='import {\n  divWorklet'+price.split('import {\n  divWorklet',1)[1].split("} from '@/framework/core/safeMath';",1)[0]+"} from '"+str(rn/'src/framework/core/safeMath.ts')+"';\n"
utils='const subscriptDigits'+strings.split('const subscriptDigits',1)[1].split('\n/*\n  converts',1)[0].replace('export function','function')
body='interface ThresholdConfig'+price.split('interface ThresholdConfig',1)[1].replace('export function','function')
js=prefix+safe+utils+'\n'+body+'''
let seed=0x59871234; function rand(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296;}
const codes=Object.keys(supportedNativeCurrencies); const edges=codes.flatMap(code => [0,0.0001,0.00009999,1,1.2,10,1988.1,30297,999999,1000000,-1,0.000000001234567,1.005].map(value => [value,code] as const)); let text='';
for(let i=0;i<200000+edges.length;i++) {
 const [value,code]=i<edges.length?edges[i]:[(rand()-.1)*Math.pow(10,Math.floor(rand()*19)-10),codes[(i-edges.length)%codes.length]];
 text += `${value}\\t${code}\\t${formatAssetPrice({value,currency:code as NativeCurrencyKey})}\\n`;
}
await Bun.write(process.argv[2],text);
'''
(p/'generated-chart.ts').write_text(js)
swift='''import Foundation
MODEL
enum AmountFormatting { FUNCS }
let text=try String(contentsOfFile:CommandLine.arguments[1],encoding:.utf8)
let currencies=Dictionary(uniqueKeysWithValues:NativeCurrency.all.map {($0.code,$0)})
var mismatches=0,n=0, nonETH=0; var examples=[String](), others=[String]()
for row in text.split(separator:"\\n") {
 let a=row.split(separator:"\\t"); let v=Double(a[0])!; let currency=currencies[String(a[1])]!
 let actual=AmountFormatting.chartPrice(v,currency:currency)
 if actual != a[2] {
   mismatches += 1
   let example="input=\\(a[0]) currency=\\(a[1]) RN=\\(a[2]) port=\\(actual)"
   if a[1] != "ETH" { nonETH += 1; if others.count < 10 { others.append(example) } }
   else if examples.count<4 { examples.append(example) }
 }
 n += 1
}
print("chart price mismatches: \\(mismatches)/\\(n); non-ETH: \\(nonETH)")
for example in examples {print(example)}
for example in others {print("other: " + example)}
if mismatches>0 {exit(1)}
'''.replace('MODEL',model).replace('FUNCS','\n'.join(swift_fn(x) for x in ['chartPrice','round','grouped','plainString']))
(p/'generated-chart.swift').write_text(swift)
