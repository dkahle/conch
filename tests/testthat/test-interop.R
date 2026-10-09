test_that("zsh_get() converts each kind of variable", {
  local_fresh_sessions()
  zsh_run(c(
    "s='two words'",
    "typeset -i n=42",
    "typeset -i 16 hex=255",
    "typeset -F f=2.5",
    "a=(x '' 'y z')",
    "e=()",
    "typeset -A h=(b 2 a 1)",
    "nl=$'line1\\nline2'",
    "MYFILE=ok"
  ))
  expect_equal(zsh_get("s"), "two words")
  expect_identical(zsh_get("n"), 42L)
  expect_identical(zsh_get("hex"), 255L)
  expect_equal(zsh_get("f"), 2.5)
  expect_equal(zsh_get("a"), c("x", "", "y z"))
  expect_equal(zsh_get("e"), character())
  expect_equal(zsh_get("h"), c(a = "1", b = "2"))
  expect_equal(zsh_get("nl"), "line1\nline2")
  expect_equal(zsh_get("MYFILE"), "ok")
  expect_type(zsh_get("path"), "character")
  expect_error(zsh_get("never_set"), "not set")
  expect_error(zsh_get("1bad"), "valid zsh variable name")
})

test_that("zsh_set() and zsh_get() round-trip", {
  local_fresh_sessions()
  zsh_set(
    s = "it's \"quoted\" $HOME `cmd`",
    v = c("a b", "", "c"),
    h = c(k1 = "v1", k2 = "v 2"),
    big = 1e6,
    third = 1 / 3,
    flag = TRUE,
    none = character()
  )
  expect_equal(zsh_get("s"), "it's \"quoted\" $HOME `cmd`")
  expect_equal(zsh_get("v"), c("a b", "", "c"))
  expect_equal(zsh_get("h"), c(k1 = "v1", k2 = "v 2"))
  expect_equal(zsh_get("big"), "1000000")
  expect_equal(as.numeric(zsh_get("third")), 1 / 3, tolerance = 1e-14)
  expect_equal(zsh_get("flag"), "TRUE")
  expect_equal(zsh_get("none"), character())
})

test_that("zsh_set() can change a variable's type, and keeps exports", {
  local_fresh_sessions()
  zsh_run(c("x=(1 2)", "export E=old", "typeset -i n=1"))
  zsh_set(x = "scalar", E = "new", n = "text")
  expect_equal(zsh_get("x"), "scalar")
  expect_equal(zsh_run("printenv E", intern = TRUE), "new")
  expect_equal(zsh_get("n"), "text")
  zsh_set(x = c("back", "to array"))
  expect_equal(zsh_get("x"), c("back", "to array"))
})

test_that("zsh_set() rejects what zsh can't hold", {
  local_fresh_sessions()
  expect_error(zsh_set(1), "needs a name")
  expect_error(zsh_set(`bad-name` = 1), "valid zsh variable name")
  expect_error(zsh_set(x = NA), "missing")
  expect_error(zsh_set(x = list(1)), "atomic")
})

test_that("zsh_get() and zsh_set() work whatever options the session has set", {
  local_fresh_sessions()
  zsh_run("setopt nounset ksh_arrays xtrace")
  zsh_set(arr = c("p", "q"), one = "1")
  expect_equal(zsh_get("arr"), c("p", "q"))
  expect_equal(zsh_get("one"), "1")
  expect_error(zsh_get("nope"), "not set")
})
