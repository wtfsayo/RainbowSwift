#!/usr/bin/env python3
from pathlib import Path
import re
p=Path(__file__).resolve().parent; root=p.parents[1]; rn=root.parent/'rainbow'
store=(rn/'src/features/perps/stores/hyperliquidAccountStore.ts').read_text()
port=(root/'RainbowSwift/Features/Perps/Data/PerpsStore.swift').read_text()
view=(root/'RainbowSwift/Features/Perps/Account/PerpsNavigator.swift').read_text()
currencies=(rn/'src/features/currency/supportedCurrencies.ts').read_text()
def between(s,a,b):
 assert s.count(a)==1 and b in s.split(a,1)[1],(a,b)
 return s.split(a,1)[1].split(b,1)[0]
block='getBalance: () => {'+between(store,'getBalance: () => {','\n    getPosition:')
assert block.rstrip().endswith(',')
block=block.rstrip()[:-1]
empty='const PERPS_EMPTY_ACCOUNT_DATA = Object.freeze({'+between(store,'export const PERPS_EMPTY_ACCOUNT_DATA = Object.freeze({','\n});')+'\n});'
usd=between(currencies,'  USD: {','\n  EUR: {')
m=re.search(r'decimals:\s*(\d+)',usd); assert m
balance='var availableBalance: Decimal? {'+between(port,'var availableBalance: Decimal? {','\n\n  init(client:')
fallback='private var availableBalance: Decimal {'+between(view,'private var availableBalance: Decimal {','\n')
js='''import { truncateToDecimals } from 'SAFE';
EMPTY
const USD_DECIMALS = USDDECIMALS;
let data: string | null;
const get = () => ({getData: () => data === null ? undefined : {balance: data}});
const actions = { BLOCK };
let seed=0x728171, text='';
const edges=[null,'0','0.001','0.009','0.01','1.999','-0.001','-0.009','-1.999','123456789.999999'];
for(let i=0;i<200000+edges.length;i++) {
 seed=(Math.imul(seed,1664525)+1013904223)>>>0;
 data=i<edges.length ? edges[i] : ((seed%2000000000-1000000000)/1000000).toString();
 text += `${data === null ? 'nil' : data}\\t${actions.getBalance()}\\n`;
}
await Bun.write(process.argv[2],text);
'''.replace('SAFE',str(rn/'src/framework/core/safeMath.ts')).replace('EMPTY',empty).replace('USDDECIMALS',m.group(1)).replace('BLOCK',block)
(p/'generated-perps.ts').write_text(js)
swift='''import Foundation
struct Coin {let coin:String;let total:String;let hold:String}
struct Spot {let balances:[Coin]}
struct Account {let withdrawable:String}
struct Store {
 var abstraction:String?; var spot:Spot?; var accounts:[String:Account]
 BALANCE
}
struct Navigator {
 let store:Store
 FALLBACK
 var value:Decimal { availableBalance }
}
let text=try String(contentsOfFile:CommandLine.arguments[1],encoding:.utf8)
var n=0,mismatches=0; var examples=[String]()
for row in text.split(separator:"\\n") {
 let a=row.split(separator:"\\t"); let missing=a[0] == "nil"
 let rn=Decimal(string:String(a[1]),locale:Locale(identifier:"en_US_POSIX"))!
 let standard=Store(abstraction:missing ? nil : "standard",spot:nil,accounts:missing ? [:] : ["":Account(withdrawable:String(a[0]))])
 let unified=Store(abstraction:"unifiedAccount",spot:missing ? nil : Spot(balances:[Coin(coin:"USDC",total:String(a[0]),hold:"0")]),accounts:[:])
 for store in [standard, unified] {
   let value=Navigator(store:store).value
   if value != rn { mismatches += 1; if examples.count < 12 { examples.append("input=\\(a[0]) mode=\\(store.abstraction ?? "nil") RN=\\(rn) port=\\(value)") } }
   n += 1
 }
}
print("perps available balance mismatches: \\(mismatches)/\\(n)")
for example in examples { print(example) }
if mismatches > 0 { exit(1) }
'''.replace('BALANCE',balance).replace('FALLBACK',fallback)
(p/'generated-perps.swift').write_text(swift)
