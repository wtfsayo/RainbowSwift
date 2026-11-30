import Std

-- Wi and Wc are inner-inset-adjusted bar widths wi/d and wc/d.
-- Coordinates are scaled by 10*n*d; pill width and bar width use Wi,
-- whereas tab width and positions use Wc.
def portX (n wi wc d i : Int) : Int := 40*n*d + 5*(wc-8*d) - n*(wi-8*d) + 10*i*(wc-8*d)
def rnX (n wi wc d i : Int) : Int := 5*(wc-8*d) - n*(wi-8*d) + 40*n*d + 10*i*(wc-8*d)
def pillWidth (n wi d : Int) : Int := 2*n*(wi-8*d)
def barRight (n wi d : Int) : Int := 10*n*(wi-4*d)
def paddedLeft (n d : Int) : Int := 40*n*d

theorem formulas_equal (n wi wc d i : Int) : rnX n wi wc d i = portX n wi wc d i := by
  simp [rnX, portX]
  omega

-- Left extreme inner gap minus right extreme inner gap, at any two widths.
theorem gap_difference (n wi wc d : Int) (hn : 1 ≤ n ∧ n ≤ 6) :
    (portX n wi wc d 0 - paddedLeft n d) -
      (barRight n wi d - (portX n wi wc d (n-1) + pillWidth n wi d)) = 10*n*(wc-wi) := by
  have hn' : n = 1 ∨ n = 2 ∨ n = 3 ∨ n = 4 ∨ n = 5 ∨ n = 6 := by omega
  rcases hn' with h | h | h | h | h | h <;> subst n <;>
    simp [portX, paddedLeft, barRight, pillWidth] <;> omega

theorem symmetry (n w d : Int) (hn : 1 ≤ n ∧ n ≤ 6) :
    portX n w w d 0 - paddedLeft n d = barRight n w d - (portX n w w d (n-1) + pillWidth n w d) := by
  have h := gap_difference n w w d hn
  simp at h
  omega

-- Six tabs with identical 368-point widths put the left edge at -2 points.
theorem six_tabs_overflows_bar : portX 6 368 368 1 0 < 0 := by decide
-- Different widths can break containment even with five tabs.
theorem different_widths_overflow : portX 5 368 100 1 0 < 0 := by decide

theorem containment_up_to_five (n w d i : Int) (hn : 1 ≤ n ∧ n ≤ 5) (hw : 8*d < w) (hi : 0 ≤ i ∧ i < n) :
    paddedLeft n d ≤ portX n w w d i ∧ portX n w w d i + pillWidth n w d ≤ barRight n w d := by
  have hn' : n = 1 ∨ n = 2 ∨ n = 3 ∨ n = 4 ∨ n = 5 := by omega
  have hi' : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 := by omega
  rcases hn' with h | h | h | h | h <;> subst n <;>
    rcases hi' with h | h | h | h | h <;> subst i <;>
    simp_all [paddedLeft, portX, pillWidth, barRight] <;> omega
