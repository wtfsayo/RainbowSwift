# Empirical capture parity

1500 pairs; 1476 fresh, same-width: 759 pass or allowlisted, 717 unallowlisted failures; 24 stale or different-width pairs excluded; 140 fresh pairs have possible screen divergence and remain gated.
136 RN-only and 153 port-only captures are not paired.

Baseline: RN 75 and port 74 eligible independent repeat pairs; minimum 20 per app. Calibrated: True.
Thresholds: per-app p95 OCR geometry + 2pt, or p5 OCR text / SSIM minus 0.03 / 0.02, taking the more permissive app: `{"image_ssim": 0.8984088414914381, "ocr_max_dx": 181.08142857142855, "ocr_max_dy": 418.3499999999999, "ocr_median_dx": 2.0, "ocr_median_dy": 2.0999999999999943, "text_precision": 0.727, "text_recall": 0.6958241758241758}`

Visible text uses Vision OCR at confidence ≥ 0.5; results can contain OCR errors or miss text. Numbers, prices, timestamps and addresses are normalized before multiset comparison.
Possible screen divergence uses a conservative OCR-overlap heuristic and is not proof of automation failure. Other results may still be data, state, capture, or accessibility differences and require screenshot review.

## Top 30 fresh same-width candidate differences (717 unallowlisted failing checkpoints)

### 1. extra/behavior/DiscoverSheetScroll/step-032-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.421; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/DiscoverSheetScroll/step-032-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/DiscoverSheetScroll/step-032-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: #%; #x; $# t #%; $# ₺#%; $o.# r #%; $o.# v #%; hype; kinetiq governance tok...; tokens ›
- Port-only OCR strings: #х; $#; $# # #%; $o.# # #%; kinetiq governance to...; tokens >; † #%; ₺ #%
- Largest matched OCR position deltas: $# ₺#% ⇄ $# # #%: (Δx=6.4, Δy=480.3); $# ₺ #% ⇄ $# ₺ #%: (Δx=6.4, Δy=289.7); #x ⇄ #x: (Δx=220.6, Δy=61.0); $# t #% ⇄ $o.# # #%: (Δx=0.0, Δy=132.1); perps › ⇄ perps ›: (Δx=1.5, Δy=62.2); pons ⇄ pons: (Δx=0.6, Δy=61.6); cash cat ⇄ cash cat: (Δx=0.0, Δy=61.0); aero ⇄ aero: (Δx=0.0, Δy=61.0); вtс ⇄ вtс: (Δx=0.0, Δy=61.0); tokens › ⇄ tokens >: (Δx=1.2, Δy=60.9)

### 2. extra/behavior/DiscoverSheetScroll/d3-back.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx,ocr_max_dy; SSIM 0.422; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/DiscoverSheetScroll/d3-back.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/DiscoverSheetScroll/d3-back.png`
- RN-only OCR strings: #%; #x; $# t #%; $# ₺#%; $o.# r #%; $o.# v #%; hype; kinetiq governance tok...; tokens ›
- Port-only OCR strings: #х; $#; $# # #%; $o.# # #%; kinetiq governance to...; tokens >; † #%; ₺ #%
- Largest matched OCR position deltas: $# ₺#% ⇄ $# # #%: (Δx=6.4, Δy=480.3); $# ₺ #% ⇄ $# ₺ #%: (Δx=6.4, Δy=289.7); #x ⇄ #x: (Δx=220.6, Δy=61.0); $# t #% ⇄ $o.# # #%: (Δx=0.0, Δy=132.1); perps › ⇄ perps ›: (Δx=1.5, Δy=62.2); pons ⇄ pons: (Δx=0.6, Δy=61.6); cash cat ⇄ cash cat: (Δx=0.0, Δy=61.0); aero ⇄ aero: (Δx=0.0, Δy=61.0); вtс ⇄ вtс: (Δx=0.0, Δy=61.0); tokens › ⇄ tokens >: (Δx=1.2, Δy=60.9)

### 3. dapp-connections/WalletConnect/step-042-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_median_dy; SSIM 0.326; matched OCR strings 1.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/dapp-connections/WalletConnect/step-042-assertCondition-settle.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/dapp-connections/WalletConnect/step-042-assertCondition-settle.png`
- RN-only OCR strings: bx-test-dapp.vercel.ar x
- Port-only OCR strings: connect wallet; do not use an actual wallet on this dapp.; for testing purposes only.; test dapp; •bx-test-dapp.vercel.apr c
- Largest matched OCR position deltas: bx-test-dapp.vercel.ar x ⇄ •bx-test-dapp.vercel.apr c: (Δx=14.1, Δy=2.6)

### 4. extra/behavior/DiscoverSheetScroll/d4-scroll1.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.420; matched OCR strings 21.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/DiscoverSheetScroll/d4-scroll1.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/DiscoverSheetScroll/d4-scroll1.png`
- RN-only OCR strings: $# r #%; $# t #%; $# v #%; $o.# # #%; $o.#g# ₺ #ąś; + #%; j; velvet; ₺ #%
- Port-only OCR strings: $#; $# # #%; $# † #%; $o.#g# ₺ #%; hype; v #% ×3
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=0.1, Δy=449.8); $# ₺ #% ⇄ $# ₺ #%: (Δx=0.0, Δy=414.0); # #% ⇄ # #%: (Δx=7.6, Δy=378.6); $# r #% ⇄ $# # #%: (Δx=0.0, Δy=200.7); ₺ #% ⇄ v #%: (Δx=8.9, Δy=160.0); $# ⇄ $#: (Δx=0.1, Δy=90.6); $# v #% ⇄ $# v #%: (Δx=0.0, Δy=90.1); pepe ⇄ pepe: (Δx=0.7, Δy=56.4); montra ⇄ montra: (Δx=0.9, Δy=55.5); unseen ⇄ unseen: (Δx=0.0, Δy=54.7)

### 5. extra/behavior/DiscoverSheetScroll/step-036-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.420; matched OCR strings 21.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/DiscoverSheetScroll/step-036-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/DiscoverSheetScroll/step-036-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: $# r #%; $# t #%; $# v #%; $o.# # #%; $o.#g# ₺ #ąś; + #%; j; velvet; ₺ #%
- Port-only OCR strings: $#; $# # #%; $# † #%; $o.#g# ₺ #%; hype; v #% ×3
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=0.1, Δy=449.8); $# ₺ #% ⇄ $# ₺ #%: (Δx=0.0, Δy=414.0); # #% ⇄ # #%: (Δx=7.6, Δy=378.6); $# r #% ⇄ $# # #%: (Δx=0.0, Δy=200.7); ₺ #% ⇄ v #%: (Δx=8.9, Δy=160.0); $# ⇄ $#: (Δx=0.1, Δy=90.6); $# v #% ⇄ $# v #%: (Δx=0.0, Δy=90.1); pepe ⇄ pepe: (Δx=0.7, Δy=56.4); montra ⇄ montra: (Δx=0.9, Δy=55.5); unseen ⇄ unseen: (Δx=0.0, Δy=54.7)

### 6. extra/behavior/DiscoverSheetScroll/step-026-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx; SSIM 0.423; matched OCR strings 20.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/DiscoverSheetScroll/step-026-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/DiscoverSheetScroll/step-026-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: #%; #x; $# t #%; $# v; $# ₺#%; $o.# r #%; $o.# v #%; hype; kinetiq governance tok...; tokens ›; ₺ #%
- Port-only OCR strings: #х; $#; $# # #%; $# ₺ #%; $o.# † #%; + #% ×2; kinetiq governance to...; tokens >
- Largest matched OCR position deltas: $o.# v #% ⇄ $# ₺ #%: (Δx=0.0, Δy=274.4); #x ⇄ #x: (Δx=223.1, Δy=61.0); $# t #% ⇄ $o.# † #%: (Δx=0.0, Δy=132.1); perps › ⇄ perps ›: (Δx=1.5, Δy=62.2); pons ⇄ pons: (Δx=0.6, Δy=61.6); tokens › ⇄ tokens >: (Δx=1.2, Δy=61.0); cash cat ⇄ cash cat: (Δx=0.0, Δy=61.0); aero ⇄ aero: (Δx=0.0, Δy=61.0); вtс ⇄ вtс: (Δx=0.0, Δy=61.0); $# ⇄ $#: (Δx=0.1, Δy=60.2)

### 7. extra/behavior/PerpsExplore/px3-scroll2.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.595; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PerpsExplore/px3-scroll2.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PerpsExplore/px3-scroll2.png`
- RN-only OCR strings: # v #; $# † #%; $# ₺ #% ×2; $#g# ₺ #%; ether.fi governance token; for you markets crypto; l #%
- Port-only OCR strings: #%; $# ×2; $# t #%; $# v #%; $o.#g# ₺ #%; dory; ether.fi governance to...; for you; j; \| markets crypto; · #%; ą; † #%
- Largest matched OCR position deltas: # v # ⇄ $# v #%: (Δx=8.9, Δy=498.0); l #% ⇄ † #%: (Δx=29.2, Δy=218.0); ₺ #% ⇄ ₺ #%: (Δx=1.3, Δy=145.7); for you markets crypto ⇄ \| markets crypto: (Δx=75.1, Δy=6.4); $# ₺ #% ⇄ $# ₺ #%: (Δx=0.1, Δy=72.4); aztec ⇄ aztec: (Δx=1.3, Δy=69.8); layerzero ⇄ layerzero: (Δx=0.1, Δy=69.6); velvet ⇄ velvet: (Δx=0.1, Δy=69.5); $#g# ₺ #% ⇄ $o.#g# ₺ #%: (Δx=0.0, Δy=68.7); pepe ⇄ pepe: (Δx=0.4, Δy=68.7)

### 8. extra/behavior/PerpsExplore/step-026-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.595; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PerpsExplore/step-026-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PerpsExplore/step-026-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: # v #; $# † #%; $# ₺ #% ×2; $#g# ₺ #%; ether.fi governance token; for you markets crypto; l #%
- Port-only OCR strings: #%; $# ×2; $# t #%; $# v #%; $o.#g# ₺ #%; dory; ether.fi governance to...; for you; j; \| markets crypto; · #%; ą; † #%
- Largest matched OCR position deltas: # v # ⇄ $# v #%: (Δx=8.9, Δy=498.0); l #% ⇄ † #%: (Δx=29.2, Δy=218.0); ₺ #% ⇄ ₺ #%: (Δx=1.3, Δy=145.7); for you markets crypto ⇄ \| markets crypto: (Δx=75.1, Δy=6.4); $# ₺ #% ⇄ $# ₺ #%: (Δx=0.1, Δy=72.4); aztec ⇄ aztec: (Δx=1.3, Δy=69.8); layerzero ⇄ layerzero: (Δx=0.1, Δy=69.6); velvet ⇄ velvet: (Δx=0.1, Δy=69.5); $#g# ₺ #% ⇄ $o.#g# ₺ #%: (Δx=0.0, Δy=68.7); pepe ⇄ pepe: (Δx=0.4, Δy=68.7)

### 9. extra/edge/PolymarketClosed/predictions.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx; SSIM 0.596; matched OCR strings 25.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/PolymarketClosed/predictions.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/PolymarketClosed/predictions.png`
- RN-only OCR strings: #% benjamin netan...; #% game # winner ×2; #% novembe; +; bitcoin above; ceasefire; continues thro; december?; dota #:; fed decision in; gamerlegion vs; on december #?; rise (bo#) - dr...
- Port-only OCR strings: #% above $#.; #% benjamin net...; #% game # win...; #% match winner; - dreamleague...; ceasetire; december #; dota #: #win vs; fed decision; froglings (b#); h# average; in december?; rental price in
- Largest matched OCR position deltas: israel x iran ⇄ israel x iran: (Δx=194.1, Δy=6.5); ceasefire ⇄ ceasetire: (Δx=194.0, Δy=6.1); on december #? ⇄ december #: (Δx=193.8, Δy=12.5); #% benjamin netan... ⇄ #% benjamin net...: (Δx=0.1, Δy=38.5); #% gadi eizenkot ⇄ #% gadi eizenkot: (Δx=0.0, Δy=27.8); browse ⇄ browse: (Δx=2.4, Δy=8.1); portfolio ⇄ portfolio: (Δx=3.7, Δy=7.8); #% # bps increase ⇄ #% # bps increase: (Δx=0.1, Δy=7.5); israel after the ⇄ israel after the: (Δx=0.3, Δy=7.4); #% game # winner ⇄ #% game # win...: (Δx=1.2, Δy=6.5)

### 10. extra/edge/PolymarketClosed/step-027-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx; SSIM 0.596; matched OCR strings 25.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/PolymarketClosed/step-027-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/PolymarketClosed/step-027-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: #% benjamin netan...; #% game # winner ×2; #% novembe; +; bitcoin above; ceasefire; continues thro; december?; dota #:; fed decision in; gamerlegion vs; on december #?; rise (bo#) - dr...
- Port-only OCR strings: #% above $#.; #% benjamin net...; #% game # win...; #% match winner; - dreamleague...; ceasetire; december #; dota #: #win vs; fed decision; froglings (b#); h# average; in december?; rental price in
- Largest matched OCR position deltas: israel x iran ⇄ israel x iran: (Δx=194.1, Δy=6.5); ceasefire ⇄ ceasetire: (Δx=194.0, Δy=6.1); on december #? ⇄ december #: (Δx=193.8, Δy=12.5); #% benjamin netan... ⇄ #% benjamin net...: (Δx=0.1, Δy=38.5); #% gadi eizenkot ⇄ #% gadi eizenkot: (Δx=0.0, Δy=27.8); browse ⇄ browse: (Δx=2.4, Δy=8.1); portfolio ⇄ portfolio: (Δx=3.7, Δy=7.8); #% # bps increase ⇄ #% # bps increase: (Δx=0.1, Δy=7.5); israel after the ⇄ israel after the: (Δx=0.3, Δy=7.4); #% game # winner ⇄ #% game # win...: (Δx=1.2, Δy=6.5)

### 11. transactions/SwapTransaction/21-assertVisible.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.788; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/SwapTransaction/21-assertVisible.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/SwapTransaction/21-assertVisible.png`
- RN-only OCR strings: "eum; #; % inc; ) $#.; dai; est. net; eth ^; net; v mi; м¿
- Port-only OCR strings: #\|; %; est. net.; o dai; preum; seth; • $#
- Largest matched OCR position deltas: eth ⇄ eth: (Δx=27.9, Δy=431.9); # ⇄ #: (Δx=0.2, Δy=112.4); # - # gwei ⇄ # - # gwei: (Δx=11.6, Δy=19.0); custom ⇄ custom: (Δx=11.5, Δy=17.9); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.9); fast ⇄ fast: (Δx=11.4, Δy=17.8); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.8); urgent ⇄ urgent: (Δx=12.7, Δy=17.7); normal ⇄ normal: (Δx=11.5, Δy=16.8); dai ⇄ o dai: (Δx=12.7, Δy=1.3)

### 12. transactions/SwapTransaction/18-tapOn.png
Failures: image_ssim,text_recall,ocr_median_dx,ocr_median_dy,ocr_max_dy; SSIM 0.789; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/SwapTransaction/18-tapOn.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/SwapTransaction/18-tapOn.png`
- RN-only OCR strings: "eum; % inc; ) $#.; dai •; est. net; eth c; net; v mi; м¿
- Port-only OCR strings: %; est. net.; o dai; preum; seth; • $#
- Largest matched OCR position deltas: eth ⇄ eth: (Δx=28.0, Δy=432.1); dai ⇄ dai: (Δx=26.6, Δy=280.7); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.9); fast ⇄ fast: (Δx=11.4, Δy=17.8); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.8); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.8); urgent ⇄ urgent: (Δx=12.7, Δy=17.7); custom ⇄ custom: (Δx=11.4, Δy=17.6); normal ⇄ normal: (Δx=11.4, Δy=16.5); # ⇄ #: (Δx=0.0, Δy=3.8)

### 13. transactions/SwapTransaction/step-108-assertCondition-settle.png
Failures: image_ssim,text_recall,ocr_median_dx,ocr_median_dy,ocr_max_dy; SSIM 0.789; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/SwapTransaction/step-108-assertCondition-settle.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/SwapTransaction/step-108-assertCondition-settle.png`
- RN-only OCR strings: "eum; % inc; ) $#.; dai •; est. net; eth c; net; v mi; м¿
- Port-only OCR strings: %; est. net.; o dai; preum; seth; • $#
- Largest matched OCR position deltas: eth ⇄ eth: (Δx=28.0, Δy=432.1); dai ⇄ dai: (Δx=26.6, Δy=280.7); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.9); fast ⇄ fast: (Δx=11.4, Δy=17.8); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.8); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.8); urgent ⇄ urgent: (Δx=12.7, Δy=17.7); custom ⇄ custom: (Δx=11.4, Δy=17.6); normal ⇄ normal: (Δx=11.4, Δy=16.5); # ⇄ #: (Δx=0.0, Δy=3.8)

### 14. transactions/SwapTransaction/19-assertVisible.png
Failures: image_ssim,text_recall,ocr_median_dx,ocr_median_dy,ocr_max_dy; SSIM 0.790; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/SwapTransaction/19-assertVisible.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/SwapTransaction/19-assertVisible.png`
- RN-only OCR strings: "eum; % inc; ) $#.; dai •; est. net; eth c; net; v mi; м¿
- Port-only OCR strings: %; est. net.; o dai; preum; seth; • $#
- Largest matched OCR position deltas: eth ⇄ eth: (Δx=28.0, Δy=432.1); dai ⇄ dai: (Δx=26.6, Δy=280.7); # - # gwei ⇄ # - # gwei: (Δx=11.6, Δy=19.0); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.9); fast ⇄ fast: (Δx=11.4, Δy=17.8); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.8); urgent ⇄ urgent: (Δx=12.7, Δy=17.7); custom ⇄ custom: (Δx=11.4, Δy=17.6); normal ⇄ normal: (Δx=11.4, Δy=16.5); # ⇄ #: (Δx=0.0, Δy=3.8)

### 15. transactions/SwapTransaction/step-113-assertCondition-settle.png
Failures: image_ssim,text_recall,ocr_median_dx,ocr_median_dy,ocr_max_dy; SSIM 0.790; matched OCR strings 19.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/SwapTransaction/step-113-assertCondition-settle.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/SwapTransaction/step-113-assertCondition-settle.png`
- RN-only OCR strings: "eum; % inc; ) $#.; dai •; est. net; eth c; net; v mi; м¿
- Port-only OCR strings: %; est. net.; o dai; preum; seth; • $#
- Largest matched OCR position deltas: eth ⇄ eth: (Δx=28.0, Δy=432.1); dai ⇄ dai: (Δx=26.6, Δy=280.7); # - # gwei ⇄ # - # gwei: (Δx=11.6, Δy=19.0); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.9); fast ⇄ fast: (Δx=11.4, Δy=17.8); # - # gwei ⇄ # - # gwei: (Δx=11.4, Δy=17.8); urgent ⇄ urgent: (Δx=12.7, Δy=17.7); custom ⇄ custom: (Δx=11.4, Δy=17.6); normal ⇄ normal: (Δx=11.4, Δy=16.5); # ⇄ #: (Δx=0.0, Δy=3.8)

### 16. transactions/WrapTransaction/21-longPressOn.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx; SSIM 0.803; matched OCR strings 13.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/WrapTransaction/21-longPressOn.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/WrapTransaction/21-longPressOn.png`
- RN-only OCR strings: $#; +#% today; buy; buy ethereum; copy; test wallet v
- Port-only OCR strings: # dai; # eth; # weth; - #% ×3; dai; eq#; ing; s#; test wallet; wrapped ether; сopy
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=248.6, Δy=16.2); $# ⇄ $#: (Δx=216.9, Δy=39.5); $# ⇄ $#: (Δx=137.0, Δy=165.4); rainbow pooly ⇄ rainbow pooly: (Δx=0.2, Δy=75.3); collectibles ⇄ collectibles: (Δx=0.0, Δy=75.0); #> ⇄ #>: (Δx=1.3, Δy=73.7); ethereum ⇄ ethereum: (Δx=3.9, Δy=14.7); eth → weth ⇄ eth → weth: (Δx=0.0, Δy=2.6); swapped ⇄ swapped: (Δx=0.1, Δy=1.9); swap ⇄ swap: (Δx=0.2, Δy=1.3)

### 17. transactions/WrapTransaction/step-125-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx; SSIM 0.803; matched OCR strings 13.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/WrapTransaction/step-125-assertCondition-settle.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/WrapTransaction/step-125-assertCondition-settle.png`
- RN-only OCR strings: $#; +#% today; buy; buy ethereum; copy; test wallet v
- Port-only OCR strings: # dai; # eth; # weth; - #% ×3; dai; eq#; ing; s#; test wallet; wrapped ether; сopy
- Largest matched OCR position deltas: $# ⇄ $#: (Δx=248.6, Δy=16.2); $# ⇄ $#: (Δx=216.9, Δy=39.5); $# ⇄ $#: (Δx=137.0, Δy=165.4); rainbow pooly ⇄ rainbow pooly: (Δx=0.2, Δy=75.3); collectibles ⇄ collectibles: (Δx=0.0, Δy=75.0); #> ⇄ #>: (Δx=1.3, Δy=73.7); ethereum ⇄ ethereum: (Δx=3.9, Δy=14.7); eth → weth ⇄ eth → weth: (Δx=0.0, Δy=2.6); swapped ⇄ swapped: (Δx=0.1, Δy=1.9); swap ⇄ swap: (Δx=0.2, Δy=1.3)

### 18. extra/edge/PerpsMetaError/markets-error.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.818; matched OCR strings 21.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/PerpsMetaError/markets-error.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/PerpsMetaError/markets-error.png`
- RN-only OCR strings: # #%; #%; $# t; $# ₺ #% ×2; $o.# v #%; hype; kinetiq governance tok...; v #%
- Port-only OCR strings: $# # #%; $# v #%; $# † #%; $o.#; + #%; kinetiq governance to...; m; · #%; † #%
- Largest matched OCR position deltas: venice token ⇄ venice token: (Δx=0.0, Δy=431.9); montra ⇄ montra: (Δx=1.2, Δy=214.9); pons ⇄ pons: (Δx=0.2, Δy=213.0); cash cat ⇄ cash cat: (Δx=0.1, Δy=146.3); longcat ⇄ longcat: (Δx=0.0, Δy=143.5); kinetiq governance tok... ⇄ kinetiq governance to...: (Δx=1.3, Δy=73.4); $# ₺ #% ⇄ $# # #%: (Δx=0.1, Δy=72.3); aero ⇄ aero: (Δx=1.3, Δy=72.2); $# ⇄ $#: (Δx=0.0, Δy=72.2); ₺ #% ⇄ ₺ #%: (Δx=1.4, Δy=71.7)

### 19. extra/edge/PerpsMetaError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dy; SSIM 0.818; matched OCR strings 21.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/PerpsMetaError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/PerpsMetaError/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: # #%; #%; $# t; $# ₺ #% ×2; $o.# v #%; hype; kinetiq governance tok...; v #%
- Port-only OCR strings: $# # #%; $# v #%; $# † #%; $o.#; + #%; kinetiq governance to...; m; · #%; † #%
- Largest matched OCR position deltas: venice token ⇄ venice token: (Δx=0.0, Δy=431.9); montra ⇄ montra: (Δx=1.2, Δy=214.9); pons ⇄ pons: (Δx=0.2, Δy=213.0); cash cat ⇄ cash cat: (Δx=0.1, Δy=146.3); longcat ⇄ longcat: (Δx=0.0, Δy=143.5); kinetiq governance tok... ⇄ kinetiq governance to...: (Δx=1.3, Δy=73.4); $# ₺ #% ⇄ $# # #%: (Δx=0.1, Δy=72.3); aero ⇄ aero: (Δx=1.3, Δy=72.2); $# ⇄ $#: (Δx=0.0, Δy=72.2); ₺ #% ⇄ ₺ #%: (Δx=1.4, Δy=71.7)

### 20. extra/edge/GasCustomFee/gas-custom.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy,ocr_max_dx; SSIM 0.836; matched OCR strings 18.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/GasCustomFee/gas-custom.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/GasCustomFee/gas-custom.png`
- RN-only OCR strings: #; - # + gwei; current base fee #; dai ^; eth ^; max base fee q; miner tip ®; л rising
- Port-only OCR strings: #\|; - #; a rising; current base fee o; dai €; eth; gwei; max base fee #; miner tip
- Largest matched OCR position deltas: # ⇄ #: (Δx=249.8, Δy=313.9); # ⇄ #: (Δx=0.1, Δy=112.9); - # + gwei ⇄ - # + gwei: (Δx=19.1, Δy=43.2); $# ⇄ $#: (Δx=11.3, Δy=4.2); done ⇄ done: (Δx=4.1, Δy=2.7); л rising ⇄ a rising: (Δx=0.1, Δy=3.9); miner tip ® ⇄ miner tip: (Δx=0.1, Δy=3.8); swap ⇄ swap: (Δx=3.4, Δy=0.3); max base fee q ⇄ max base fee #: (Δx=0.0, Δy=2.6); eth ^ ⇄ eth: (Δx=2.6, Δy=0.1)

### 21. transactions/WrapTransaction/step-150-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.854; matched OCR strings 17.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/WrapTransaction/step-150-assertCondition-settle.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/WrapTransaction/step-150-assertCondition-settle.png`
- RN-only OCR strings: # ×3; $#; eth c; fast •; hold to swap; mах; no balance
- Port-only OCR strings: # weth; #\|; dems of pioh; eth; fast ^; max
- Largest matched OCR position deltas: # ⇄ #: (Δx=15.1, Δy=444.0); # ⇄ #: (Δx=133.2, Δy=50.8); # ⇄ #: (Δx=131.9, Δy=104.2); # ⇄ #: (Δx=129.3, Δy=1.3); # ⇄ #: (Δx=2.6, Δy=52.1); # eth # # weth ⇄ # eth # # weth: (Δx=0.0, Δy=5.1); ea review ⇄ ea review: (Δx=2.5, Δy=4.9); fast • ⇄ fast ^: (Δx=3.8, Δy=1.3); f # ⇄ f #: (Δx=3.8, Δy=0.6); swap ⇄ swap: (Δx=3.7, Δy=0.0)

### 22. transactions/WrapTransaction/25-tapOn.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dx,ocr_max_dy; SSIM 0.862; matched OCR strings 17.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/WrapTransaction/25-tapOn.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/WrapTransaction/25-tapOn.png`
- RN-only OCR strings: # ×3; eth c; f #; fast •; hold to swap; mах; no balance
- Port-only OCR strings: # weth; #\|; dems of pioh; eth; fast ^; max; • #
- Largest matched OCR position deltas: # ⇄ #: (Δx=16.4, Δy=444.0); # ⇄ #: (Δx=133.2, Δy=50.8); # ⇄ #: (Δx=131.9, Δy=104.2); # ⇄ #: (Δx=129.3, Δy=1.3); # ⇄ #: (Δx=2.6, Δy=52.1); # eth # # weth ⇄ # eth # # weth: (Δx=0.0, Δy=5.1); $# ⇄ $#: (Δx=5.0, Δy=2.6); ea review ⇄ ea review: (Δx=2.5, Δy=4.9); fast • ⇄ fast ^: (Δx=3.8, Δy=1.3); swap ⇄ swap: (Δx=3.7, Δy=0.0)

### 23. extra/PushTapAfterRelaunch/x03-marketing-tapped.png
Failures: image_ssim,text_precision,text_recall,no_ocr_geometry_matches; SSIM 0.098; matched OCR strings 0.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/PushTapAfterRelaunch/x03-marketing-tapped.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/PushTapAfterRelaunch/x03-marketing-tapped.png`
- RN-only OCR strings: #; $# ×4; address above to copy it.; buy; copy; ethereum; o:; ox#...# v; receive assets; send; swap; you can also long press your; †#% today; • copy address
- Port-only OCR strings: activity; no transactions yet
- Largest matched OCR position deltas: none

### 24. extra/edge/PolymarketArchived/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.481; matched OCR strings 2.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/edge/PolymarketArchived/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/edge/PolymarketArchived/step-019-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: #%; $# ×2; $# v #%; $# † #% ×2; $# ₺ #%; + #%; cash cat; kinetiq governance tok...; longcat; montra; perps; pons; tokens ›; venice token; yield
- Port-only OCR strings: tokens
- Largest matched OCR position deltas: tokens › ⇄ tokens: (Δx=0.0, Δy=136.6); for you markets crypto ⇄ for you markets crypto: (Δx=0.1, Δy=1.2)

### 25. screens/Discover/step-022-assertCondition-settle.png
Failures: image_ssim,text_precision,text_recall,no_ocr_geometry_matches; SSIM 0.540; matched OCR strings 0.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/screens/Discover/step-022-assertCondition-settle.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/screens/Discover/step-022-assertCondition-settle.png`
- RN-only OCR strings: for you markets crypto; perps; tokens
- Port-only OCR strings: none
- Largest matched OCR position deltas: none

### 26. extra/behavior/DiscoverSheetScroll/d5-scroll2.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.553; matched OCR strings 17.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/DiscoverSheetScroll/d5-scroll2.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/DiscoverSheetScroll/d5-scroll2.png`
- RN-only OCR strings: # t #; $# ₺ #% ×3; $o.# t #%; $o.#g# ₺ #%; markets crypto; · #%
- Port-only OCR strings: # #%; $# ×3; $# # #%; $# v #%; $#g# ₺ #%; v #%; wrapped pros; \| markets crypto; ₺ #% ×2
- Largest matched OCR position deltas: $# ₺ #% ⇄ $# v #%: (Δx=0.0, Δy=360.7); $# ₺ #% ⇄ $#g# ₺ #%: (Δx=0.0, Δy=141.0); · #% ⇄ ₺ #%: (Δx=1.3, Δy=76.2); $# ⇄ $#: (Δx=0.1, Δy=75.4); $# † #% ⇄ $# † #%: (Δx=0.0, Δy=71.1); velvet ⇄ velvet: (Δx=0.1, Δy=69.4); liquidv ⇄ liquidv: (Δx=0.2, Δy=68.9); virtual protocol ⇄ virtual protocol: (Δx=0.0, Δy=68.7); virtual protocol ⇄ virtual protocol: (Δx=0.0, Δy=68.6); unseen ⇄ unseen: (Δx=0.1, Δy=68.6)

### 27. extra/behavior/DiscoverSheetScroll/step-040-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.553; matched OCR strings 17.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/DiscoverSheetScroll/step-040-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/DiscoverSheetScroll/step-040-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: # t #; $# ₺ #% ×3; $o.# t #%; $o.#g# ₺ #%; markets crypto; · #%
- Port-only OCR strings: # #%; $# ×3; $# # #%; $# v #%; $#g# ₺ #%; v #%; wrapped pros; \| markets crypto; ₺ #% ×2
- Largest matched OCR position deltas: $# ₺ #% ⇄ $# v #%: (Δx=0.0, Δy=360.7); $# ₺ #% ⇄ $#g# ₺ #%: (Δx=0.0, Δy=141.0); · #% ⇄ ₺ #%: (Δx=1.3, Δy=76.2); $# ⇄ $#: (Δx=0.1, Δy=75.4); $# † #% ⇄ $# † #%: (Δx=0.0, Δy=71.1); velvet ⇄ velvet: (Δx=0.1, Δy=69.4); liquidv ⇄ liquidv: (Δx=0.2, Δy=68.9); virtual protocol ⇄ virtual protocol: (Δx=0.0, Δy=68.7); virtual protocol ⇄ virtual protocol: (Δx=0.0, Δy=68.6); unseen ⇄ unseen: (Δx=0.1, Δy=68.6)

### 28. extra/behavior/PerpsExplore/px4-scroll3.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.594; matched OCR strings 17.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PerpsExplore/px4-scroll3.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PerpsExplore/px4-scroll3.png`
- RN-only OCR strings: # v #; $# † #%; $# ₺ #% ×2; $o.#g# ₺ #śąśł; ether.fi governance token; for you markets crypto
- Port-only OCR strings: #%; $# ×3; $# t #%; $#g# ₺ #%; dory; ether.fi governance to...; for you; j; \| markets crypto; · #%; ą; † #%
- Largest matched OCR position deltas: $# v #% ⇄ $# v #%: (Δx=0.0, Δy=284.6); v #% ⇄ v #%: (Δx=7.6, Δy=284.3); ₺ #% ⇄ ₺ #%: (Δx=1.3, Δy=145.7); for you markets crypto ⇄ \| markets crypto: (Δx=75.1, Δy=6.4); $# ₺ #% ⇄ $# ₺ #%: (Δx=0.0, Δy=73.7); aztec ⇄ aztec: (Δx=1.3, Δy=69.8); layerzero ⇄ layerzero: (Δx=0.1, Δy=69.6); velvet ⇄ velvet: (Δx=0.1, Δy=69.5); $# † #% ⇄ $# t #%: (Δx=0.0, Δy=68.8); pepe ⇄ pepe: (Δx=0.4, Δy=68.7)

### 29. extra/behavior/PerpsExplore/step-030-assertCondition-NEVER_VISIBLE_SETTLE.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.594; matched OCR strings 17.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/extra/behavior/PerpsExplore/step-030-assertCondition-NEVER_VISIBLE_SETTLE.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/extra/behavior/PerpsExplore/step-030-assertCondition-NEVER_VISIBLE_SETTLE.png`
- RN-only OCR strings: # v #; $# † #%; $# ₺ #% ×2; $o.#g# ₺ #śąśł; ether.fi governance token; for you markets crypto
- Port-only OCR strings: #%; $# ×3; $# t #%; $#g# ₺ #%; dory; ether.fi governance to...; for you; j; \| markets crypto; · #%; ą; † #%
- Largest matched OCR position deltas: $# v #% ⇄ $# v #%: (Δx=0.0, Δy=284.6); v #% ⇄ v #%: (Δx=7.6, Δy=284.3); ₺ #% ⇄ ₺ #%: (Δx=1.3, Δy=145.7); for you markets crypto ⇄ \| markets crypto: (Δx=75.1, Δy=6.4); $# ₺ #% ⇄ $# ₺ #%: (Δx=0.0, Δy=73.7); aztec ⇄ aztec: (Δx=1.3, Δy=69.8); layerzero ⇄ layerzero: (Δx=0.1, Δy=69.6); velvet ⇄ velvet: (Δx=0.1, Δy=69.5); $# † #% ⇄ $# t #%: (Δx=0.0, Δy=68.8); pepe ⇄ pepe: (Δx=0.4, Δy=68.7)

### 30. transactions/SendNft/25-assertVisible.png
Failures: image_ssim,text_precision,text_recall,ocr_median_dy; SSIM 0.595; matched OCR strings 14.
- RN screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/rn/transactions/SendNft/25-assertVisible.png`
- Port screenshot: `~/Documents/GitHub/tmp/rn-build/shots/e2e/port/transactions/SendNft/25-assertVisible.png`
- RN-only OCR strings: # dai; # eth; $# ×3; - #% ×2; copy; dai; ethereum; j copy link; wrapped ether; • • •
- Port-only OCR strings: # # #; [thn; s#; сopy; • copy link
- Largest matched OCR position deltas: buy ⇄ buy: (Δx=0.4, Δy=144.9); send ⇄ send: (Δx=0.0, Δy=144.8); copy ⇄ сopy: (Δx=0.9, Δy=144.6); swap ⇄ swap: (Δx=0.3, Δy=143.9); test wallet v ⇄ test wallet v: (Δx=0.0, Δy=99.0); oxdba#...e#c#t ⇄ oxdba#...e#c#t: (Δx=0.3, Δy=22.8); sending ⇄ sending: (Δx=0.1, Δy=21.7); you ⇄ you: (Δx=0.6, Δy=21.1); tx hash ⇄ tx hash: (Δx=0.0, Δy=20.5); rainbowwallet.eth ⇄ rainbowwallet.eth: (Δx=0.0, Δy=20.4)

## Excluded stale or different-width pairs

See `matrix.csv` rows where `fresh_same_width` is false; timestamps and widths are included there.

## Potential different screens

See `matrix.csv` rows where `suspected_different_screen` is true. These are not automatically allowlisted.
