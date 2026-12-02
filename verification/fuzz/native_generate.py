#!/usr/bin/env python3
from pathlib import Path
p=Path(__file__).resolve().parent
root=p.parents[1]; rn=root.parent/'rainbow'
source=(rn/'src/features/currency/utils/nativeDisplay.ts').read_text()
currencies=(rn/'src/features/currency/supportedCurrencies.ts').read_text().replace('export const supportedCurrencies','const supportedNativeCurrencies',1)
intl=(rn/'src/helpers/intl.ts').read_text().replace('export function','function')
strings=(rn/'src/helpers/strings.ts').read_text()
currency_source=(rn/'src/features/currency/utils/formatCurrency.ts').read_text()
port=(root/'RainbowSwift/Core/Support/AmountFormatting.swift').read_text()
model=(root/'RainbowSwift/Core/Assets/NativeCurrency.swift').read_text()
def cut(s,a,b):
 assert s.count(a)==1 and s.count(b)==1
 return a+s.split(a,1)[1].split(b,1)[0]
conversion=cut(source,'export const convertAmountToNativeDisplayWorklet = (','\n\n/**\n * @desc convert from amount value to display formatted string\n */\nexport const convertAmountToNativeDisplay =').replace('export const','const',1)
format_number=cut(strings,'export function formatNumber(','\nconst subscriptDigits:').replace('export function','function',1)
fraction=cut(strings,'const subscriptDigits:', '\nexport function toSuperscript(').replace('export function','function')
fraction += strings[strings.index('export function formatFractionWorklet('):strings.index('\n}', strings.index('export function formatFractionWorklet('))+2].replace('export function','function',1)
decimal_string=cut(strings,'export function toDecimalString(', '\nexport function formatFractionWorklet(').replace('export function','function',1)
formatter=currency_source[currency_source.index('type CurrencyFormatterOptions'):].replace('export function','function',1)
def swift_fn(name):
 start=port.index('static func '+name+'('); startbrace=port.index('{',start); depth=1
 for i in range(startbrace+1,len(port)):
  if port[i]=='{':depth+=1
  elif port[i]=='}':
   depth-=1
   if depth==0:return port[start:i+1]
 raise ValueError(name)
model=cut(model,'struct NativeCurrency: Hashable, Identifiable {','  static var selected: NativeCurrency {')+'}'
js='''CURRENCIES
INTL
type NativeCurrencyKey = keyof typeof supportedNativeCurrencies;
CONVERSION
FORMAT_NUMBER
FRACTION
DECIMAL_STRING
const userAssetsStoreManager = { getState: () => ({ currency: 'USD' as NativeCurrencyKey }) };
FORMATTER
let seed=123456789; function rand(){seed=(Math.imul(seed,1664525)+1013904223)>>>0; return seed/4294967296;}
const codes=Object.keys(supportedNativeCurrencies); let text='';
const edges=codes.flatMap(code => ['0','-0.001','-0.0000001','1.005','2.675','-1.005','0.0000001','999999999999999999999','1234567.89'].map(value => [value,code]));
for(let i=0;i<200000+edges.length;i++) {
 const [value,code]=i<edges.length ? edges[i] : [((rand()-.5)*Math.pow(10,Math.floor(rand()*14)-6)).toString(),codes[(i-edges.length)%codes.length]];
 text += `${value}\\t${code}\\t${convertAmountToNativeDisplayWorklet(value,code as NativeCurrencyKey)}\\t${formatCurrency(String(Number(value)),{currency:code as NativeCurrencyKey})}\\n`;
}
await Bun.write(process.argv[2],text);
'''.replace('CURRENCIES',currencies).replace('INTL',intl).replace('CONVERSION',conversion).replace('FORMAT_NUMBER',format_number).replace('FRACTION',fraction).replace('DECIMAL_STRING',decimal_string).replace('FORMATTER',formatter)
(p/'generated-native.ts').write_text(js)
swift='''import Foundation
MODEL
enum AmountFormatting { FUNCS }
let text=try String(contentsOfFile: CommandLine.arguments[1],encoding:.utf8)
let currencies=Dictionary(uniqueKeysWithValues:NativeCurrency.all.map {($0.code,$0)})
var n=0, mismatches=0, negativeZero=0, marketMismatches=0; var examples=[String](), otherExamples=[String]()
for row in text.split(separator:"\\n") {
 let a=row.split(separator:"\\t"); let value=Decimal(string:String(a[0]),locale:Locale(identifier:"en_US_POSIX"))!; let currency=currencies[String(a[1])]!
 let actual=AmountFormatting.nativeDisplay(value,currency:currency)
 if actual != a[2] {
   mismatches += 1
   let rn=String(a[2]); let example="input=\\(a[0]) currency=\\(a[1]) RN=\\(rn) port=\\(actual)"
   if rn.replacingOccurrences(of:"-",with:"") == actual { negativeZero += 1 }
   else if otherExamples.count < 12 { otherExamples.append(example) }
   if examples.count<3 { examples.append(example) }
 }
 let market = AmountFormatting.marketCurrency(Double(String(a[0]))!, currency: currency)
 if market != a[3] {
   marketMismatches += 1
   if marketMismatches <= 12 { print("market input=\\(a[0]) currency=\\(a[1]) RN=\\(a[3]) port=\\(market)") }
 }
 n += 1
}
print("native display mismatches: \\(mismatches)/\\(n); minus-sign-only: \\(negativeZero)")
print("market currency mismatches: \\(marketMismatches)/\\(n)")
for example in examples { print(example) }
for example in otherExamples { print("other: " + example) }
if mismatches>0 || marketMismatches>0 { exit(1) }
'''.replace('MODEL',model).replace('FUNCS','\n'.join(swift_fn(x) for x in ['nativeDisplay','marketCurrency','round','grouped','plainString']))
(p/'generated-native.swift').write_text(swift)
