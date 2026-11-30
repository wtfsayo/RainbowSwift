# Empirical capture parity

1123 pairs; 710 fresh, same-width: 259 pass or allowlisted, 451 unallowlisted failures; 413 stale or different-width pairs excluded; 30 fresh pairs have possible screen divergence and remain gated.
382 RN-only and 443 port-only captures are not paired.

Baseline: RN 75 and port 74 eligible independent repeat pairs; minimum 20 per app. Calibrated: True.
Thresholds: per-app p95 OCR geometry + 2pt, or p5 OCR text / SSIM minus 0.03 / 0.02, taking the more permissive app: `{"image_ssim": 0.8984088414914381, "ocr_max_dx": 181.08142857142855, "ocr_max_dy": 418.3499999999999, "ocr_median_dx": 2.0, "ocr_median_dy": 2.0999999999999943, "text_precision": 0.727, "text_recall": 0.6958241758241758}`

Visible text uses Vision OCR at confidence ≥ 0.5; results can contain OCR errors or miss text. Numbers, prices, timestamps and addresses are normalized before multiset comparison.
Possible screen divergence uses a conservative OCR-overlap heuristic and is not proof of automation failure. Other results may still be data, state, capture, or accessibility differences and require screenshot review.

## Top 30 fresh same-width candidate differences (451 unallowlisted failing checkpoints)

### 1. screens/Discover/14-assertVisible.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.538; matched OCR strings 22.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/14-assertVisible.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/14-assertVisible.png`
- RN-only OCR strings: # #%; #%; #x; $# ×2; $# t #% ×2; coinbase wrapped hyperl...; for you markets crypto; tokens >; v#%; vo.
- Port-only OCR strings: #х; $# v #%; $# † #%; + #%; coinbase wrapped hype...; for you; markets crypto; sandisk; tokens ›; v #.
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=218.3, Δy=500.2); $# t #% ⇄ $# v #%: (Δx=0.0, Δy=281.0); $# ⇄ $#: (Δx=214.2, Δy=6.2); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=208.2); $# ₺ #% ⇄ $# ₺ #%: (Δx=5.0, Δy=198.9); for you markets crypto ⇄ markets crypto: (Δx=77.1, Δy=1.1); # #% ⇄ + #%: (Δx=2.6, Δy=65.2); perps › ⇄ perps ›: (Δx=0.1, Δy=8.4); coinbase wrapped hyperl... ⇄ coinbase wrapped hype...: (Δx=0.1, Δy=8.2); вtс ⇄ вtс: (Δx=1.2, Δy=8.0)

### 2. screens/Discover/13-tapOn.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.538; matched OCR strings 22.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/13-tapOn.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/13-tapOn.png`
- RN-only OCR strings: # #%; #%; #x; $# ×2; $# t #% ×2; coinbase wrapped hyperl...; for you markets crypto; tokens >; v#%; vo.
- Port-only OCR strings: #х; $# v #%; $# † #%; + #%; coinbase wrapped hype...; for you; markets crypto; sandisk; tokens ›; v #.
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=218.3, Δy=500.2); $# t #% ⇄ $# v #%: (Δx=0.0, Δy=281.0); $# ⇄ $#: (Δx=214.2, Δy=6.2); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=208.2); $# ₺ #% ⇄ $# ₺ #%: (Δx=5.0, Δy=198.9); for you markets crypto ⇄ markets crypto: (Δx=75.9, Δy=1.1); # #% ⇄ + #%: (Δx=2.6, Δy=65.2); perps › ⇄ perps ›: (Δx=0.1, Δy=8.4); coinbase wrapped hyperl... ⇄ coinbase wrapped hype...: (Δx=0.1, Δy=8.2); вtс ⇄ вtс: (Δx=1.2, Δy=8.0)

### 3. screens/Discover/step-077-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.539; matched OCR strings 22.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/step-077-assertCondition-settle.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/step-077-assertCondition-settle.png`
- RN-only OCR strings: # #%; #%; #x; $# ×2; $# t #% ×2; coinbase wrapped hyperl...; for you markets crypto; tokens >; v#%; vo.
- Port-only OCR strings: #х; $# v #%; $# † #%; + #%; coinbase wrapped hype...; for you; markets crypto; sandisk; tokens ›; v #.
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=218.3, Δy=500.2); $# t #% ⇄ $# v #%: (Δx=0.0, Δy=281.0); $# ⇄ $#: (Δx=214.2, Δy=6.2); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=208.2); $# ₺ #% ⇄ $# ₺ #%: (Δx=5.0, Δy=198.9); for you markets crypto ⇄ markets crypto: (Δx=75.9, Δy=1.1); # #% ⇄ + #%: (Δx=2.6, Δy=65.2); perps › ⇄ perps ›: (Δx=0.1, Δy=8.4); coinbase wrapped hyperl... ⇄ coinbase wrapped hype...: (Δx=0.1, Δy=8.2); вtс ⇄ вtс: (Δx=1.2, Δy=8.0)

### 4. screens/Discover/step-082-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.539; matched OCR strings 22.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/step-082-assertCondition-settle.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/step-082-assertCondition-settle.png`
- RN-only OCR strings: # #%; #%; #x; $# ×2; $# t #% ×2; coinbase wrapped hyperl...; for you markets crypto; tokens >; v#%; vo.
- Port-only OCR strings: #х; $# v #%; $# † #%; + #%; coinbase wrapped hype...; for you; markets crypto; sandisk; tokens ›; v #.
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=218.3, Δy=500.2); $# t #% ⇄ $# v #%: (Δx=0.0, Δy=281.0); $# ⇄ $#: (Δx=214.2, Δy=6.2); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=208.2); $# ₺ #% ⇄ $# ₺ #%: (Δx=5.0, Δy=198.9); for you markets crypto ⇄ markets crypto: (Δx=75.9, Δy=1.1); # #% ⇄ + #%: (Δx=2.6, Δy=65.2); perps › ⇄ perps ›: (Δx=0.1, Δy=8.4); coinbase wrapped hyperl... ⇄ coinbase wrapped hype...: (Δx=0.1, Δy=8.2); вtс ⇄ вtс: (Δx=1.2, Δy=8.0)

### 5. extra/behavior/PredictionEvent/scrolled-after.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_median_dy; SSIM 0.515; matched OCR strings 16.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PredictionEvent/scrolled-after.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PredictionEvent/scrolled-after.png`
- RN-only OCR strings: #%; #h; $#k ×2; <time> nov # ×2; alberto núñez feijóo • #%; maría jesús montero; next prime minister; of spain?; pedro sánchez • #%; yolanda díaz; • alberto núñez feijóo; • maría jesús m; • pedro sánchez
- Port-only OCR strings: # (# bps) ×4; $#m; cuts in #?; hl; how many fed rate; iuu#; nov # at <time> ×2
- Largest matched OCR position deltas: #% ⇄ #%: (Δx=12.7, Δy=94.2); #% ⇄ #%: (Δx=13.9, Δy=93.2); #% ⇄ #%: (Δx=12.6, Δy=93.1); #% ⇄ #%: (Δx=13.9, Δy=86.4); $#m vol ⇄ $#m vol: (Δx=0.0, Δy=69.1); #h ⇄ #h: (Δx=55.8, Δy=33.1); $#m ⇄ $#m: (Δx=49.5, Δy=33.2); $#m ⇄ $#m: (Δx=49.4, Δy=34.8); #% ⇄ #%: (Δx=25.7, Δy=36.8); #w ⇄ #w: (Δx=1.2, Δy=35.8)

### 6. extra/behavior/TabBarEdges/tab-discover.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.526; matched OCR strings 18.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/TabBarEdges/tab-discover.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/TabBarEdges/tab-discover.png`
- RN-only OCR strings: #% ×2; $# r #%; $# t #%; coinbase wrapped hyperl...; for you markets crypto; perps; s#; sandisk; strategyb
- Port-only OCR strings: # #%; #x; #х; $#; $# † #% ×2; + #; a; coinbase wrapped hype...; eth; for you; markets crypto; perps ›; strategy®; вtс
- Largest matched OCR position deltas: $# # #% ⇄ $# # #%: (Δx=0.0, Δy=495.8); $# ⇄ $#: (Δx=4.9, Δy=413.0); kinetiq governance token ⇄ kinetiq governance token: (Δx=0.0, Δy=152.3); $# t #% ⇄ $# † #%: (Δx=0.0, Δy=151.0); strategy inc ⇄ strategy inc: (Δx=0.1, Δy=136.8); strategyb ⇄ strategy®: (Δx=0.0, Δy=136.5); for you markets crypto ⇄ markets crypto: (Δx=92.3, Δy=0.7); $# r #% ⇄ $# † #%: (Δx=0.0, Δy=82.1); $# † #% ⇄ $# † #%: (Δx=0.0, Δy=79.6); $# † #% ⇄ $# † #%: (Δx=0.1, Δy=8.4)

### 7. cash/Setup/19-tapOn.png
Failures: image_ssim,text_precision,ocr_median_dx,ocr_median_dy,ocr_max_dy; SSIM 0.527; matched OCR strings 26.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/cash/Setup/19-tapOn.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/cash/Setup/19-tapOn.png`
- RN-only OCR strings: date of birth; mm/dd/yyyy
- Port-only OCR strings: # ×2; d; er; f; g; h; j; k; l; l'm; m; n; p; q; s; t; the; u; v; w; y; z; х
- Largest matched OCR position deltas: # ⇄ #: (Δx=2.5, Δy=439.4); # ⇄ #: (Δx=66.0, Δy=419.2); # ⇄ #: (Δx=3.9, Δy=361.9); # ⇄ #: (Δx=65.9, Δy=339.2); # ⇄ #: (Δx=60.8, Δy=307.6); done ⇄ done: (Δx=40.7, Δy=306.7); september ⇄ september: (Δx=6.1, Δy=306.3); december ⇄ december: (Δx=6.4, Δy=306.2); # ⇄ #: (Δx=0.1, Δy=306.0); february ⇄ february: (Δx=6.3, Δy=306.0)

### 8. cash/SetupRecovery/19-tapOn.png
Failures: image_ssim,text_precision,ocr_median_dx,ocr_median_dy,ocr_max_dy; SSIM 0.527; matched OCR strings 26.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/cash/SetupRecovery/19-tapOn.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/cash/SetupRecovery/19-tapOn.png`
- RN-only OCR strings: date of birth; mm/dd/yyyy
- Port-only OCR strings: # ×2; d; er; f; g; h; j; k; l; l'm; m; n; p; q; s; t; the; u; v; w; y; z; х
- Largest matched OCR position deltas: # ⇄ #: (Δx=2.5, Δy=439.4); # ⇄ #: (Δx=66.0, Δy=419.2); # ⇄ #: (Δx=3.9, Δy=361.9); # ⇄ #: (Δx=65.9, Δy=339.2); # ⇄ #: (Δx=60.8, Δy=307.6); done ⇄ done: (Δx=40.7, Δy=306.7); september ⇄ september: (Δx=6.1, Δy=306.3); december ⇄ december: (Δx=6.4, Δy=306.2); # ⇄ #: (Δx=0.1, Δy=306.0); february ⇄ february: (Δx=6.3, Δy=306.0)

### 9. extra/behavior/PredictionEvent/content-before.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_median_dy; SSIM 0.531; matched OCR strings 16.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PredictionEvent/content-before.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PredictionEvent/content-before.png`
- RN-only OCR strings: #%; #h; $#k ×2; <time> nov #; <time> nov #, #; alberto núñez feijóo • #%; maría jesús montero; next prime minister; of spain?; pedro sánchez • #%; yolanda díaz; • alberto núñez feijóo; • maría jesús mc; • pedro sánchez
- Port-only OCR strings: # (# bps) ×4; $#m; cuts in #?; hl; how many fed rate; iuu#; nov # at <time> ×2
- Largest matched OCR position deltas: #% ⇄ #%: (Δx=12.6, Δy=94.4); #% ⇄ #%: (Δx=12.6, Δy=93.1); #% ⇄ #%: (Δx=14.0, Δy=92.8); #% ⇄ #%: (Δx=13.7, Δy=86.0); $#m vol ⇄ $#m vol: (Δx=0.0, Δy=69.2); #h ⇄ #h: (Δx=55.8, Δy=33.1); $#m ⇄ $#m: (Δx=49.5, Δy=34.5); $#m ⇄ $#m: (Δx=49.4, Δy=34.8); #% ⇄ #%: (Δx=25.7, Δy=36.8); #w ⇄ #w: (Δx=1.2, Δy=35.8)

### 10. extra/behavior/PredictionEvent/handle-before.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_median_dy; SSIM 0.532; matched OCR strings 16.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PredictionEvent/handle-before.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PredictionEvent/handle-before.png`
- RN-only OCR strings: #%; #h; $#k ×2; <time> nov #; <time> nov #, #; alberto núñez feijóo • #%; maría jesús montero; next prime minister; of spain?; pedro sánchez • #%; yolanda díaz; • alberto núñez feijóo; • maría jesús mc; • pedro sánchez
- Port-only OCR strings: # (# bps) ×4; $#m; cuts in #?; hl; how many fed rate; iuu#; nov # at <time> ×2
- Largest matched OCR position deltas: #% ⇄ #%: (Δx=12.6, Δy=94.4); #% ⇄ #%: (Δx=12.6, Δy=93.1); #% ⇄ #%: (Δx=14.0, Δy=92.8); #% ⇄ #%: (Δx=13.8, Δy=85.9); $#m vol ⇄ $#m vol: (Δx=0.0, Δy=69.2); #h ⇄ #h: (Δx=55.8, Δy=33.1); $#m ⇄ $#m: (Δx=49.5, Δy=34.5); $#m ⇄ $#m: (Δx=49.4, Δy=34.8); #% ⇄ #%: (Δx=25.7, Δy=36.8); #w ⇄ #w: (Δx=1.2, Δy=35.8)

### 11. transactions/SendNft/10-assertVisible.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_median_dy; SSIM 0.787; matched OCR strings 9.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/SendNft/10-assertVisible.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/SendNft/10-assertVisible.png`
- RN-only OCR strings: $#¿# sec; e review; estimated fee ¿; rainbow pooly #; save
- Port-only OCR strings: estimated fee i; rainbow pooly; review; • $#¿$# sec; → save
- Largest matched OCR position deltas: $#¿# sec ⇄ • $#¿$# sec: (Δx=20.4, Δy=1.4); e review ⇄ review: (Δx=20.3, Δy=5.1); rainbow pooly # ⇄ rainbow pooly: (Δx=2.4, Δy=9.6); to: rainbowwallet.eth ⇄ to: rainbowwallet.eth: (Δx=1.2, Δy=8.9); send ⇄ send: (Δx=2.5, Δy=8.9); save ⇄ → save: (Δx=0.0, Δy=8.7); normal ⇄ normal: (Δx=3.8, Δy=1.2); estimated fee ¿ ⇄ estimated fee i: (Δx=0.0, Δy=2.6); rainbow pooly # ⇄ rainbow pooly #: (Δx=1.4, Δy=2.5)

### 12. extra/behavior/FiatOnRamp/scrolled-after.png
Failures: image_ssim,ocr_median_dx,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.812; matched OCR strings 20.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/FiatOnRamp/scrolled-after.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/FiatOnRamp/scrolled-after.png`
- RN-only OCR strings: #%; #h ×2; <time> nov #, #; perp; ~ hyperliquid; вtс
- Port-only OCR strings: -#% #h; <time> nov #; btc perp; hyperliquid; tv
- Largest matched OCR position deltas: perp ⇄ perp: (Δx=254.7, Δy=589.6); #h ⇄ #h: (Δx=59.5, Δy=364.6); <time> nov #, # ⇄ <time> nov #: (Δx=247.2, Δy=0.0); <time> nov #, # ⇄ <time> nov #, #: (Δx=246.0, Δy=0.0); #h ⇄ #h: (Δx=71.0, Δy=4.0); #d ⇄ #d: (Δx=34.3, Δy=2.7); asset type ⇄ asset type: (Δx=0.0, Δy=21.1); ~ hyperliquid ⇄ hyperliquid: (Δx=17.7, Δy=20.8); platform ⇄ platform: (Δx=0.2, Δy=20.3); $# ⇄ $#: (Δx=0.2, Δy=18.4)

### 13. extra/behavior/FiatOnRamp/content-after.png
Failures: image_ssim,ocr_median_dx,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.812; matched OCR strings 20.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/FiatOnRamp/content-after.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/FiatOnRamp/content-after.png`
- RN-only OCR strings: #%; #h ×2; <time> nov #, #; perp; ~ hyperliquid; вtс
- Port-only OCR strings: -#% #h; <time> nov #; btc perp; hyperliquid; tv
- Largest matched OCR position deltas: perp ⇄ perp: (Δx=254.7, Δy=589.6); #h ⇄ #h: (Δx=59.5, Δy=363.2); <time> nov #, # ⇄ <time> nov #: (Δx=247.2, Δy=0.0); <time> nov #, # ⇄ <time> nov #, #: (Δx=246.0, Δy=0.0); #h ⇄ #h: (Δx=71.0, Δy=4.0); #d ⇄ #d: (Δx=34.3, Δy=2.7); asset type ⇄ asset type: (Δx=0.0, Δy=21.1); ~ hyperliquid ⇄ hyperliquid: (Δx=17.7, Δy=20.8); platform ⇄ platform: (Δx=0.2, Δy=20.3); $# ⇄ $#: (Δx=0.1, Δy=17.7)

### 14. extra/behavior/FiatOnRamp/handle-after.png
Failures: image_ssim,text_recall,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.816; matched OCR strings 19.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/FiatOnRamp/handle-after.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/FiatOnRamp/handle-after.png`
- RN-only OCR strings: #%; #h ×3; <time> nov #, #; perp; ~ hyperliquid; вtс
- Port-only OCR strings: -#% #h; <time> nov #; btc perp; hyperliquid; tv
- Largest matched OCR position deltas: perp ⇄ perp: (Δx=254.7, Δy=589.6); #h ⇄ #h: (Δx=58.3, Δy=364.6); <time> nov #, # ⇄ <time> nov #: (Δx=247.2, Δy=0.0); <time> nov #, # ⇄ <time> nov #, #: (Δx=246.0, Δy=0.0); #d ⇄ #d: (Δx=34.3, Δy=2.7); asset type ⇄ asset type: (Δx=0.0, Δy=21.1); ~ hyperliquid ⇄ hyperliquid: (Δx=17.7, Δy=20.8); platform ⇄ platform: (Δx=0.2, Δy=20.3); $# ⇄ $#: (Δx=0.0, Δy=17.1); about ⇄ about: (Δx=1.1, Δy=11.5)

### 15. screens/Discover/19-tapOn.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.849; matched OCR strings 14.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/19-tapOn.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/19-tapOn.png`
- RN-only OCR strings: # #% #h; #% ×4; #h ×2; #m ×2; $# ×3; buys; market stats; sells; transactions; •••
- Port-only OCR strings: #d#; #d¢; $#.€; $#łą; about; created via; creator; ox#c#; protocol; s$#; tm; ·#%
- Largest matched OCR position deltas: #% ⇄ ·#%: (Δx=24.0, Δy=487.6); #h ⇄ #h: (Δx=15.2, Δy=466.6); $# ⇄ s$#: (Δx=6.4, Δy=129.3); $# ⇄ $#: (Δx=5.2, Δy=114.8); #h ⇄ #h: (Δx=81.2, Δy=2.7); #m ⇄ #m: (Δx=31.7, Δy=1.3); #h ⇄ #h: (Δx=29.2, Δy=1.3); #m ⇄ #m: (Δx=29.1, Δy=1.3); #h ⇄ #h: (Δx=22.8, Δy=2.6); buy ethereum ⇄ buy ethereum: (Δx=6.4, Δy=0.0)

### 16. screens/Discover/20-assertVisible.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.849; matched OCR strings 14.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/20-assertVisible.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/20-assertVisible.png`
- RN-only OCR strings: # #% #h; #% ×4; #h ×2; #m ×2; $# ×3; buys; market stats; sells; transactions; •••
- Port-only OCR strings: #d¢; $#.€; $#łą; a; about; created via; creator; ox#c#...#d#; protocol; s$#; tm; ·#%
- Largest matched OCR position deltas: #% ⇄ ·#%: (Δx=24.0, Δy=487.6); #h ⇄ #h: (Δx=15.2, Δy=466.6); $# ⇄ s$#: (Δx=6.4, Δy=129.3); $# ⇄ $#: (Δx=5.2, Δy=114.8); #m ⇄ #m: (Δx=31.7, Δy=1.3); #m ⇄ #m: (Δx=29.1, Δy=0.0); #h ⇄ #h: (Δx=24.1, Δy=1.3); #h ⇄ #h: (Δx=24.1, Δy=0.0); #h ⇄ #h: (Δx=22.8, Δy=2.6); buy ethereum ⇄ buy ethereum: (Δx=6.4, Δy=0.0)

### 17. screens/Discover/step-107-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.849; matched OCR strings 14.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/step-107-assertCondition-settle.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/step-107-assertCondition-settle.png`
- RN-only OCR strings: # #% #h; #% ×4; #h ×2; #m ×2; $# ×3; buys; market stats; sells; transactions; •••
- Port-only OCR strings: #d#; #d¢; $#.€; $#łą; about; created via; creator; ox#c#; protocol; s$#; tm; ·#%
- Largest matched OCR position deltas: #% ⇄ ·#%: (Δx=24.0, Δy=487.6); #h ⇄ #h: (Δx=15.2, Δy=466.6); $# ⇄ s$#: (Δx=6.4, Δy=129.3); $# ⇄ $#: (Δx=5.2, Δy=114.8); #h ⇄ #h: (Δx=81.2, Δy=2.7); #m ⇄ #m: (Δx=31.7, Δy=1.3); #h ⇄ #h: (Δx=29.2, Δy=1.3); #m ⇄ #m: (Δx=29.1, Δy=1.3); #h ⇄ #h: (Δx=22.8, Δy=2.6); buy ethereum ⇄ buy ethereum: (Δx=6.4, Δy=0.0)

### 18. screens/Discover/step-112-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.849; matched OCR strings 14.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/step-112-assertCondition-settle.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/step-112-assertCondition-settle.png`
- RN-only OCR strings: # #% #h; #% ×4; #h ×2; #m ×2; $# ×3; buys; market stats; sells; transactions; •••
- Port-only OCR strings: #d#; #d¢; $#.€; $#łą; about; created via; creator; ox#c#; protocol; s$#; tm; ·#%
- Largest matched OCR position deltas: #% ⇄ ·#%: (Δx=24.0, Δy=487.6); #h ⇄ #h: (Δx=15.2, Δy=466.6); $# ⇄ s$#: (Δx=6.4, Δy=129.3); $# ⇄ $#: (Δx=5.2, Δy=114.8); #m ⇄ #m: (Δx=31.7, Δy=1.3); #m ⇄ #m: (Δx=29.1, Δy=1.3); #h ⇄ #h: (Δx=26.6, Δy=1.3); #h ⇄ #h: (Δx=24.1, Δy=1.3); #h ⇄ #h: (Δx=22.8, Δy=2.6); buy ethereum ⇄ buy ethereum: (Δx=6.4, Δy=0.0)

### 19. transactions/WrapTransaction/25-tapOn.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.857; matched OCR strings 19.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/WrapTransaction/25-tapOn.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/WrapTransaction/25-tapOn.png`
- RN-only OCR strings: # ×2; e review; eth c; fast •; hold to swap; i #; mах
- Port-only OCR strings: #\|; dems of pioh; ea review; eth; fast ^; max; • #
- Largest matched OCR position deltas: # ⇄ #: (Δx=16.0, Δy=445.6); # ⇄ #: (Δx=131.9, Δy=0.0); # ⇄ #: (Δx=131.9, Δy=1.3); # ⇄ #: (Δx=129.3, Δy=1.3); # ⇄ #: (Δx=2.6, Δy=52.1); # eth ⇄ # eth: (Δx=10.1, Δy=0.5); # eth # # weth ⇄ # eth # # weth: (Δx=0.0, Δy=5.1); $# ⇄ $#: (Δx=5.0, Δy=2.3); e review ⇄ ea review: (Δx=2.6, Δy=4.8); fast • ⇄ fast ^: (Δx=3.8, Δy=1.3)

### 20. extra/PushTapAfterRelaunch/x03-marketing-tapped.png
Failures: image_ssim,text_precision,text_recall,no_ocr_geometry_matches; SSIM 0.098; matched OCR strings 0.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/PushTapAfterRelaunch/x03-marketing-tapped.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/PushTapAfterRelaunch/x03-marketing-tapped.png`
- RN-only OCR strings: #; $# ×4; address above to copy it.; buy; copy; ethereum; o:; ox#...# v; receive assets; send; swap; you can also long press your; †#% today; • copy address
- Port-only OCR strings: activity; no transactions yet
- Largest matched OCR position deltas: none

### 21. extra/behavior/PredictionEvent/scrolled-before.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.471; matched OCR strings 12.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PredictionEvent/scrolled-before.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PredictionEvent/scrolled-before.png`
- RN-only OCR strings: $#k ×7; aitor esteban; end date; ernest urtasun; ester muñoz; individual who officially assumes the office; marla vesus montero; miguel tellado; nov #, #; of prime minister of spain by; pepa millán; santiago abascal; show rules >; this market will resolve to the next; v show more; yolanda díaz
- Port-only OCR strings: # (# bps) ×8; # by the fed (including any cuts made; $#m ×7; exact amount of cuts of # basis points in; show more; this market will resolve according to the
- Largest matched OCR position deltas: this market will resolve to the next ⇄ this market will resolve according to the: (Δx=0.0, Δy=70.2); about ⇄ about: (Δx=2.7, Δy=67.5); v show more ⇄ show more: (Δx=11.3, Δy=52.2); $#m ⇄ $#m: (Δx=49.7, Δy=23.0); #% ⇄ #%: (Δx=0.5, Δy=25.7); #% ⇄ #%: (Δx=5.0, Δy=23.7); #% ⇄ #%: (Δx=0.7, Δy=23.1); #% ⇄ #%: (Δx=0.6, Δy=23.1); #% ⇄ #%: (Δx=1.7, Δy=21.9); #% ⇄ #%: (Δx=1.7, Δy=21.8)

### 22. extra/behavior/ConnectedApps/handle-before.png
Failures: image_ssim,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.482; matched OCR strings 1.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/ConnectedApps/handle-before.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/ConnectedApps/handle-before.png`
- RN-only OCR strings: #% today; #>; $# ×4; buy; collectibles; connected apps; copy; ethereum; lj; rainbow pooly; send; swap; test wallet ~; • buy ethereum
- Port-only OCR strings: none
- Largest matched OCR position deltas: no connected apps yet ⇄ no connected apps yet: (Δx=1.1, Δy=771.7)

### 23. extra/behavior/ConnectedApps/content-before.png
Failures: image_ssim,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.482; matched OCR strings 1.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/ConnectedApps/content-before.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/ConnectedApps/content-before.png`
- RN-only OCR strings: #% today; #>; $# ×4; buy; collectibles; connected apps; copy; ethereum; lj; rainbow pooly; send; swap; test wallet ~; • buy ethereum
- Port-only OCR strings: none
- Largest matched OCR position deltas: no connected apps yet ⇄ no connected apps yet: (Δx=1.1, Δy=771.7)

### 24. extra/edge/PolymarketGammaError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.503; matched OCR strings 16.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/PolymarketGammaError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/PolymarketGammaError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: #%; $# + #%; coinbase wrapped hyp...; for you markets crypto; kinetiq governance tok...; layerzero; perps; strategy®; tokens >
- Port-only OCR strings: # #% ×2; #x; #х; $# ×2; $# † #%; coinbase wrapped hy...; eth; for you; kinetiq governance to...; markets crypto; perps >; strategyss; tokens ›; вtс
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=0.1, Δy=208.9); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=152.4); kinetiq governance tok... ⇄ kinetiq governance to...: (Δx=1.3, Δy=151.2); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=151.1); strategy inc ⇄ strategy inc: (Δx=0.1, Δy=136.4); strategy® ⇄ strategyss: (Δx=2.5, Δy=135.9); $# † #% ⇄ $# † #%: (Δx=0.0, Δy=134.5); for you markets crypto ⇄ markets crypto: (Δx=96.2, Δy=0.6); $# + #% ⇄ $# † #%: (Δx=0.0, Δy=81.3); venice token ⇄ venice token: (Δx=0.0, Δy=77.7)

### 25. extra/edge/PerpsClearinghouseError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.510; matched OCR strings 22.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/PerpsClearinghouseError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/PerpsClearinghouseError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: #% ×2; #х; $# t #%; +#%; coinbase wrapped hyp...; kinetiq governance tok...; p; perps ›; san; the juggernaut
- Port-only OCR strings: # #% ×2; #x; $# † #%; . † #%; coinbase wrapped hy...; kinetiq governance to...; perps >
- Largest matched OCR position deltas: $# t #% ⇄ $# † #%: (Δx=0.0, Δy=367.1); $# ⇄ $#: (Δx=0.1, Δy=281.5); kinetiq governance tok... ⇄ kinetiq governance to...: (Δx=1.3, Δy=222.3); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=151.1); pons ⇄ pons: (Δx=0.3, Δy=138.6); $# † #% ⇄ $# † #%: (Δx=0.0, Δy=134.5); venice token ⇄ venice token: (Δx=1.3, Δy=78.8); $# ⇄ $#: (Δx=0.1, Δy=65.1); strategy® ⇄ strategy®: (Δx=1.4, Δy=65.0); strategy inc ⇄ strategy inc: (Δx=0.1, Δy=64.9)

### 26. screens/Discover/02-tapOn.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.510; matched OCR strings 15.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/02-tapOn.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/02-tapOn.png`
- RN-only OCR strings: #%; $# l #%; $# r #%; $# t #%; $# ₺ #%; $o.# # #%; coinbase wrapped hyperl...; for you markets crypto; perps; s# # #%
- Port-only OCR strings: # #%; #x; #х; $# ×4; $# † #% ×2; coinbase wrapped hype...; eth; for you; markets crypto; perps ›; v #; v #% ×2; вtс; † #%
- Largest matched OCR position deltas: $# t #% ⇄ $# † #%: (Δx=0.0, Δy=151.2); $# ₺ #% ⇄ $# † #%: (Δx=0.2, Δy=148.9); $# ⇄ $#: (Δx=1.1, Δy=81.4); for you markets crypto ⇄ markets crypto: (Δx=77.1, Δy=1.1); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=65.0); coinbase wrapped hyperl... ⇄ coinbase wrapped hype...: (Δx=0.1, Δy=10.7); tokens › ⇄ tokens ›: (Δx=1.1, Δy=9.3); cash cat ⇄ cash cat: (Δx=0.0, Δy=8.1); sandisk corporation ⇄ sandisk corporation: (Δx=0.0, Δy=8.0); pons ⇄ pons: (Δx=0.0, Δy=8.0)

### 27. extra/behavior/PerpsNavigator/handle-after.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.517; matched OCR strings 23.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PerpsNavigator/handle-after.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PerpsNavigator/handle-after.png`
- RN-only OCR strings: $# # #% ×4; $# t#%; + #%; hookrfun; markets crypto; s#; v #%
- Port-only OCR strings: # #% ×3; $# ×2; $# r #%; $# v #%; a; coinbase wrapped hype...; markets crvoto; ~; † #
- Largest matched OCR position deltas: $# † #% ⇄ $# † #%: (Δx=0.0, Δy=208.2); $# r #% ⇄ $# r #%: (Δx=0.0, Δy=138.0); sandisk corporation ⇄ sandisk corporation: (Δx=0.0, Δy=79.7); pons ⇄ pons: (Δx=0.0, Δy=79.6); cash cat ⇄ cash cat: (Δx=0.0, Δy=79.5); venice token ⇄ venice token: (Δx=0.1, Δy=79.2); sandisk ⇄ sandisk: (Δx=0.1, Δy=78.0); montra ⇄ montra: (Δx=0.1, Δy=65.6); + #% ⇄ # #%: (Δx=1.3, Δy=65.6); kinetiq governance token ⇄ kinetiq governance token: (Δx=0.0, Δy=64.9)

### 28. extra/behavior/PerpsNavigator/content-after.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.518; matched OCR strings 23.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PerpsNavigator/content-after.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PerpsNavigator/content-after.png`
- RN-only OCR strings: $# # #% ×4; $# t #%; hookrfun; markets crypto; s#; to.#; v #%
- Port-only OCR strings: # #%; $# ×2; $# v #%; $# † #%; a; coinbase wrapped hype...; markets crvoto; t #; ~; † #%
- Largest matched OCR position deltas: $# † #% ⇄ $# † #%: (Δx=0.0, Δy=208.2); $# t #% ⇄ $# † #%: (Δx=5.1, Δy=140.5); $# r #% ⇄ $# r #%: (Δx=0.0, Δy=138.0); v #% ⇄ # #%: (Δx=5.2, Δy=125.6); $# ⇄ $#: (Δx=4.9, Δy=124.2); cash cat ⇄ cash cat: (Δx=0.0, Δy=80.7); sandisk corporation ⇄ sandisk corporation: (Δx=0.0, Δy=79.7); pons ⇄ pons: (Δx=0.0, Δy=79.6); venice token ⇄ venice token: (Δx=0.1, Δy=79.2); sandisk ⇄ sandisk: (Δx=0.1, Δy=78.0)

### 29. extra/LedgerSendTransaction/x06-import-profile.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.521; matched OCR strings 24.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/LedgerSendTransaction/x06-import-profile.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/LedgerSendTransaction/x06-import-profile.png`
- RN-only OCR strings: b; blind sianina enables vour device to annrove; c; enable blind signing; ind; sen; signing.; wer; y; з
- Port-only OCR strings: blind signing enables your device to approve; e; f; learn more; lind; p; pen; r; signing a smart contract transactions.; t; w
- Largest matched OCR position deltas: enabled, you're good to go. ⇄ enabled, you're good to go.: (Δx=3.6, Δy=33.2); press both buttons to enable blind signing ⇄ press both buttons to enable blind signing: (Δx=3.8, Δy=33.0); enable blind signing ⇄ enable blind signing: (Δx=3.8, Δy=33.0); blind sianina enables vour device to annrove ⇄ blind signing enables your device to approve: (Δx=3.8, Δy=33.0); # ⇄ #: (Δx=3.8, Δy=33.0); for transactions. if the device displays ⇄ for transactions. if the device displays: (Δx=5.1, Δy=32.0); ind ⇄ lind: (Δx=1.3, Δy=31.8); import wallet ⇄ import wallet: (Δx=1.3, Δy=26.7); cancel ⇄ cancel: (Δx=0.0, Δy=25.7); oxda...#d#d ⇄ oxda...#d#d: (Δx=1.3, Δy=25.4)

### 30. screens/Discover/03-assertVisible.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.537; matched OCR strings 20.
- RN screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/03-assertVisible.png`
- Port screenshot: `/Users/studio/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/03-assertVisible.png`
- RN-only OCR strings: #%; $# + #%; $# t #% ×2; $# v #%; $# ₺ #%; coinbase wrapped hyperl...; for you markets crypto; s# # #%
- Port-only OCR strings: # #%; $# ×3; $# † #%; coinbase wrapped hype...; for you; markets crypto; v #; v #% ×2; † #%
- Largest matched OCR position deltas: $# ₺ #% ⇄ $# † #%: (Δx=5.3, Δy=353.0); $# # #% ⇄ $# # #%: (Δx=0.0, Δy=208.2); $# † #% ⇄ $# † #%: (Δx=0.0, Δy=151.2); $# ⇄ $#: (Δx=0.2, Δy=78.7); for you markets crypto ⇄ markets crypto: (Δx=77.1, Δy=1.1); coinbase wrapped hyperl... ⇄ coinbase wrapped hype...: (Δx=0.1, Δy=8.2); cash cat ⇄ cash cat: (Δx=0.0, Δy=8.1); вtс ⇄ вtс: (Δx=1.2, Δy=8.0); sandisk corporation ⇄ sandisk corporation: (Δx=0.1, Δy=8.0); pons ⇄ pons: (Δx=0.0, Δy=8.0)

## Excluded stale or different-width pairs

See `matrix.csv` rows where `fresh_same_width` is false; timestamps and widths are included there.

## Potential different screens

See `matrix.csv` rows where `suspected_different_screen` is true. These are not automatically allowlisted.
