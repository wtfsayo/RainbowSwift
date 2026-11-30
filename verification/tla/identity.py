#!/usr/bin/env python3
"""Compile the real Sheet enum + navigate method and compare RN profile route names."""
import json
import pathlib
import subprocess
import sys

out = pathlib.Path(sys.argv[1])
repo = pathlib.Path(__file__).resolve().parents[2]
source = (repo / 'RainbowSwift/App/AppRouter.swift').read_text()

def block(signature):
    start = source.index(signature)
    begin = source.index('{', start)
    depth = 0
    for i in range(begin, len(source)):
        if source[i] == '{': depth += 1
        if source[i] == '}':
            depth -= 1
            if depth == 0: return source[start:i+1]
    raise RuntimeError(signature)

swift = '''import Foundation
typealias SendPrefill = String
typealias SwapPrefill = String
enum PerpsDestination { case search, searchNewPosition, deposit, withdrawal, history, explain, market(String) }
typealias PolymarketPage = String
enum PolymarketDestination { case deposit, withdrawal, event(String), explain }
enum MembershipDestination { case tiers, unstake, stakingLearn, rewardsClaim }
typealias SettingsRoute = String
typealias SettingsAppIcon = String
struct CashFlowScreen { enum Screen { case intro, signIn, setup, addCash, fiatOnRamp } }
struct WalletConnectService { typealias Notice = String }
final class Router {
''' + block('enum Sheet: Identifiable, Equatable') + '''
var sheets: [Sheet] = []
''' + block('private func navigate(_ route: Sheet)') + '''
func run() {
 let a = Sheet.profile(address:"0x1", isPreview:false)
 let b = Sheet.profile(address:"0x2", isPreview:true)
 navigate(a)
 navigate(b)
 let names = sheets.map { route in
  switch route { case .profile(_, let preview): return preview ? "PROFILE_PREVIEW_SHEET" : "PROFILE_SHEET"
                 default: return "other" }
 }
 let result: [String: Any] = ["idsEqual": a.id == b.id, "routes": names]
 let data = try! JSONSerialization.data(withJSONObject: result)
 FileHandle.standardOutput.write(data)
}
}
Router().run()
'''
(out / 'Identity.swift').write_text(swift)
subprocess.run(['swiftc', str(out / 'Identity.swift'), '-o', str(out / 'identity')], check=True)
port = json.loads(subprocess.check_output([str(out / 'identity')]))
js = '''const { StackRouter, CommonActions } = require(process.argv[2]);
const options = {routeNames:['base','PROFILE_SHEET','PROFILE_PREVIEW_SHEET'],routeParamList:{},routeGetIdList:{}};
const router = StackRouter({initialRouteName:'base'});
let state = router.getInitialState(options);
for (const name of ['PROFILE_SHEET','PROFILE_PREVIEW_SHEET']) {
 state = router.getStateForAction(state, CommonActions.navigate({name}), options);
}
console.log(JSON.stringify(state.routes.slice(1).map(r => r.name)));
'''
(out / 'identity.js').write_text(js)
routers = repo.parent / 'tmp/rn-build/rainbow-v2.0.50/node_modules/@react-navigation/routers'
rn = json.loads(subprocess.check_output(['node', str(out / 'identity.js'), str(routers)]))
collision = port['idsEqual']
(out / 'IdentityFacts.tla').write_text('---------------- MODULE IdentityFacts ----------------\n'
    + 'ProfileIDsCollide == ' + ('TRUE' if collision else 'FALSE') + '\n'
    + '=======================================================\n')
print('Extracted profile navigation: port', port['routes'], 'RN', rn, 'IDs collide:', collision, flush=True)
if (port['routes'] == rn) == collision:
    sys.exit('Unexpected profile trace inconsistent with extracted ID equality')
