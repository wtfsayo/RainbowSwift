import Std

-- Width is w/d, d>0. Coordinates are scaled by 10*n*d.
def portX (n w d i : Int) : Int := 40*n*d + (5-n)*(w-8*d) + 10*i*(w-8*d)
def rnX (n w d i : Int) : Int := (5-n)*(w-8*d) + 40*n*d + 10*i*(w-8*d)
def pillWidth (n w d : Int) : Int := 2*n*(w-8*d)
def barRight (n w d : Int) : Int := 10*n*(w-4*d)
def paddedLeft (n d : Int) : Int := 40*n*d

theorem formulas_equal (n w d i : Int) : rnX n w d i = portX n w d i := by
  simp [rnX, portX, Int.add_comm]

theorem symmetry (n w d : Int) (hn : 1 ≤ n ∧ n ≤ 6) : portX n w d 0 - paddedLeft n d = barRight n w d - (portX n w d (n-1) + pillWidth n w d) := by
  have hn' : n = 1 ∨ n = 2 ∨ n = 3 ∨ n = 4 ∨ n = 5 ∨ n = 6 := by omega
  rcases hn' with h | h | h | h | h | h <;> subst n <;>
    simp [portX, paddedLeft, barRight, pillWidth] <;> omega

-- Six tabs with a 368-point bar place the left edge at -2 points.
theorem six_tabs_overflows_bar : portX 6 368 1 0 < 0 := by decide

theorem containment_up_to_five (n w d i : Int) (hn : 1 ≤ n ∧ n ≤ 5) (hw : 8*d < w) (hi : 0 ≤ i ∧ i < n) :
    paddedLeft n d ≤ portX n w d i ∧ portX n w d i + pillWidth n w d ≤ barRight n w d := by
  have hn' : n = 1 ∨ n = 2 ∨ n = 3 ∨ n = 4 ∨ n = 5 := by omega
  have hi' : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 := by omega
  rcases hn' with h | h | h | h | h <;> subst n <;>
    rcases hi' with h | h | h | h | h <;> subst i <;>
    simp_all [paddedLeft, portX, pillWidth, barRight] <;> omega
