// conch's side of a Node session; R/driver.R describes the lines that go back and forth.
//
// conch starts `node conch.js`. That starts Node again, on this same file, with other files
// open: nothing on stdin, so that code which reads it gets to its end at once, conch's lines on
// 3, and on 4 a copy of stdout for the markers, which the code can't redirect or close. (There's
// no other way to do that which works on Windows too.)
//
// The code runs one statement after the other, without a pause between them, as in a script:
// promises and timers have their turn after the last one. Statements run with node:vm, which
// returns their values and takes line numbers. But a later chunk may declare a `const`, `let` or
// `class` of the same name again, and `await` may stand outside of functions. V8 allows both
// only in its REPL mode, and node:inspector is the way to that.
//
// (This has its own copies of what it uses, for the code can declare a `process` or an `Array`,
// and change fs.)
'use strict'
const { Array, Atomics, Buffer, Date, Error, Int32Array, Map, Object, process } = globalThis
const { Promise, setImmediate, setTimeout, SharedArrayBuffer, String } = globalThis

const [major, minor] = process.versions.node.split('.').map(Number)
if (major < 20 || (major === 20 && minor < 12)) {
  console.log('conch needs Node 20.12 or later, and this is ' + process.version)
  process.exit(1)
}
if (process.argv[2] === 'session') session()
else launch()

function launch () {
  // (--expose-internals is for the parser)
  const child = require('child_process').spawn(
    process.execPath, ['--expose-internals', __filename, 'session'],
    { stdio: ['ignore', 1, 1, 0, 1], windowsHide: true }
  )
  child.on('error', e => {
    console.log(e.message)
    process.exit(1)
  })
  child.on('exit', (status, signal) => {
    if (signal) process.kill(process.pid, signal)
    process.exit(status ?? 1)
  })
}

function session () {
  const { readFileSync, writeSync } = require('fs')
  const inspector = require('inspector')
  const { Module, builtinModules, createRequire } = require('module')
  const path = require('path')
  const { inspect, types: { isNativeError } } = require('util')
  const { promiseHooks } = require('v8')
  const vm = require('vm')
  // What `setTimeout()`, `server.listen()` and `stream.on()` return would show as pages of Node's
  // insides, so those values don't.
  const hidden = [
    require('events'), setTimeout(() => {}, 1).unref().constructor,
    setImmediate(() => {}).constructor
  ]

  // Node's own parser, which its REPL uses too
  let acorn
  try {
    acorn = require('internal/deps/acorn/acorn/dist/acorn')
  } catch {
    console.log("conch can't find the parser that Node has inside; " + process.version +
      ' may be too new for it')
    process.exit(1)
  }

  // ---- what the code sees ----

  // what node calls code that isn't in a file
  const NAME = '[eval]'
  // `import()` finds packages and files from the folder that Node started in. The inspector's
  // code has no `import()`, so there it's a function of the same length that stands in for it,
  // which leaves the columns in messages as they are.
  const IMPORT = '\u0131mport'
  const main = new Module(NAME)
  main.filename = path.join(process.cwd(), NAME)
  main.paths = Module._nodeModulePaths(process.cwd())
  const requireHere = createRequire(main.filename)
  requireHere.main = main
  const importHere = compile('(name, options) => import(name, options)').runInThisContext()
  // (Node warns, once, that `import()` in node:vm is experimental)
  const { emitWarning } = process
  process.emitWarning = () => {}
  const ready = importHere('node:path').finally(() => { process.emitWarning = emitWarning })
  const define = (name, value) => Object.defineProperty(globalThis, name, {
    value, configurable: true, enumerable: false, writable: true
  })
  define('module', main)
  define('exports', main.exports)
  define('require', requireHere)
  define('__filename', NAME)
  define('__dirname', process.cwd())
  define(IMPORT, importHere)
  // Node's own modules are there by name, as with `node -e` and in its REPL.
  for (const name of builtinModules) {
    if (/^_|[/:]/.test(name) || name in globalThis) continue
    Object.defineProperty(globalThis, name, {
      configurable: true, enumerable: false, get: () => requireHere(name), set: v => define(name, v)
    })
  }
  process.argv.splice(1)
  process.execArgv.splice(0)
  delete process.mainModule
  delete require.cache[__filename]
  for (const s of [process.stdout, process.stderr]) {
    // Otherwise what's written to a full pipe waits its turn, and comes after the marker.
    s._handle?.setBlocking?.(true)
    // `process.stdout.end()` would shut the pipe for conch too.
    s._final = done => done()
  }
  // A stack trace ends where the code does. After that come node:vm or node:inspector, and conch.
  const format = Error.prepareStackTrace ??
    ((e, trace) => [Error.prototype.toString.call(e), ...trace].join('\n    at '))
  Error.prepareStackTrace = function prepareStackTrace (e, trace) {
    const file = trace.map(site => site.getScriptNameOrSourceURL())
    const end = file.lastIndexOf(NAME) + 1
    const kept = /^node:(vm|inspector)$/.test(file[end]) ? trace.slice(0, end) : trace
    return format(e, kept.filter((_, i) => file[i] !== __filename))
  }

  // ---- conch's own output ----

  function put (text) {
    const bytes = Buffer.from(text)
    for (let at = 0; at < bytes.length;) {
      try {
        at += writeSync(4, bytes, at)
      } catch (e) {
        // (a child process can make the pipe one that doesn't wait)
        if (e.code !== 'EAGAIN') throw e
        Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1)
      }
    }
  }

  // An error as Node's REPL shows it
  function putError (e) {
    let text
    try { text = inspect(e) } catch { text = '[an error that can\'t be shown]' }
    // (it has brackets if there's no stack trace)
    if (isNativeError(e)) text = text.replace(/^\[([^]*)\]$/, '$1')
    put('Uncaught ' + text + '\n')
  }

  function putValue (value) {
    if (value === undefined || hidden.some(type => value instanceof type)) return
    put(inspect(value) + '\n')
  }

  // ---- running code ----

  function compile (code, row = 1) {
    return new vm.Script(code, {
      filename: NAME, lineOffset: row - 1,
      importModuleDynamically: vm.constants.USE_MAIN_CONTEXT_DEFAULT_LOADER
    })
  }

  // Run code in V8's REPL mode. Its first part runs at once, and the rest after what it awaits.
  // Returns whether it's done already, a promise of its value, which fails with its error, and
  // what to call after that.
  function evaluate (code) {
    let done = false
    const inspected = new inspector.Session()
    inspected.connect()
    const post = (method, params, start = () => {}) => new Promise((resolve, reject) => {
      start()
      inspected.post(method, params, (e, res) => e ? reject(e) : resolve(res))
    })
    // For something that the inspector describes, the thing itself
    const fetch = async ({ value, unserializableValue, objectId }) => {
      let got
      define(HOOK, v => { got = v })
      const hook = post('Runtime.evaluate', { expression: HOOK })
      delete globalThis[HOOK]
      await post('Runtime.callFunctionOn', {
        objectId: (await hook).result.objectId, functionDeclaration: 'function (v) { this(v) }',
        arguments: [{ value, unserializableValue, objectId }]
      })
      return got
    }
    define(HOOK, () => { done = true })
    // V8 forgets to hold on to the promise of an evaluation that's still open. Node 22, and the
    // first releases of 24, crash if it's collected as garbage. The evaluation makes it first.
    let held, stop
    const hold = () => { stop = promiseHooks.onInit(promise => { held = promise; stop() }) }
    const running = post('Runtime.evaluate', {
      expression: code.text + (code.awaits ? '' : `\n;${HOOK}()`) + `\n//# sourceURL=${NAME}`,
      replMode: true
    }, hold)
    stop()
    delete globalThis[HOOK]
    const result = running.then(async res => {
      if (res.exceptionDetails) {
        const { exception } = res.exceptionDetails
        throw new Thrown(exception ? await fetch(exception) : res.exceptionDetails.text)
      }
      return code.awaits ? await fetch(res.result) : undefined
    })
    const close = () => {
      inspected.disconnect()
      held = undefined
    }
    result.catch(() => {})
    if (done) close()
    return { done, result, close }
  }
  const HOOK = 'conch_hook'
  class Thrown { constructor (error) { this.error = error } }

  // Resolves when nothing is left to do, which is when a script would end. Node tells, once
  // conch's input doesn't count as something to wait for.
  let onNothing = () => {}
  process.on('beforeExit', () => { input.ref(); onNothing() })
  const nothingLeft = () => new Promise(resolve => { onNothing = resolve; input.unref() })

  // What Node has open: a count of each kind of thing that comes to an end, and how much there
  // is that doesn't, such as servers. (Work in other threads isn't among them.)
  function open () {
    const ending = new Map()
    let lasting = 0
    const count = (kind, n) => ending.set(kind, (ending.get(kind) ?? 0) + n)
    for (const kind of process.getActiveResourcesInfo()) {
      if (LASTING.test(kind)) lasting++
      else count(kind, 1)
    }
    // the connections that a server of the code's has
    for (const h of process._getActiveHandles?.() ?? []) if (h.server) count('TCPSocketWrap', -1)
    return { ending, lasting }
  }
  const LASTING = /ServerWrap$|^UDPWrap$|^FSEvent|^StatWatcher$|^SignalWrap$|^MessagePort$/i
  const pause = ms => new Promise(resolve => {
    setImmediate(() => ms ? setTimeout(resolve, ms).unref() : resolve())
  })

  // Wait for what a run has started, such as timers, requests and child processes, as a script
  // would before it ends. Servers don't count, and neither does what an earlier run has left
  // behind. And 5 seconds have to do, for an interval may never end, or an open connection.
  async function settle (before) {
    const end = Date.now() + 5000
    let over = false
    const nothing = nothingLeft().then(() => { over = true })
    // (between one step of some work and the next, there's nothing to see of it)
    for (let ms = 0, quiet = 0; !over && quiet < 4 && Date.now() < end; ms = Math.min(ms + 1, 20)) {
      await Promise.race([nothing, pause(ms)])
      const { ending, lasting } = open()
      const more = than => [...ending].some(([kind, n]) => n > (than.ending.get(kind) ?? 0))
      quiet = (lasting || more(atStart)) && !more(before) ? quiet + 1 : 0
    }
  }
  let atStart

  function stuck () {
    const words = 'Error: nothing is left that could end this `await`'
    throw new Thrown({ [inspect.custom]: () => words })
  }

  // An error in a callback, or a promise that nobody handles, stops the run that it comes up in,
  // as it would a script. The session goes on. (Between runs, it only shows.)
  let onCrash = () => {}
  process.on('uncaughtException', e => {
    if (process.listenerCount('uncaughtException') > 1) return // (the code has its own)
    putError(e)
    onCrash()
  })

  async function run (tok, file, values) {
    const code = readFileSync(file, 'utf8')
    const plan = split(code)
    input.unref()
    const before = open()
    atStart ??= before
    put(`\n${tok}:starts:${plan.units.map(u => u.row).join(',')}\n`)
    if (plan.problem) {
      put(plan.problem + '\n')
      return 2
    }
    let crashed = false
    const crash = new Promise(resolve => {
      onCrash = () => { crashed = true; resolve() }
    })
    const mark = (unit, status) => put(`\n${tok}:${unit}:${status}\n`)
    let k = 0
    try {
      // As in a script, functions are there from the start.
      for (const u of plan.units) {
        k++
        for (const s of u.statements) {
          if (s.hoisted) s.script.runInThisContext({ displayErrors: false })
        }
      }
      k = 0
      for (const u of plan.units) {
        k++
        for (const s of u.statements) {
          let value
          if (s.hoisted) continue
          if (s.script) {
            value = s.script.runInThisContext({ displayErrors: false })
          } else {
            const { done, result, close } = evaluate(s)
            if (!done) {
              value = await Promise.race([result, crash, nothingLeft().then(stuck)]).finally(close)
            }
          }
          if (crashed) break
          if (values && s.shows) putValue(value)
        }
        if (crashed) break
        mark(k, 0)
      }
    } catch (e) {
      crashed = true
      putError(e instanceof Thrown ? e.error : e)
    }
    const failed = crashed
    if (failed) mark(k, 1)
    await settle(before)
    onCrash = () => {}
    return failed || crashed ? 1 : 0
  }

  // ---- taking code apart ----

  // The code's top-level statements, in units of whole lines: `row` is where a unit starts, after
  // the end of the one before, so that comments and empty lines go with what follows them. Or
  // `problem`, a syntax error's message.
  function split (code) {
    const lines = code.split('\n')
    let tree
    try {
      tree = acorn.parse(code, {
        ecmaVersion: 'latest', sourceType: 'script', locations: true, allowHashBang: true,
        allowAwaitOutsideFunction: true, allowImportExportEverywhere: true
      })
    } catch (e) {
      const problem = syntaxError(code, lines, e)
      if (problem) return { units: [{ row: 1 }], problem }
    }
    // V8 can read it, so it's newer than the parser, and runs as one piece.
    if (!tree) return { units: [{ row: 1, statements: [{ text: code, awaits: true }] }] }

    const units = []
    let strict = ''
    let end = 0
    try {
      for (const node of tree.body) {
        const { line, column } = node.loc.start
        if (/^Export/.test(node.type)) {
          const problem = refusal(lines[line - 1], line, column, "Unexpected token 'export'")
          return { units: [{ row: 1 }], problem }
        }
        if (node.directive === 'use strict') strict = "'use strict';"
        if (line > end) units.push({ row: end + 1, statements: [] })
        units[units.length - 1].statements.push(statement(node, code, strict))
        end = node.loc.end.line
      }
    } catch (e) {
      return { units: [{ row: 1 }], problem: message(e) }
    }
    // what comes after the last statement is only comments
    if (!units.length || lines.slice(end).some(l => l.trim())) {
      units.push({ row: end + 1, statements: [] })
    }
    return { units }
  }

  function statement (node, code, strict) {
    const { line, column } = node.loc.start
    const awaits = hasAwait(node)
    // (with what conch adds on a line of its own, columns stay as they are)
    const padded = text => strict + '\n' + ' '.repeat(column) + text
    if (node.type === 'ImportDeclaration') {
      return { text: '\n'.repeat(line - 1) + importing(node), awaits: true }
    }
    if (awaits || node.type === 'ClassDeclaration' ||
        (node.type === 'VariableDeclaration' && node.kind !== 'var')) {
      let text = code.slice(node.start, node.end)
      visit(node, n => {
        if (n.type !== 'ImportExpression') return
        const at = n.start - node.start
        text = text.slice(0, at) + IMPORT + text.slice(at + IMPORT.length)
      })
      text = line > 1 ? '\n'.repeat(line - 2) + padded(text) : strict + ' '.repeat(column) + text
      return { text, awaits, shows: shows(node, code) }
    }
    return {
      script: compile(padded(code.slice(node.start, node.end)), line - 1),
      hoisted: node.type === 'FunctionDeclaration', shows: shows(node, code)
    }
  }

  // Whether a statement's value shows, as in the REPL: that of an expression, but not if it's
  // only there to change a variable. (In parentheses, that shows too, as in R. But
  // `({ a, b } = c)` can't do without them.) The `true` that writing returns would look like a part
  // of what it writes, and `.then(...)` is there for what it does.
  function shows ({ type, start, directive, expression: e }, code) {
    if (type !== 'ExpressionStatement' || directive === 'use strict') return false
    if (/^(Assignment|Update)Expression$/.test(e.type)) {
      return e.start > start && e.left?.type !== 'ObjectPattern'
    }
    return !/^process\.std(out|err)\.write\(/.test(code.slice(e.start, e.end)) &&
      !(e.type === 'CallExpression' && /^(then|catch|finally)$/.test(e.callee.property?.name))
  }

  function visit (node, f, into = () => true) {
    f(node)
    if (!into(node)) return
    for (const part of Object.values(node)) {
      for (const n of Array.isArray(part) ? part : [part]) {
        if (typeof n?.type === 'string') visit(n, f, into)
      }
    }
  }

  // Is there an `await` in a statement that's not in a function?
  function hasAwait (node) {
    let found = false
    const outside = n => !/Function|^PropertyDefinition$|^StaticBlock$/.test(n.type)
    visit(node, n => {
      if (n.type === 'AwaitExpression' || (n.type === 'ForOfStatement' && n.await) ||
          n.kind === 'await using') found = true
    }, outside)
    return found
  }

  // `import a, { b as c } from 'd'` as the `await import()` that does the same. (Only a module can
  // have the former, and a module can't be continued.)
  function importing (node) {
    const like = (node.attributes ?? []).map(a => `${a.key.raw ?? a.key.name}: ${a.value.raw}`)
    const options = like.length ? `, { with: { ${like.join(', ')} } }` : ''
    const module = `await ${IMPORT}(${node.source.raw}${options})`
    const names = []
    let whole
    for (const s of node.specifiers) {
      if (s.type === 'ImportNamespaceSpecifier') whole = s.local.name
      else {
        const name = s.imported ? s.imported.raw ?? s.imported.name : 'default'
        names.push(`${name}: ${s.local.name}`)
      }
    }
    if (!node.specifiers.length) return `${module}; undefined`
    if (!whole) return `const { ${names.join(', ')} } = ${module}`
    const rest = names.length ? `, { ${names.join(', ')} } = ${whole}` : ''
    return `const ${whole} = ${module}${rest}`
  }

  // What `node` says about code that it can't read: V8's words, if it stumbles over the same line
  // as the parser. "" if V8 has no problem with it.
  function syntaxError (code, lines, e) {
    let theirs = ''
    let what = e.message.replace(/ \(\d+:\d+\)$/, '')
    if (what === "'return' outside of function") {
      what = 'Illegal return statement'
    } else {
      try {
        // (in a function, for its `await`)
        compile('(async () => {\n' + code + '\n})', 0)
        return ''
      } catch (e) {
        theirs = message(e)
      }
    }
    let { line, column } = e.loc
    if (theirs.startsWith(`${NAME}:${line}\n`)) return theirs
    if (!code.slice(e.pos).trim()) {
      what = 'Unexpected end of input'
      line = code.trimEnd().split('\n').length
      column = lines[line - 1].trimEnd().length
    }
    return refusal(lines[line - 1], line, column, what)
  }

  function refusal (text, line, column, what) {
    return `${NAME}:${line}\n${text}\n${' '.repeat(column)}^\n\nSyntaxError: ${what}`
  }

  function message (e) {
    return String(e.stack).replace(/\n {4}at [^]*$/, '')
  }

  // ---- conch's lines ----

  const input = new (require('net').Socket)({ fd: 3, readable: true, writable: false })
  let text = ''
  let last = ready
  input.setEncoding('utf8')
  input.on('data', new_ => {
    text += new_
    const lines = text.split('\n')
    text = lines.pop()
    for (const line of lines) {
      const [tok, file, values] = line.replace(/\r$/, '').split('\t')
      if (!file) continue
      // (straight from the event loop, not from a promise, or promises would come before ticks)
      last = last.then(() => new Promise(resolve => {
        setImmediate(() => resolve(run(tok, file, values !== '0')))
      })).catch(e => {
        put(String(e?.stack ?? e) + '\n')
        return 4
      }).then(status => {
        input.ref()
        put(`\n${tok}:end:${status}\n`)
      })
    }
  })
  input.on('error', () => {})
  input.on('close', () => process.exit(0))
}
