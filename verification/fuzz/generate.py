#!/usr/bin/env python3
from pathlib import Path
import re

here = Path(__file__).resolve().parent
root = here.parents[1]
rn = root.parent / 'rainbow'
pod = root.parent / 'tmp/rn-build/rainbow-v2.0.50/ios/Pods/PanModal/PanModal/Controller/PanModalPresentationController.swift'
port = (root / 'RainbowSwift/DesignSystem/PanModalSheet.swift').read_text()
native = pod.read_text()
tab = (root / 'RainbowSwift/App/SwipeNavigatorTabBar.swift').read_text()
nav = (rn / 'src/navigation/SwipeNavigator.tsx').read_text()
dim = (rn / 'src/components/tab-bar/dimensions.ts').read_text()

def between(s, a, b):
    assert s.count(a) == 1, a
    return s.split(a, 1)[1].split(b, 1)[0]
def func(s, signature):
    start = s.index(signature)
    opening = s.index('{', start)
    depth = 1
    for i in range(opening + 1, len(s)):
        if s[i] == '{': depth += 1
        elif s[i] == '}':
            depth -= 1
            if not depth: return s[start:i+1]
    raise ValueError(signature)

update = between(port, 'let updateDrag: (CGFloat) -> Void = { value in', '\n      let finishDrag:')
assert update.rstrip().endswith('}')
update = update.rstrip()[:-1]
finish = func(port, 'private func finish(velocity:')
finish = finish.replace('private func finish', 'func finish')
apply = func(native, 'func applyTranslation(')
release = func(native, 'func releaseVelocity(')
sensitivity = func(native, 'func isVelocityWithinSensitivityRange(')
nearest = func(native, 'func nearest(to number:')
decision = between(native, '            if isVelocityWithinSensitivityRange(velocity) {', '\n        case .cancelled, .failed:')
decision = 'if isVelocityWithinSensitivityRange(velocity) {' + decision
constants = '\n'.join(re.findall(r'static let (?:overdragDistance|snapMovementSensitivity) = CGFloat\([^\n]+', native))
assert constants.count('static let') == 2
swift = '''import Foundation
func withAnimation(_ animation: Int, _ f: () -> Void) { f() }
enum State { case longForm, shortForm }
struct Presentable { var longFormEnabled: Bool? = true; var allowsDragToDismiss: Bool? = true }
struct Container { struct Bounds { var height: CGFloat = 0 }; var bounds = Bounds() }
final class Native {
 enum Constants { CONSTANTS }
 var yPosition: CGFloat = 0, panExpansionYPosition: CGFloat = 0, anchoredYPosition: CGFloat = 0, shortFormYPosition: CGFloat = 0, longFormYPosition: CGFloat = 0
 var panResistanceY: CGFloat? = nil
 var presentable: Presentable? = Presentable()
 var containerView = Container()
 var target = -1
 func adjust(toYPosition y: CGFloat) { yPosition = y }
 func transition(to state: State, velocity: CGFloat) { target = state == .longForm ? 0 : 1 }
 func dismiss(velocity: CGFloat) { target = 2 }
 APPLY
 RELEASE
 SENSITIVITY
 NEAREST
 func decide(_ velocity: CGFloat) { DECISION }
}
final class Port {
 var allowsDragToDismiss = true, dismissDisabled = false, closing = false, expanded = false
 var dragOffset: CGFloat = 0
 var lastDragTranslation: CGFloat? = nil, dragResistance: CGFloat? = nil
 var animation = 0
 var target = -1
 func close() { target = 2 }
 func update(_ value: CGFloat, height: CGFloat, longHeight: CGFloat, maxHeight: CGFloat) { let anchoredOffset = height - maxHeight; UPDATE }
 FINISH
}
var seed: UInt64 = 0x92519
func random() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / 9007199254740992.0 }
var translationDiff = 0, targetDiff = 0, edgeDiff = 0
var firstTranslation = "", firstTarget = ""
do {
 let a = Native(); let b = Port()
 a.yPosition = -200; a.shortFormYPosition = -200; a.longFormYPosition = -400
 a.panExpansionYPosition = -400; a.anchoredYPosition = -400
 _ = a.applyTranslation(-500); b.update(-500, height: 200, longHeight: 400, maxHeight: 400)
 _ = a.applyTranslation(500); b.update(0, height: 200, longHeight: 400, maxHeight: 400)
 let portPosition = -200 + b.dragOffset
 let av = a.releaseVelocity(for: 0); a.decide(av)
 b.finish(velocity: 0, completed: true, height: 200, longHeight: 400, anchoredOffset: -200)
 print("curated reversal: RN position=\\(a.yPosition) target=\\(a.target); port position=\\(portPosition) target=\\(b.target == 2 ? 2 : (b.expanded ? 0 : 1))")
}
let edgeVelocities: [Double] = [0, -0.0, 299.999999, 300, Double(300).nextUp, 300.000001, -299.999999, -300, -Double(300).nextUp, -300.000001, 1e-200, -1e-200, 1e200, -1e200]
for v in edgeVelocities {
 let a = Native(); let b = Port()
 a.yPosition = -200; a.shortFormYPosition = -200; a.longFormYPosition = -400
 a.panExpansionYPosition = -400; a.anchoredYPosition = -400
 a.decide(a.releaseVelocity(for: v))
 b.finish(velocity: v, completed: true, height: 200, longHeight: 400, anchoredOffset: -200)
 let bt = b.target == 2 ? 2 : (b.expanded ? 0 : 1)
 if a.target != bt { print("velocity boundary mismatch: \\(v) RN=\\(a.target) port=\\(bt)"); edgeDiff += 1 }
}
let n = 200000
for i in 0..<n {
 let maxHeight = 400 + random() * 700
 let longHeight = 100 + random() * (maxHeight - 100)
 let height = 10 + random() * (longHeight - 10)
 let a = Native(); let b = Port()
 a.yPosition = -height; a.shortFormYPosition = -height; a.longFormYPosition = -longHeight
 a.panExpansionYPosition = -longHeight; a.anchoredYPosition = -maxHeight
 var total = 0.0
 for _ in 0..<4 {
   let delta = (random() - 0.5) * 1200
   total += delta
   _ = a.applyTranslation(delta)
   b.update(total, height: height, longHeight: longHeight, maxHeight: maxHeight)
 }
 let pos = -height + b.dragOffset
 if abs(a.yPosition - pos) > 1e-8 {
   translationDiff += 1
   if firstTranslation.isEmpty { firstTranslation = "i=\\(i) max=\\(maxHeight) long=\\(longHeight) short=\\(height) total=\\(total) RN=\\(a.yPosition) port=\\(pos)" }
 }
 let v = (random() - 0.5) * 2000
 let av = a.releaseVelocity(for: v); a.decide(av)
 b.finish(velocity: v, completed: true, height: height, longHeight: longHeight, anchoredOffset: height - maxHeight)
 let bt = b.target == 2 ? 2 : (b.expanded ? 0 : 1)
 if a.target != bt {
   targetDiff += 1
   if firstTarget.isEmpty { firstTarget = "i=\\(i) max=\\(maxHeight) long=\\(longHeight) short=\\(height) total=\\(total) velocity=\\(v) RNpos=\\(a.yPosition) portpos=\\(pos) RN=\\(a.target) port=\\(bt)" }
 }
}
print("pan translation mismatches: \\(translationDiff)/\\(n) \\(firstTranslation)")
print("pan target mismatches: \\(targetDiff)/\\(n) \\(firstTarget)")
if translationDiff != 0 || targetDiff != 0 || edgeDiff != 0 { exit(1) }
'''
for k,v in dict(CONSTANTS=constants,APPLY=apply,RELEASE=release,SENSITIVITY=sensitivity,NEAREST=nearest,DECISION=decision,UPDATE=update,FINISH=finish).items(): swift=swift.replace(k,v)
(here/'generated.swift').write_text(swift)
# Reuse source expressions, with the RN initial width kept distinct from live width.
def line(s, marker):
    matches = [l.strip() for l in s.splitlines() if l.strip().startswith(marker)]
    assert len(matches) == 1, (marker, matches)
    return matches[0]
js='''const fs = require('fs');
let seed = 0x34567; function rand() { seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0; return seed / 4294967296; }
let out = '';
for (let i=0;i<200000;i++) {
 const initialWidth = 300 + rand()*700, deviceWidth = i % 2 ? initialWidth : 300 + rand()*700;
 const bottom = rand()*60, numberOfTabs = 2 + Math.floor(rand()*4), index = Math.floor(rand()*numberOfTabs);
 const initialWindowMetrics = {insets:{bottom}}; const DEVICE_WIDTH = initialWidth;
 DIM1
 DIM2
 DIM3
 DIM4
 NAV1
 NAV2
 const x = tabPillStartPosition + tabWidth * index;
 out += [initialWidth,deviceWidth,bottom,numberOfTabs,index,TAB_BAR_PILL_WIDTH,x].join('\\t')+'\\n';
}
fs.writeFileSync(process.argv[2],out);
'''
for k,v in dict(DIM1=line(dim,'export const TAB_BAR_HORIZONTAL_INSET').replace('export ',''),DIM2=line(dim,'export const TAB_BAR_WIDTH').replace('export ',''),DIM3=line(dim,'export const TAB_BAR_INNER_PADDING').replace('export ',''),DIM4=line(dim,'export const TAB_BAR_PILL_WIDTH').replace('export ',''),NAV1=line(nav,'const tabWidth ='),NAV2=line(nav,'const tabPillStartPosition =')).items(): js=js.replace(k,v)
(here/'generated.js').write_text(js)
# Translate only Swift environment access and route lookup; geometry lines remain from source.
lines = [line(tab, 'let '+x+' =') for x in ('inset','barWidth','tabWidth','pillWidth','pillX')]
expr='\n'.join(lines).replace('TabBarMetrics.windowWidth','deviceWidth').replace('TabBarMetrics.initialWidth','initialWidth').replace('TabBarMetrics.initialInset','safeBottom + 6').replace('TabBarMetrics.innerPadding','CGFloat(4)').replace('CGFloat(tabs.count)','CGFloat(count)').replace('CGFloat(tabs.firstIndex(of: pillTab ?? focused) ?? 0)','CGFloat(index)')
tabSwift='''import Foundation
let text = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
var changed = 0, stable = 0, n = 0; var example = ""
for row in text.split(separator: "\\n") {
 let a = row.split(separator: "\\t").map { Double($0)! }; let initialWidth = a[0], deviceWidth = a[1], safeBottom = a[2], count = Int(a[3]), index = Int(a[4])
 EXPR
 let mismatch = abs(pillWidth-a[5]) > 1e-9 || abs(pillX-a[6]) > 1e-9
 if mismatch { if initialWidth == deviceWidth { stable += 1 } else { changed += 1 }; if example.isEmpty { example = "initial=\\(initialWidth) live=\\(deviceWidth) bottom=\\(safeBottom) tabs=\\(count) index=\\(index) RNwidth=\\(a[5]) portWidth=\\(pillWidth) RNx=\\(a[6]) portX=\\(pillX)" } }
 n += 1
}
print("pill stable-width mismatches: \\(stable)/100000")
print("pill changed-width mismatches: \\(changed)/100000 \\(example)")
if stable != 0 || changed != 0 { exit(1) }
'''.replace('EXPR',expr)
(here/'generated-tab.swift').write_text(tabSwift)
