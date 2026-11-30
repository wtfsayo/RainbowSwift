#!/usr/bin/env python3
"""Execute extracted Swift router methods against the installed RN StackRouter."""
import itertools
import json
import pathlib
import subprocess
import sys

out = pathlib.Path(sys.argv[1])
repo = pathlib.Path(__file__).resolve().parents[2]
root = repo.parent
text = (repo / 'RainbowSwift/App/AppRouter.swift').read_text()

def method(signature):
    start = text.index(signature)
    begin = text.index('{', start)
    depth = 0
    for pos in range(begin, len(text)):
        if text[pos] == '{':
            depth += 1
        elif text[pos] == '}':
            depth -= 1
            if depth == 0:
                return text[start:pos + 1]
    raise ValueError(signature)

methods = '\n'.join(method(s) for s in (
    'func sheet(at level:', 'func dismissSheet(at level:', 'func dismissTop()',
    'func dismissAll()', 'private func navigate(', 'func replace('))
routes = ['membership', 'swap', 'send', 'changeWallet', 'airdrop', 'staking',
          'rewards', 'polymarket', 'cash', 'profile', 'settings', 'registerENS',
          'airdrops', 'activity', 'icon', 'restore', 'addWallet']
swift = '''import Foundation
enum Sheet: String { case ''' + ', '.join(routes) + ''' }
final class Router {
 var sheets: [Sheet] = []
 var dismissingLevel: Int?
 var sheet: Sheet? { sheets.last }
 func allowsWalletAction() -> Bool { true }
 func dismissNotificationActivityThen(_ action: @escaping () -> Void) -> Bool { false }
''' + methods + '''
 func step(_ action: [String]) {
  switch action[0] {
  case "navigate": navigate(Sheet(rawValue: action[1])!)
  case "replace": replace(Sheet(rawValue: action[1])!)
  case "back": dismissTop()
  case "all": dismissAll()
  case "notification": navigate(Sheet(rawValue: action[1])!)
  case "handoffNavigate": dismissTop(); navigate(Sheet(rawValue: action[1])!)
  default: fatalError("unknown action")
  }
 }
}
let input = FileHandle.standardInput.readDataToEndOfFile()
let sequences = try JSONSerialization.jsonObject(with: input) as! [[[String]]]
var output: [[[String]]] = []
for sequence in sequences {
 let router = Router()
 var trace: [[String]] = []
 for action in sequence { router.step(action); trace.append(router.sheets.map(\\.rawValue)) }
 output.append(trace)
}
let bytes = try JSONSerialization.data(withJSONObject: output)
FileHandle.standardOutput.write(bytes)
'''
(out / 'Port.swift').write_text(swift)
subprocess.run(['swiftc', str(out / 'Port.swift'), '-o', str(out / 'port')], check=True)
js = '''const fs = require('fs');
const {StackRouter, CommonActions, StackActions} = require(process.argv[2]);
const routes = JSON.parse(process.argv[3]);
const options = {routeNames:['base', ...routes], routeParamList:{}, routeGetIdList:{}};
const sequences = JSON.parse(fs.readFileSync(0, 'utf8'));
const output = sequences.map(sequence => {
 const router = StackRouter({initialRouteName:'base'});
 let state = router.getInitialState(options);
 return sequence.map(action => {
  if (action[0] === 'handoffNavigate') {
   state = router.getStateForAction(state, CommonActions.goBack(), options);
   if (!state) throw Error('unexpected rejected handoff pop');
  }
  const a = ['navigate', 'notification', 'handoffNavigate'].includes(action[0]) ? CommonActions.navigate({name:action[1]}) :
            action[0] === 'replace' ? StackActions.replace(action[1]) :
            action[0] === 'all' ? StackActions.popToTop() : CommonActions.goBack();
  const next = router.getStateForAction(state, a, options);
  if (!next) throw Error('unexpected rejected action '+JSON.stringify(action));
  state = next;
  return state.routes.slice(1).map(r => r.name);
 });
});
process.stdout.write(JSON.stringify(output));
'''
(out / 'rn.js').write_text(js)
# Enumerate every enabled event sequence of length <=4 over three distinct routes.
ops = [('navigate', x) for x in routes[:3]] + [('replace', x) for x in routes[:3]] + [('back',), ('all',)]
sequences = [[]]
for length in range(1, 5):
    for seq in itertools.product(ops, repeat=length):
        valid = True
        stack = []
        for action in seq:
            kind = action[0]
            if kind == 'navigate':
                x = action[1]
                stack = stack[:len(stack)-1-stack[::-1].index(x)+1] if x in stack else stack + [x]
            elif not stack:
                valid = False
                break
            elif kind == 'replace':
                stack[-1] = action[1]
            elif kind == 'all':
                stack.clear()
            else:
                stack.pop()
        if valid:
            sequences.append(seq)
# Concrete parent -> child -> back categories from REPLACEMENT_SITES, with local
# presentations collapsed to their outer router parent as documented there.
cases = [('membership', x) for x in ('changeWallet', 'airdrop', 'staking', 'swap')]
cases += [('rewards','changeWallet'), ('polymarket','cash'), ('profile','send'),
          ('settings','send'), ('registerENS','send'), ('airdrops','cash'),
          ('profile','activity')]
sequences.extend([[('navigate', a), ('navigate', b), ('back',)] for a,b in cases])
sequences.append([('navigate','membership'), ('navigate','changeWallet'),
                  ('replace','addWallet'), ('back',)])
sequences.append([('navigate','profile'), ('notification','swap')])
sequences.append([('navigate','membership'), ('navigate','icon'), ('handoffNavigate','settings'), ('back',)])
sequences.append([('navigate','membership'), ('navigate','registerENS'), ('handoffNavigate','activity'), ('back',)])
payload = json.dumps(sequences).encode()
port = json.loads(subprocess.run([str(out / 'port')], input=payload, stdout=subprocess.PIPE, check=True).stdout)
rn = json.loads(subprocess.run(['node', str(out / 'rn.js'), str(root / 'tmp/rn-build/rainbow-v2.0.50/node_modules/@react-navigation/routers'), json.dumps(routes)], input=payload, stdout=subprocess.PIPE, check=True).stdout)
for sequence, p, r in zip(sequences, port, rn):
    if p != r:
        print('FALSIFIED:', sequence, '\nport:', p, '\nRN:', r, file=sys.stderr)
        sys.exit(1)
print(f'Extracted Swift vs installed RN StackRouter: {len(sequences)} sequences matched; '
      f'{len(cases)} mapped call-site traces; actions <= 4, 3 generic IDs.')
