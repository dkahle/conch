# The stand-in for vhs feeds Python over a pipe, where it only acts as a
# console with -i. (Its prompts go to stderr then.)
local_piped_python <- function(env = parent.frame()) {
  local_mocked_bindings(python_command = function(python) paste(sh_quote(python), "-q -i"), .env = env)
}

# Start the Python that knitr's python chunks use, unless an earlier test has.
# (It's always one that's here already: reticulate would download one.)
# Afterwards it has none of the test's variables.
skip_if_no_reticulate <- function(env = parent.frame()) {
  skip_on_cran()
  skip_if_not_installed("reticulate")
  python <- unname(Sys.which("python3"))
  skip_if(!nzchar(python), "no python3")
  started <- from_reticulate("py_available")(FALSE) || tryCatch(
    withr::with_envvar(c(RETICULATE_PYTHON = python), from_reticulate("py_available")(TRUE)),
    error = function(e) FALSE
  )
  skip_if(!started, "reticulate can't start python3")
  withr::defer(
    from_reticulate("py_run_string")("for n in [n for n in globals() if n[:2] != '__' and n != 'r']: del globals()[n]"),
    envir = env
  )
}

python_chunk <- function(...) c("```{python}", c(...), "```", "")

# What the tape's lines of Python print in a recording.
python_prints <- function(vhs, ..., setup = NULL, options = "shell='python'", dir = withr::local_tempdir()) {
  knit_text(c(setup, tape_chunk(type_lines(...), options = options)), dir)
  vhs$ran()
}

test_that("without a Python in the document, a recording gets a new one", {
  skip_if(!nzchar(Sys.which("python3")), "no python3")
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_piped_python()
  local_mocked_bindings(live_python = function() NULL)
  withr::local_envvar(PYTHONSTARTUP = "mine.py", RETICULATE_PYTHON = NA)
  folder <- normalizePath(withr::local_tempdir())
  out <- python_prints(
    vhs, "import os, sys", "print(os.getcwd())", "print(sorted(globals()))",
    "print(os.environ['PYTHONSTARTUP'], [k for k in os.environ if 'CONCH' in k and 'TEST' not in k], os.environ['MPLBACKEND'])",
    "print(sys.argv, sys.path[0] == '', '_conch_state' in sys.modules)",
    dir = folder
  )
  expect_equal(out[1], folder)
  expect_match(out[2], "^\\['__annotations__', |^\\['__builtins__', ")
  expect_no_match(out[2], "conch|state|width")
  expect_equal(out[3], "mine.py [] agg")
  expect_equal(out[4], "[''] True False")
  expect_no_match(vhs$messages(), "Error|Warning")
  expect_true("Set Shell bash" %in% vhs$tape())

  # which one it is
  withr::local_envvar(RETICULATE_PYTHON = "/no/such/python")
  expect_error(python_prints(vhs, "1", options = "shell='python', error=FALSE"), "can't find Python at /no/such/python")
  withr::local_envvar(RETICULATE_PYTHON = "managed")
  expect_equal(default_python(), unname(Sys.which("python3")))
})

test_that("with shell: python, a recording starts as a copy of the document's Python", {
  skip_if_no_reticulate()
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_piped_python()
  folder <- normalizePath(withr::local_tempdir())
  writeLines("where = 'my own module'", file.path(folder, "conch_test_mod.py"))
  setup <- python_chunk(
    "import os, random, json as js, functools, dataclasses, enum, collections",
    "import conch_test_mod",
    "x = 3", "text = 'é \"q\" \\'z\\''", "lst = [1, [2]]", "same = lst", "loop = []", "loop.append(loop)",
    "def add(a, b=2, *, c=0):", "    'Adds.'", "    return a + b + c + x",
    "def counter():", "    n = 0", "    def inc():", "        nonlocal n", "        n += 1", "        return n",
    "    return inc", "inc = counter()", "inc()",
    "def twice(f):", "    @functools.wraps(f)", "    def g(*a): return 2 * f(*a)", "    return g",
    "@twice", "def one(): return 1",
    "@functools.lru_cache(None)", "def fib(n): return n if n < 2 else fib(n - 1) + fib(n - 2)",
    "class A:", "    kinds = []", "    def __init__(self, v): self.v = v", "    def m(self): return self.v * x",
    "    @property", "    def p(self): return -self.v", "    @classmethod", "    def new(cls): return cls(1)",
    "    def __init_subclass__(cls, kind): A.kinds.append(kind)",
    "class B(A, kind='b'):", "    def m(self): return super().m() + 1",
    "b = B(5)", "A.first = b",
    "@dataclasses.dataclass", "class Point:", "    x: int", "    tags: list = dataclasses.field(default_factory=list)",
    "point = Point(1)",
    "class Color(enum.Enum):", "    RED = 1", "    BLUE = 2", "    def low(self): return self.name.lower()",
    "red = Color.RED",
    "Pair = collections.namedtuple('Pair', 'a b')", "pair = Pair(1, 2)",
    "os.environ['CONCH_TEST_PY'] = 'set'", "random.seed(1)"
  )
  withr::defer(Sys.unsetenv("CONCH_TEST_PY"))
  out <- python_prints(
    vhs, setup = setup, dir = folder,
    "print(x, text, lst, same is lst, loop[0] is loop, js.dumps(1), conch_test_mod.where)",
    "print(add(1), add.__doc__, inc(), one(), one.__name__, fib(30))",
    "x = 10",
    # the document's functions see what the tape changes
    "print(add(1), b.m(), b.p, type(B.new()) is B, A.kinds == ['b'], A.first is b, isinstance(b, A))",
    "print(point, Point(2) == Point(2), red is Color.RED, Color(2).low(), pair, pair._replace(a=5))",
    "print(os.getcwd(), os.environ['CONCH_TEST_PY'], 'r' in globals(), '_conch_state' in __import__('sys').modules)",
    "print(random.random() == random.Random(1).random())"
  )
  expect_equal(out[1:4], c(
    "3 é \"q\" 'z' [1, [2]] True True 1 my own module",
    "6 Adds. 2 2 one 832040",
    "13 51 -5 True True True True",
    "Point(x=1, tags=[]) True True blue Pair(a=1, b=2) Pair(a=5, b=2)"
  ))
  expect_equal(out[5], paste(folder, "set False False"))
  expect_equal(out[6], "True")
  expect_no_match(vhs$messages(), "Error|Warning")

  # the document's Python is as it was
  out <- knit_text(python_chunk("print(x, inc(), random.random() == random.Random(1).random(), len(A.kinds))",
    "print([n for n in globals() if 'conch' in n], '_conch_state' in __import__('sys').modules)"))
  expect_match(out, "## 3 2 True 1\n", fixed = TRUE)
  expect_match(out, "## ['conch_test_mod'] False\n", fixed = TRUE)
})

test_that("what Python can't copy gives a warning, and the rest comes along", {
  skip_if_no_reticulate()
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_piped_python()
  setup <- python_chunk(
    "before = [1]", "gen = (i for i in before)", "shared = {'g': gen, 'b': before}",
    "class Err(Exception):", "    def __init__(self, a, b): super().__init__(a)",
    # (this one only fails in the other Python)
    "err = Err(1, 2)", "after = {'b': before, 'e': Err}"
  )
  warnings <- testthat::capture_warnings(
    out <- python_prints(vhs, "print(before, after['b'] is before, after['e'] is Err, 'gen' in globals())", setup = setup)
  )
  expect_equal(out[1], "[1] True True False")
  expect_length(warnings, 1)
  expect_match(warnings, "isn't a full copy:\n")
  expect_match(warnings, "couldn't copy gen: cannot pickle 'generator' object\ncouldn't copy shared: .*\ncouldn't copy err: .*__init__")
})

test_that("numpy arrays and pandas tables come along, and print as wide as the terminal", {
  skip_if_no_reticulate()
  for (module in c("numpy", "pandas")) skip_if(!from_reticulate("py_module_available")(module), paste("no", module))
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_piped_python()
  # (there's no terminal here to have a width)
  bash_start <- bash_start
  local_mocked_bindings(bash_start = function(lines, ...) bash_start(c("\\export CONCH_WIDTH=40", lines), ...))
  setup <- python_chunk(
    "import numpy as np, pandas as pd", "np.random.seed(2)", "np.set_printoptions(precision=2)",
    "big = np.ones(2 * 10**6)", "view = big[:3]", "df = pd.DataFrame({'a': [1.5, 2], 'é': ['x', None]})"
  )
  out <- python_prints(
    vhs, setup = setup,
    "print(big.sum(), view, df.shape, df['é'][0], np.array([1 / 3]))",
    "print(np.random.rand() == np.random.RandomState(2).rand())",
    "print(np.get_printoptions()['linewidth'], pd.get_option('display.width'))"
  )
  expect_equal(out[1:3], c("2000000.0 [1. 1. 1.] (2, 2) x [0.33]", "True", "40 40"))
  expect_no_match(vhs$messages(), "Error|Warning")
})

test_that("the prompt has a color where Python's line editor can take one", {
  python <- Sys.which("python3")
  skip_if(!nzchar(python), "no python3")
  local_fresh_sessions("bash")
  vhs <- local_fake_vhs()
  local_piped_python()
  local_mocked_bindings(live_python = function() NULL)
  # (stand-ins for Python's own readline, which is one or the other)
  readline <- withr::local_tempdir()
  prompt <- function(doc, options = "shell='python'") {
    writeLines(c(
      sprintf("'''%s'''", doc),
      "def nothing(*args): pass",
      "def __getattr__(name): return nothing"
    ), file.path(readline, "readline.py"))
    withr::local_envvar(PYTHONPATH = readline)
    python_prints(vhs, "import sys, readline", "print(readline.__doc__, sys.version_info < (3, 13), '38;2;90' in sys.ps1)", options = options)
  }
  old <- system2(python, c("-c", shQuote("import sys; print(sys.version_info < (3, 13))")), stdout = TRUE)
  expect_equal(prompt("GNU readline"), paste("GNU readline", old, old))
  expect_equal(prompt("GNU readline", "shell='python', colors=FALSE"), paste("GNU readline", old, "False"))
  expect_equal(prompt("libedit readline"), paste("libedit readline", old, "False"))
})

# ---- with a real vhs ----

test_that("VHS records a Python console, with a clean start", {
  skip_if_no_vhs()
  skip_if(!nzchar(Sys.which("python3")), "no python3")
  local_format("html")
  local_mocked_bindings(live_python = function() NULL)
  dir <- withr::local_tempdir()
  home <- withr::local_tempdir()
  withr::local_envvar(HOME = home)
  text <- record_text_of(type_lines("2 ** 100"), "demo, shell='python'", dir)
  expect_match(text, "(^|\n)>>> 2 [*][*] 100\n1267650600228229401496703205376\n>>>")
  expect_gt(file.size(file.path(dir, "figure/demo-1.mp4")), 1000)
  # it leaves the user's history alone
  expect_false(file.exists(file.path(home, ".python_history")))
})
