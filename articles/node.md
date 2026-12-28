# Node

knitr can run JavaScript with Node by itself, but it starts a new Node
for every chunk, so nothing carries over from one to the next. With
conch loaded, every `node` chunk in a document runs in one long-lived
Node process: the variables, functions and classes one chunk makes are
there for the chunks after it, and so are the modules it loaded. Each
statement’s output follows its code, and the value of an expression
shows, as in Node’s REPL.

## Setting up

conch runs [Node](https://nodejs.org) 20.12 or newer. On a Mac, install
it with Homebrew (`brew install node`); for Windows and Linux, see
[Node’s download page](https://nodejs.org/en/download). Then load conch
in an R chunk at the top of the document, which `include: false` can
hide:

``` r

library(conch)
```

From there on, every `node` chunk runs in one shared Node. This vignette
is built that way.

## One Node for the whole document

``` javascript
const shells = [
  { name: 'conch', cm: 30 },
  { name: 'whelk', cm: 10 },
  { name: 'cowrie', cm: 4 }
]

const mark = '='

function bar (n) {
  return mark.repeat(n)
}
```

The next chunk has the variable and the function:

``` javascript
shells.reduce((sum, s) => sum + s.cm, 0)
// 44
```

``` javascript

for (const { name, cm } of shells) {
  console.log(name.padEnd(8) + bar(cm))
}
// conch   ==============================
// whelk   ==========
// cowrie  ====
```

A later chunk can declare a name again, even a `const`:

``` javascript
const mark = '~'

bar(10)
// '~~~~~~~~~~'
```

That has to be with the same word, though. If an earlier chunk has
`const mark`, then `let mark` or `function mark ()` is an error, and the
other way round.

## What shows

A chunk shows what its code prints, and the value of each expression, as
Node’s REPL writes it:

``` javascript
shells.map(s => s.name)
// [ 'conch', 'whelk', 'cowrie' ]
```

``` javascript

new Map(shells.map(s => [s.name, s.cm]))
// Map(3) { 'conch' => 30, 'whelk' => 10, 'cowrie' => 4 }
```

``` javascript

'text'; 6 * 7
// 'text'
// 42
```

Some values would only be in the way, so they don’t show: `undefined`,
those of assignments, the `true` of `process.stdout.write()`, the
promise that `.then()` returns, and what `setTimeout()`,
`server.listen()`, `stream.on()` and the like do, which would fill a
page. To see an assignment’s value, put it in parentheses, as in R:

``` javascript
let longest;
(longest = shells.toSorted((a, b) => b.cm - a.cm)[0].name)
// 'conch'
```

Mind the semicolon there. A line that starts with `(`, `[` or `` ` ``
goes on with the statement before it, unless that ends in one.

With `values: false`, a chunk shows only what it prints, as with knitr’s
own `node` engine. For a whole document, say
`knitr::opts_chunk$set(values = FALSE)` in the setup chunk.

``` javascript
shells.push({ name: 'limpet', cm: 5 })
console.log(`${shells.length} shells`)
// 4 shells
```

`results: hold` puts all of a chunk’s output after all of its code, in
one piece:

``` javascript
shells.length
shells.at(-1)
// 4
// { name: 'limpet', cm: 5 }
```

Where an R chunk would mark output with `#>`, a `node` chunk starts it
with `//`, as above, so the code and its output stay valid JavaScript.
With `comment: ""` (Quarto’s default), output appears as it is.

## Modules

Node’s own modules are there by name, as in the REPL, and
[`require()`](https://rdrr.io/r/base/library.html) and `import` load
others. A session starts in the document’s folder, so both find packages
in the `node_modules` there (`npm install` puts them there), and
`./helper.js` is a file next to the document.

``` javascript
import { createHash } from 'node:crypto'

createHash('sha256').update('conch').digest('hex').slice(0, 16)
// '5fdde7b0e721c43a'
```

``` javascript

path.extname('shells.csv')
// '.csv'
```

Node itself has `import` lines only in modules, so conch runs them as
`await import()`, which does the same.

## Code that takes its time

`await` works outside of functions, for as long as it takes.
(`Promise { <pending> }` in the output says that one is missing.)

``` javascript
const sleep = (ms, value) => new Promise(resolve => setTimeout(resolve, ms, value))

await sleep(200, 'slept well')
// 'slept well'
```

What callbacks print shows at the end of their chunk, as it does at the
end of a script:

``` javascript
sleep(100).then(() => console.log('later'));

console.log('first')
// first
// later
```

For that, conch waits until the timers, requests, child processes and so
on that the chunk started have come to an end, but not for longer than 5
seconds. What comes after that shows in the next chunk. For something
slower, use `await`.

A server doesn’t hold up its chunk. It stays up for the chunks after it,
where `await fetch()` can ask it something:

``` js
const server = http.createServer((request, response) => response.end('hello'))
server.listen(8080)
```

## Errors

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error follows the statement that failed, and the
code after it shows without output:

``` javascript
const loudly = shell => {
  return shell.name.toUpperCase()
}

loudly(shells[0])
// 'CONCH'
```

``` javascript

loudly({ cm: 7 })
// Uncaught TypeError: Cannot read properties of undefined (reading 'toUpperCase')
//     at loudly ([eval]:2:21)
//     at [eval]:7:1
```

``` javascript

loudly(shells[1])
```

The message is Node’s. It calls the code `[eval]`, which is Node’s name
for code that isn’t in a file, and counts lines from the top of the
chunk. For an error in a function, the first line is in the chunk that
defines the function, and the last one in the chunk that runs:

``` javascript
loudly({})
// Uncaught TypeError: Cannot read properties of undefined (reading 'toUpperCase')
//     at loudly ([eval]:2:21)
//     at [eval]:1:1
```

An error in a callback, or a promise that fails and that nobody handles,
stops the render too, and shows at the end of its chunk.

Node reads the whole of a chunk before any of it runs, so one with a
syntax error does nothing but say where the error is:

``` javascript
console.log("this doesn't run")
loudly(shells[0]
// [eval]:2
// loudly(shells[0]
//                 ^
// 
// SyntaxError: Unexpected end of input
```

## From R

[`node_run()`](https://www.kahle.io/conch/reference/node_run.md) runs
code in a session from R. It prints the output, or with `intern = TRUE`
returns the lines.

``` r

node_run("shells.length")
#> 4

node_run("console.log(JSON.stringify(shells[0]))", intern = TRUE)
#> [1] "{\"name\":\"conch\",\"cm\":30}"
```

[`node_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
Node.

## Finding Node

conch starts the Node that `options(conch.node = )` names (the program,
or the folder it’s installed in). Otherwise it looks for `node` on the
`PATH`, then where Homebrew, Node’s own installers, Linux, nvm, fnm and
Volta put it. A chunk’s `engine.path` does the same for the chunk that
starts a session. `process.version` says which one you got:

``` javascript
process.version
// 'v26.15.1'
```

## Chunk options

In Quarto, a `node` chunk’s options go in lines that start with `//|`,
as in this vignette. (knitr itself takes `#|` as well.) Along with
knitr’s usual ones (`eval`, `echo`, `include`, `collapse`, `results`,
…), `node` chunks take:

- `values`: whether the values of expressions show, as above. The
  default is `true`.
- `session`: the session to run in. Each name is its own Node; the
  default is `"default"`.
- `timeout`: seconds to wait before killing code that takes too long.
  The default is `getOption("conch.timeout", Inf)`.
- `error`: whether an error lets the render go on.
- `engine.path`: the Node to start, as above.

## How it works

Each session is a Node process that conch starts and holds open, which
runs a short program of conch’s. For each chunk, conch writes the code
to a temporary file and tells that program its name. The program splits
the code into statements with acorn, the parser that Node’s own REPL
uses, and runs them one after the other, with a marker line between
their outputs. A statement that declares a `const`, a `let` or a
`class`, or that has an `await` outside of functions, runs in the mode
that Chrome’s console uses, which allows both; the others run with
Node’s `vm` module.

## Things to know

- **The code runs as a script does, not as a module.**
  [`require()`](https://rdrr.io/r/base/library.html) and `__dirname` are
  there, `import.meta` and `export` aren’t, and code is strict only if
  the chunk starts with `'use strict'`. The REPL’s own commands and `_`
  aren’t there either.
- **TypeScript is a syntax error**, though newer versions of Node can
  run it from a file. A chunk can `import` such a file, if its Node can.
- **A chunk can’t ask for input.** Code that reads standard input finds
  it at its end.
- **`process.exit()` ends the session**; conch says so, and the next
  chunk gets a fresh Node.
- **An interval that never stops** makes its chunk take 5 seconds, and
  goes on in the background. What it prints after that shows in the next
  chunk. `clearInterval()` stops it, and `.unref()` tells conch, like
  Node, not to wait for it.
- **An `await` for something that can’t come any more** is an error,
  where a script would just end.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `node_restart(NULL)` between renders.
- **RStudio’s Run button** runs one chunk in the same session, and shows
  all of its output below it. It needs “Chunk Output Inline” on.
  Stopping a chunk ends its session.
- **In Positron, use
  [`run_chunk()`](https://www.kahle.io/conch/reference/run_chunk.md).**
  It runs the chunk at the cursor in its session, and
  [`?run_chunk`](https://www.kahle.io/conch/reference/run_chunk.md)
  shows how to put it on a key.
- **Caching saves no time.** A cached chunk shows its saved output, but
  conch runs its code again, discarding the output, so later chunks
  still see its effects. Quarto’s `freeze` works as usual.
- **Don’t cache the setup chunk.** If you turn caching on for every
  chunk, give the [`library(conch)`](https://www.kahle.io/conch/) chunk
  `cache: false`. knitr skips a cached R chunk that hasn’t changed, so
  otherwise conch may not load in a later render, and knitr’s own engine
  runs the `node` chunks.
