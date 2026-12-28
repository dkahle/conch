local_node <- function(env = parent.frame()) local_fresh_sessions("node", env)

# (the frames of Node's own functions differ from version to version)
no_frames <- function(x) gsub("(\n    at [^\n]*[(]node:[^\n{]*)+(?= [{]\n|\n|$)", "", x, perl = TRUE)

test_that("variables, functions, classes and modules carry over between calls", {
  local_node()
  node_run(c("const words = ['a', 'bc']", "let n = 1", "var v = 2", "function f (x) { return x + n }"))
  node_run(c("class Shell { size = 3 }", "undeclared = 4", "const { join } = require('path')"))
  expect_equal(node_run("[words.length, n, v, f(1), new Shell().size, undeclared, typeof join]", intern = TRUE),
    "[ 2, 1, 2, 2, 3, 4, 'function' ]")
})

test_that("each statement's output comes back with its lines", {
  local_node()
  res <- run_node(c(
    "const a = [1, 2]", "", "// a comment", "a.map(x => {", "  console.log(x)", "  return x * 2", "})",
    "a[0]; a[1]; const b = `", "x`", "b", "/* the", "end */"
  ))
  expect_equal(res$status, 0)
  expect_equal(res$starts, c(1L, 2L, 8L, 10L, 11L))
  expect_equal(res$units, c("", "1\n2\n[ 2, 4 ]\n", "1\n2\n", "'\\nx'\n", ""))
  for (code in list("// only a comment", "", character(), c("", "  "))) {
    expect_equal(as.vector(node_run(code, intern = TRUE)), character())
  }
})

test_that("values print as in Node's REPL, but not the ones that would be in the way", {
  local_node()
  shown <- c(
    "1 + 1" = "2", "'text'" = "'text'", "null" = "null", "NaN" = "NaN", "10n ** 20n" = "100000000000000000000n",
    "({ a: [1, { b: 2 }], c: 'd' })" = "{ a: [ 1, { b: 2 } ], c: 'd' }", "new Map([[1, 2]])" = "Map(1) { 1 => 2 }",
    "(x => x)" = "[Function (anonymous)]", "Promise.resolve(3)" = "Promise { 3 }", "(y = 5)" = "5"
  )
  for (code in names(shown)) expect_equal(node_run(code, intern = TRUE), shown[[code]])
  # (this one says that an `await` is missing)
  expect_equal(node_run("(async () => { await 1 })()", intern = TRUE), "Promise { <pending> }")
  hidden <- c(
    "undefined", "void 1", "let z = 1", "z = 2", "z += 1", "z++", "({ z } = { z: 7 })", "'use strict'",
    "if (z) z", "for (const i of [1]) i", "setTimeout(() => {}, 0)", "setImmediate(() => {})",
    "process.stdin.on('end', () => {})", "process.stdout.write('')",
    "Promise.resolve(1).then(x => x)", "function g () {}", "class C {}"
  )
  for (code in hidden) expect_equal(node_run(code, intern = TRUE), character())
  expect_equal(node_run("z", intern = TRUE), "7")
  expect_equal(run_node(c("1", "console.log(2)"), values = FALSE)$output, "2\n")
  expect_error(run_node("1", values = "no"), "`values` option must be TRUE or FALSE")
})

test_that("a later chunk can declare a name again", {
  local_node()
  node_run(c("const a = 1; let b = [1]", "class C { x = 1 }", "function f () { return 1 }", "var v = 1"))
  node_run(c("const a = 2; let b = 2", "class C { x = 2 }", "function f () { return 2 }", "var v = 2"))
  expect_equal(node_run("[a, b, new C().x, f(), v]", intern = TRUE), "[ 2, 2, 2, 2, 2 ]")
  # (what V8 won't have)
  out <- node_run(c("3", "let f = 1", "4"), intern = TRUE)
  expect_equal(as.vector(out[1:2]), c("3", "Uncaught SyntaxError: Identifier 'f' has already been declared"))
  expect_equal(attr(out, "status"), 1)
  # a declaration that failed doesn't spoil the name
  node_run("const w = null.x", intern = TRUE)
  expect_equal(node_run(c("const w = 5", "w"), intern = TRUE), "5")
  out <- node_run("a = 3", intern = TRUE)
  expect_equal(out[1], "Uncaught TypeError: Assignment to constant variable.")
})

test_that("functions are there before their declaration, as in a script", {
  local_node()
  expect_equal(node_run(c("hi()", "function hi () { console.log('hi') }"), intern = TRUE), "hi")
  expect_equal(node_run(c("'use strict';", "(function () { return this === undefined })()"), intern = TRUE), "true")
  expect_equal(node_run("(function () { return this === undefined })()", intern = TRUE), "false")
})

test_that("await works outside of functions, and import does what it does in a module", {
  local_node()
  dir <- withr::local_tempdir()
  withr::local_dir(dir)
  writeLines(c("export default 1", "export const two = 2, three = 3"), "lib.mjs")
  writeLines("exports.four = 4", "lib.js")
  dir.create("node_modules/shells", recursive = TRUE)
  writeLines("module.exports = ['conch']", "node_modules/shells/index.js")
  node_restart()
  expect_equal(node_run("const v = await new Promise(r => setTimeout(r, 20, 'late')); v", intern = TRUE), "'late'")
  expect_equal(node_run("for await (const x of [Promise.resolve(1), 2]) console.log(x)", intern = TRUE), c("1", "2"))
  expect_equal(node_run(c(
    "import one, { two, three as drei } from './lib.mjs'", "import * as all from './lib.mjs'",
    "import def, * as again from './lib.mjs'", "import './lib.mjs'", "import { readFileSync } from 'fs'",
    "import shells from 'shells'", "[one, two, drei, all.two, def, again.three, typeof readFileSync, shells]"
  ), intern = TRUE), "[ 1, 2, 3, 2, 1, 3, 'function', [ 'conch' ] ]")
  expect_equal(node_run(c(
    "(await import('./lib.mjs')).two + (await import('./lib.mjs')).three",
    "import('./lib.mjs').then(m => console.log(m.two))", "const later = () => import('./lib.mjs');",
    "(await later()).two"
  ), intern = TRUE), c("5", "2", "2"))
  expect_equal(node_run("[require('./lib').four, require('shells')[0]]", intern = TRUE), "[ 4, 'conch' ]")
  out <- node_run("await import('./no.mjs')", intern = TRUE)
  expect_match(out[1], "^Uncaught Error.*: Cannot find module .*no.mjs")
  expect_match(out, "code: 'ERR_MODULE_NOT_FOUND'", fixed = TRUE, all = FALSE)
})

test_that("a syntax error means that nothing runs", {
  local_node()
  bad <- list(
    list("let x = ;", 2, "let x = ;", "        ^", "Unexpected token ';'"),
    list("foo(", 2, "foo(", "    ^", "Unexpected end of input"),
    list("let p; let p", 2, "let p; let p", "           ^", "Identifier 'p' has already been declared"),
    list("await 1; export const z = 1", 2, "await 1; export const z = 1", "         ^", "Unexpected token 'export'"),
    list("return 1", 2, "return 1", "^", "Illegal return statement")
  )
  for (b in bad) {
    out <- node_run(c("console.log('ran')", b[[1]], ""), intern = TRUE)
    expect_equal(attr(out, "status"), 2)
    expect_equal(out[1:2], c(paste0("[eval]:", b[[2]]), b[[3]]))
    expect_equal(out[3], b[[4]])
    expect_equal(out[length(out)], paste("SyntaxError:", b[[5]]))
  }
  res <- run_node("let n: number = 1")
  expect_equal(driver_failure(res), "node found a syntax error, so none of the code ran")
})

test_that("an error stops the code, and its lines count from the top of the chunk", {
  local_node()
  res <- run_node(c("const f = o => {", "  return o.x.y", "}", "", "1", "f({})", "2"))
  expect_equal(res$status, 1)
  expect_equal(res$units, c("", "1\n", paste0(
    "Uncaught TypeError: Cannot read properties of undefined (reading 'y')\n",
    "    at f ([eval]:2:14)\n    at [eval]:6:1\n"
  ), ""))
  expect_equal(node_run(c("", "[1].map(() => f({}))"), intern = TRUE)[-1], c(
    "    at f ([eval]:2:14)", "    at [eval]:2:15", "    at Array.map (<anonymous>)", "    at [eval]:2:5"
  ))
  expect_equal(as.vector(node_run(c("  await 1; f({})"), intern = TRUE))[4], "    at [eval]:1:12")
  expect_equal(as.vector(node_run(c("  const w = f({})"), intern = TRUE))[3], "    at [eval]:1:13")
  # the code can look at its stack, too
  expect_equal(node_run("new Error('x').stack.split('\\n')", intern = TRUE), "[ 'Error: x', '    at [eval]:1:1' ]")
  # what's thrown needn't be an error
  expect_equal(as.vector(node_run("throw 'text'", intern = TRUE)), "Uncaught 'text'")
  expect_equal(as.vector(node_run("await 1; throw undefined", intern = TRUE)), c("1", "Uncaught undefined"))
  # one with more to tell
  res <- run_node(c("throw new Error('a', { cause: new TypeError('b') })"))
  expect_equal(res$output, paste0(
    "Uncaught Error: a\n    at [eval]:1:7 {\n",
    "  [cause]: TypeError: b\n      at [eval]:1:31\n}\n"
  ))
  res <- run_node("fs.readFileSync('no-such-file')")
  # (on Windows, Node says where it looked)
  expect_equal(gsub("'[^']*no-such-file'", "'no-such-file'", no_frames(res$output)), paste0(
    "Uncaught Error: ENOENT: no such file or directory, open 'no-such-file'\n    at [eval]:1:4 {\n",
    "  errno: -", if (is_windows()) "4058" else "2",
    ",\n  code: 'ENOENT',\n  syscall: 'open',\n  path: 'no-such-file'\n}\n"
  ))
})

test_that("what callbacks print, and their errors, show at the chunk's end", {
  local_node()
  res <- run_node(c(
    "setTimeout(() => console.log('late'), 60)", "Promise.resolve().then(() => console.log('promise'))",
    "process.nextTick(() => console.log('tick'))", "console.log('first')"
  ))
  expect_equal(res$units, c("", "", "", "first\ntick\npromise\nlate\n"))
  expect_equal(node_run(c(
    "let k = 0", "const i = setInterval(() => { console.log(++k); if (k === 3) clearInterval(i) }, 5)"
  ), intern = TRUE), c("1", "2", "3"))
  # (work in other threads)
  expect_equal(node_run(
    "require('crypto').scrypt('a', 'b', 8, { N: 2 ** 15, maxmem: 2 ** 27 }, (e, key) => console.log(key.length))",
    intern = TRUE
  ), "8")
  expect_equal(node_run("fs.readFile('no-such-file', e => console.log(e.code))", intern = TRUE), "ENOENT")

  res <- run_node(c("setTimeout(() => { throw new Error('in a callback') }, 5)", "1"))
  expect_equal(res$status, 1)
  expect_match(res$units[2], "^1\nUncaught Error: in a callback\n    at Timeout[^\n]*[[]eval[]]:1:26")
  res <- run_node(c("(async () => { throw new Error('nobody cares') })(); 1", "2"))
  expect_equal(res$status, 1)
  expect_match(res$units[2], "^2\nUncaught Error: nobody cares\n    at [[]eval[]]:1:22")
  # an error while the code waits for something else ends that
  res <- run_node(c("setTimeout(() => { throw 1 }, 5); await new Promise(r => setTimeout(r, 1e6))", "2"))
  expect_equal(res$units, c("Uncaught 1\n", ""))
  # the session lives on, and a handler of the code's own comes first
  expect_equal(node_run(c(
    "process.once('uncaughtException', e => console.log('caught', e))", "setTimeout(() => { throw 5 }, 5)"
  ), intern = TRUE), "caught 5")
})

test_that("nothing keeps a chunk from ending", {
  local_node()
  expect_equal(as.vector(node_run(c("await new Promise(() => {})", "1"), intern = TRUE, timeout = 20)),
    "Uncaught Error: nothing is left that could end this `await`")
  # an open port, and in the next chunk one that's left behind
  node_run("const { port1, port2 } = new MessageChannel(); port1.onmessage = m => console.log(m.data)", timeout = 20)
  expect_equal(node_run("port2.postMessage('sent')", intern = TRUE, timeout = 20), c("true", "sent"))
  node_run("port1.close()")
  # an interval gets 5 seconds, once
  took <- system.time(node_run("const i = setInterval(() => {}, 100)", timeout = 20))[["elapsed"]]
  expect_true(took > 4 && took < 10)
  took <- system.time(out <- node_run("setTimeout(() => console.log('late'), 50)", intern = TRUE))[["elapsed"]]
  expect_equal(out, "late")
  expect_lt(took, 4)
})

test_that("collecting garbage doesn't crash Node while conch waits for some code", {
  local_node()
  out <- node_run(c(
    "v8.setFlagsFromString('--expose-gc')", "const often = setInterval(vm.runInNewContext('gc'), 50)",
    "setTimeout(() => often.unref(), 400)", "await new Promise(() => {})"
  ), intern = TRUE, timeout = 20)
  expect_match(out, "nothing is left that could end this `await`", all = FALSE)
  expect_equal(node_run("clearInterval(often); 1", intern = TRUE), "1")
})

test_that("a server stays up for the chunks that follow", {
  local_node()
  code <- c(
    "const server = http.createServer((req, res) => res.end('you asked for ' + req.url))",
    "await new Promise((resolve, reject) => server.on('error', reject).listen(0, '127.0.0.1', resolve))"
  )
  took <- system.time(out <- node_run(code, intern = TRUE, timeout = 20))[["elapsed"]]
  skip_if(any(grepl("EPERM", out)), "Node can't listen on a port here")
  expect_equal(out, character())
  expect_lt(took, 4)
  ask <- "await (await fetch(`http://127.0.0.1:${server.address().port}/conch`)).text()"
  took <- system.time(out <- node_run(ask, intern = TRUE, timeout = 20))[["elapsed"]]
  expect_equal(out, "'you asked for /conch'")
  expect_lt(took, 4)
  expect_equal(node_run("server.close(() => console.log('closed'))", intern = TRUE, timeout = 20), "closed")
})

test_that("output of all kinds comes whole and in order", {
  local_node()
  out <- node_run("for (let i = 0; i < 50000; i++) console.log(`line ${i} \u00e9\u4e16\U1F41A`)", intern = TRUE)
  expect_equal(out, sprintf("line %d \u00e9\u4e16\U1F41A", 0:49999))
  expect_equal(nchar(node_run("console.log('x'.repeat(3e6))", intern = TRUE)), 3e6)
  code <- c(
    "console.log('a'); console.error('b'); process.stdout.write('c\\n')",
    "const node = (code, ...rest) => child_process.spawnSync(process.execPath, ['-e', code], ...rest)",
    "node(\"console.log('d'); console.error('e')\", { stdio: 'inherit' }).status",
    "console.log('f')",
    "const child = child_process.spawn(process.execPath, ['-e', \"setTimeout(() => console.log('g'), 50)\"])",
    "child.stdout.on('data', text => console.log('child: ' + String(text).trim()))"
  )
  expect_equal(node_run(code, intern = TRUE), c("a", "b", "c", "d", "e", "0", "f", "child: g"))
  # between runs
  node_run(c("const beat = setInterval(() => console.log('beat'), 200)", "beat.unref()"))
  Sys.sleep(0.7)
  out <- node_run(c("clearInterval(beat)", "'next'"), intern = TRUE)
  expect_true(sum(out == "beat") >= 2)
  expect_equal(out[length(out)], "'next'")
})

test_that("code can't get at conch's input, or lose its markers", {
  local_node()
  expect_equal(node_run(c(
    "fs.readFileSync(0, 'utf8')", "process.stdin.on('data', d => console.log(d))",
    "process.stdin.on('end', () => console.log('no more'))"
  ), intern = TRUE, timeout = 20), c("''", "no more"))
  expect_equal(node_run(c(
    "const { write } = process.stdout; process.stdout.write = () => true", "console.log('lost')", "1"
  ), intern = TRUE, timeout = 20), "1")
  expect_equal(node_run("process.stdout.write = write; console.log('back')", intern = TRUE), "back")
  expect_equal(node_run(c("process.stdout.end('bye\\n')", "1"), intern = TRUE, timeout = 20), c("bye", "1"))
  expect_equal(node_run("2", intern = TRUE), "2")
  skip_on_os("windows") # (where nobody has tried this)
  node_restart()
  expect_equal(node_run(c("fs.closeSync(1); fs.closeSync(2)", "1"), intern = TRUE, timeout = 20), "1")
  expect_equal(node_run("3", intern = TRUE), "3")
})

test_that("nothing of conch's shows in the session", {
  local_node()
  expect_equal(node_run(c(
    "const ask = 'Object.getOwnPropertyNames(globalThis).join()'",
    "const plain = child_process.execFileSync(process.execPath, ['-p', ask])",
    "var names = Object.getOwnPropertyNames(globalThis).filter(n => !String(plain).trim().split(',').includes(n))",
    "names.filter(n => /conch/i.test(n))", "Object.keys(globalThis).includes('require');",
    "[process.argv.length, process.execArgv.length, Object.keys(require.cache).length]",
    "require.main === module"
  ), intern = TRUE), c("[]", "false", "[ 1, 0, 0 ]", "true"))
  # and the code can take names that conch's side uses
  expect_equal(node_run(c(
    "const process = 1, Promise = 2, fs = 3, console2 = 4; let inspect = 5", "Array = null; Object.keys = null",
    "process + Promise + fs"
  ), intern = TRUE), "6")
  expect_equal(node_run(c("await 5"), intern = TRUE), "5")
})

test_that("process.exit(), and code that takes too long, end the session", {
  local_node()
  node_run("const a = 1")
  expect_error(node_run(c("a", "process.exit(3)", "2"), intern = TRUE),
    "the node session ended with exit status 3 \\(`process.exit\\(\\)`, or a crash\\).*:\n1")
  expect_equal(node_run("typeof a", intern = TRUE), "'undefined'")
  msg <- tryCatch(node_run(c("process.pid", "while (true) {}"), timeout = 1), error = conditionMessage)
  expect_match(msg, "within 1 seconds.*:\n[0-9]+")
  # (Node's own process is a child of the one that conch started)
  pid <- as.integer(regmatches(msg, regexpr("(?<=\n)[0-9]+", msg, perl = TRUE)))
  skip_on_os("windows")
  for (i in 1:20) if (tools::pskill(pid, 0)) Sys.sleep(0.1)
  expect_false(tools::pskill(pid, 0))
})

test_that("node chunks take the options shell chunks do, and `values`", {
  local_node()
  md <- knit_text(c(
    "```{node}", "const f = x => x + 1", "f(1)", "f(2)", "```", "",
    "```{node, comment = ''}", "//| echo: false", "f(3)", "```", "",
    "```{node, results = 'hold'}", "f(4)", "f(5)", "```", "",
    "```{node, session = 'other'}", "typeof f", "```", "",
    "```{node}", "//| values: false", "f(6)", "console.log('said')", "```", "",
    "```{node, error = TRUE}", "f(7)", "nope", "f(8)", "```"
  ))
  expect_match(md, "f(1)\n```\n\n```\n// 2\n```\n\n``` javascript\nf(2)\n```\n\n```\n// 3\n```", fixed = TRUE)
  expect_match(md, "\n\n```\n4\n```", fixed = TRUE)
  expect_match(md, "f(4)\nf(5)\n```\n\n```\n// 5\n// 6\n```", fixed = TRUE)
  expect_match(md, "typeof f\n```\n\n```\n// 'undefined'\n```", fixed = TRUE)
  expect_match(md, "f(6)\nconsole.log('said')\n```\n\n```\n// said\n```", fixed = TRUE)
  expect_match(md, paste0(
    "nope\n```\n\n```\n// Uncaught ReferenceError: nope is not defined\n//     at [eval]:2:1\n```\n\n",
    "``` javascript\nf(8)\n```"
  ), fixed = TRUE)
  expect_error(
    knit_text(c("```{node, error = FALSE}", "1", "nope", "```")),
    "node stopped at an error:\n1\nUncaught ReferenceError: nope"
  )
  expect_error(knit_text(c("```{node, error = FALSE, timeout = 1}", "while (true) {}", "```")), "within 1 seconds")
})

test_that("a cached node chunk still has its effects", {
  local_node()
  dir <- withr::local_tempdir()
  text <- c("```{node a, cache = TRUE}", "const i = 5", "```", "", "```{node b}", "i", "```")
  expect_match(knit_text(text, dir), "// 5")
  node_restart()
  expect_match(knit_text(text, dir), "// 5")
})

test_that("a node chunk runs by itself in RStudio and Positron", {
  local_node()
  withr::local_options(rstudio.notebook.executing = TRUE)
  run <- function(...) eng_node(list(engine = "node", code = c(...), eval = TRUE))
  expect_equal(run("const i = 2", "i", "i + 1"), list("2\n3\n"))
  out <- run("i", "nope")
  expect_match(out[[1]], "^2\nUncaught ReferenceError: nope")
  expect_equal(conditionMessage(out[[2]]), "Error: node stopped at an error\n")
  code <- c("//| values: false", "i", "console.log('said')")
  expect_equal(run(code), list("said\n"))
  withr::local_options(rstudio.notebook.executing = NULL)
  local_mocked_bindings(editor_document = function() {
    list(path = "", lines = c("```{node}", code, "```"), row = 2)
  })
  expect_output(run_chunk(), "^said$")
})

test_that("conch finds Node by its path or its folder", {
  dir <- withr::local_tempdir()
  program <- if (is_windows()) file.path(dir, "node.exe") else file.path(dir, "bin", "node")
  dir.create(dirname(program), showWarnings = FALSE)
  file.create(program)
  withr::local_options(conch.node = dir)
  expect_equal(shell_path("node"), program)
  expect_equal(shell_path("node", "/no/such"), "/no/such")
  expect_equal(node_path(on_path = "", folders = c("/no/such", dir)), program)
  expect_error(node_path(on_path = "", folders = "/no/such"), "can't find Node; set `options\\(conch.node = \\)`")
  expect_equal(newest_node(c("a/v9.1.0", "a/v20.2.0/installation", "a/v20.10.1")),
    c("a/v20.10.1", "a/v20.2.0/installation", "a/v9.1.0"))
  expect_equal(newest_node(character()), character())
})

test_that("a vhs chunk can't record Node yet, and says so", {
  expect_error(shell_start("node", "default", tempdir()), "can't record Node sessions yet")
})

test_that("with collapse, a chunk is one block", {
  local_fresh_sessions("node")
  expect_equal(
    as.vector(trimws(knit_text("```{node, collapse=TRUE}\nx = 1\nx + 1\nx + 2\n```"))),
    "``` javascript\nx = 1\nx + 1\n// 2\nx + 2\n// 3\n```"
  )
})
