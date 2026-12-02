#!/usr/bin/env python3
from hashlib import sha256
from pathlib import Path

root = Path(__file__).resolve().parents[3]
pins = {
    'RainbowSwift/RainbowSwift/App/SwipeNavigatorTabBar.swift': [(105,107,'ba309f2ee23c419c4aee88f6b45fce204575a79bce0dc5442a37678fb460b8fe'), (111,119,'a4ede9fcab511f9e2da8556f86adb8d83e810dd4418c0172c837df06fc7095b1'), (127,132,'f6eb1377b92661a2550444f007c3d956fec5782964a60729d0dd9cbf8122b5a5'), (170,176,'c2ceb10fbe81ae00be786d11e2c9850563d9f86095515b2c99092ea7d76ff595')],
    'rainbow/src/navigation/SwipeNavigator.tsx': [(110,110,'48cfb5ecee3db38c420f7a213473d02fb6d84089b1ae266fca5af2ba48c6c696'), (125,127,'34efab65eca633b4095416d5684925ddcd11bd3f1215701d36a94adcbc41df4a'), (143,145,'3e1ac3ee8a85ed83cfb167b0681cb8e07d2cd31a37b60a94ff59831863dcc373')],
    'rainbow/src/components/tab-bar/dimensions.ts': [(5,6,'f5e94e879386547adc2babe3fef812daf7f45f50e66f3f0720aa34590c324513'), (9,9,'87e30c4ebdc46c3602a60af01c4abf4750b0b9d6914d1bade176dbc496a5a593'), (13,13,'64e5f0c03b3811a42084f162b3a068d94ad177c745f067a3adef8e191fbbcca7')],
    'RainbowSwift/RainbowSwift/DesignSystem/PanModalSheet.swift': [(218,221,'6fa088a6d15283fb5f2a7928b3bf8d6c586933be8c48b1eddb3f85272a240ef7'), (245,275,'d06bfd24623975be04bf39f4bcf0c2eb37fd3d50133f6e7e5eea793be8e859d4'), (323,340,'d53bd6bd228dab8d9e90e87b9a52a127ae41a63cf2aabae7a76414d6e98b7edd'), (384,408,'73b07d25050d7a1b202b850bf4f6e6525165b75a0f4ddd6bfa59416311d79740')],
    'tmp/rn-build/rainbow-v2.0.50/ios/Pods/PanModal/PanModal/Controller/PanModalPresentationController.swift': [(39,39,'2281bf3520e4933479e959d0d579aa6df1a65f05ed0bd47906ffd5db10ed25af'), (100,110,'a5037e564c87ba8f2fe189b36155d4c2a501ec598acef8855cd97d8083e2d6ab'), (150,152,'fdf9883cdc5c7e916da80b0993e2d0efee89d23f35daa583044c6adf0b01d607'), (461,471,'56c343556a3053940cc7812dff977eed9a8dd730e4d60696615de781e51737b6'), (605,618,'4bf07fd78985913ccfd2257eca5a48f83b9e23e05d6be7612012a76e9b81b1e7'), (738,747,'bfd39d6b9c3609a468afe915938a1a30096abad44e59de5673c4a446322a378e'), (795,799,'f0dd004fdbc9b8943c59394a8a5fbe68feae47031d9e508cf35164bbb871bf45')],
}
for path, sections in pins.items():
    lines = (root / path).read_bytes().splitlines(keepends=True)
    for first, last, expected in sections:
        length = last - first + 1
        matches = sum(sha256(b''.join(lines[i:i + length])).hexdigest() == expected
                      for i in range(len(lines) - length + 1))
        if matches != 1:
            raise SystemExit(f'source snippet changed or ambiguous: {path} (original lines {first}-{last}, matches {matches})')
print('source snippet hashes match')
