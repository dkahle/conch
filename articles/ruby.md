# Ruby

knitr can run Ruby by itself, but it starts a new Ruby for every chunk,
so nothing carries over from one to the next. With conch loaded, every
`ruby` chunk in a document runs in one long-lived Ruby process: the
variables, methods and classes one chunk makes are there for the chunks
after it, and so are the libraries it loaded. Each statement’s output
follows its code, and the value of an expression shows, as in irb.

## Setting up

conch runs Ruby 2.6 or newer. macOS comes with 2.6, which is from 2018;
for a current one, install Homebrew’s (`brew install ruby`). On Debian
or Ubuntu, `sudo apt install ruby`; on Windows, use
[RubyInstaller](https://rubyinstaller.org). Then load conch in an R
chunk at the top of the document, which `include: false` can hide:

``` r

library(conch)
```

From there on, every `ruby` chunk runs in one shared Ruby. This vignette
is built that way.

## One Ruby for the whole document

``` ruby
shells = { "conch" => 30, "whelk" => 20, "cowrie" => 5 }

def bar(length)
  "=" * (length / 5)
end
```

The next chunk has the variable and the method:

``` ruby
shells.values.sum
#> 55

shells.each do |name, length|
  puts "#{name.ljust(8)}#{bar(length)}"
end
#> conch   ======
#> whelk   ====
#> cowrie  =
```

A class can be opened again in a later chunk, as anywhere in Ruby:

``` ruby
class Shell
  attr_reader :name, :length

  def initialize(name, length)
    @name, @length = name, length
  end
end

all = shells.map { |name, length| Shell.new(name, length) }
```

``` ruby
class Shell
  include Comparable

  def <=>(other)
    length <=> other.length
  end
end

all.max.name
#> "conch"
```

## What shows

A chunk shows what its code prints, and the value of each expression, as
`inspect` writes it. That’s what irb shows after `=>`:

``` ruby
words = %w[conch whelk cowrie]

words.map(&:length)
#> [5, 5, 6]

words.group_by(&:length)
#> {5 => ["conch", "whelk"], 6 => ["cowrie"]}

words.first; words.last
#> "cowrie"
```

(When statements share a line, only the last one’s value shows.) Some
values would only be in the way, so they don’t show: those of
assignments and definitions, `nil`, what loops such as `each` and
`times` return, and those of commands such as `require`, `include`, `p`
and `system`. To see one of them, put it in parentheses:

``` ruby
(longest = words.max_by(&:length))
#> "cowrie"
```

`pp` prints long arrays and hashes on several lines.

With `values: false`, a chunk shows only what it prints, as with knitr’s
own `ruby` engine. For a whole document, say
`knitr::opts_chunk$set(values = FALSE)` in the setup chunk.

``` ruby
words << "limpet"
puts "#{words.length} words"
#> 4 words
```

`results: hold` puts all of a chunk’s output after all of its code, in
one piece:

``` r

words.length
words.last
#> 4
#> "limpet"
```

## Errors

An error stops the chunk, and the render unless the chunk has
`error: true`. Then the error follows the statement that failed, and the
code after it shows without output:

``` ruby
def halve(n)
  raise ArgumentError, "#{n} is odd" if n.odd?
  n / 2
end

halve(4)
#> 2

halve(5)
#> -e:2:in 'Object#halve': 5 is odd (ArgumentError)
#>  from -e:8:in '<main>'

halve(6)
```

The message is Ruby’s. It calls the code `-e`, which is Ruby’s name for
code that isn’t in a file, and counts lines from the top of the chunk.
For an error in a method, the first line is in the chunk that defines
the method, and the last one in the chunk that runs:

``` r

halve(7)
#> -e:2:in 'Object#halve': 7 is odd (ArgumentError)
#>  from -e:1:in '<main>'
```

Ruby reads the whole of a chunk before any of it runs, so one with a
syntax error does nothing but say where the error is:

``` ruby
puts "this doesn't run"
halve(8
#> -e:2: syntax error found (SyntaxError)
#>   1 | puts "this doesn't run"
#> > 2 | halve(8
#>     |        ^ unexpected end-of-input; expected a `)` to close the arguments
```

## Files and libraries

A session starts in the document’s folder, so
`require_relative "helper"` loads `helper.rb` from there, and
`File.read("shells.csv")` reads a file next to the document. Gems load
with `require`, if the Ruby that conch runs has them. For the ones in a
project’s `Gemfile`, start with `require "bundler/setup"`.

## From R

[`ruby_run()`](https://www.kahle.io/conch/reference/ruby_run.md) runs
code in a session from R. It prints the output, or with `intern = TRUE`
returns the lines.

``` r

ruby_run("words.sort")
#> ["conch", "cowrie", "limpet", "whelk"]

ruby_run("puts words.map(&:upcase)", intern = TRUE)
#> [1] "CONCH"  "WHELK"  "COWRIE" "LIMPET"
```

[`ruby_restart()`](https://www.kahle.io/conch/reference/zsh_restart.md)
kills a session; the next chunk or call that uses it starts a fresh
Ruby.

## Finding Ruby

conch starts the Ruby that `options(conch.ruby = )` names (the program,
or the folder it’s installed in). Otherwise it looks for `ruby` on the
`PATH`, then where rbenv, asdf, mise, RVM and Homebrew put it, or on
Windows, RubyInstaller. It takes the Ruby that comes with macOS only if
it finds no other. A chunk’s `engine.path` does the same for the chunk
that starts a session. `RUBY_VERSION` says which one you got:

``` r

RUBY_VERSION
#> "4.0.10"
```

## Chunk options

Along with knitr’s usual ones (`eval`, `echo`, `include`, `collapse`,
`results`, …), `ruby` chunks take:

- `values`: whether the values of expressions show, as above. The
  default is `true`.
- `session`: the session to run in. Each name is its own Ruby; the
  default is `"default"`.
- `timeout`: seconds to wait before killing code that takes too long.
  The default is `getOption("conch.timeout", Inf)`.
- `error`: whether an error lets the render go on.
- `engine.path`: the Ruby to start, as above.

## How it works

Each session is a Ruby process that conch starts and holds open, which
runs a short program of conch’s. For each chunk, conch writes the code
to a temporary file and tells that program its name. The program splits
the code into statements with Ripper, Ruby’s own parser, and runs them
one at a time with `eval`, at the top level, with a marker line between
their outputs.

## Things to know

- **The code runs as a script does, not as in irb.** Methods defined at
  the top level are private, `__FILE__ == $0` is true, and `return` ends
  the chunk. irb’s own commands and `_` aren’t there, and your `.irbrc`
  doesn’t run.
- **A chunk can’t ask for input.** `gets` returns `nil`, and
  `STDIN.read` an empty string.
- **`exit` ends the session**; conch says so, and the next chunk gets a
  fresh Ruby. `at_exit` blocks run then, but not when conch ends the
  session, as at the end of a render. (Test libraries that run their
  tests at exit, such as `minitest/autorun`, need to be told to run.)
- **`DATA` doesn’t exist.** `__END__` ends a chunk’s code, but Ruby has
  `DATA` only for a script in a file.
- **What a thread prints** after its chunk has ended shows in the next
  one.
- **Sessions last as long as the R process**, as R’s own variables do.
  `quarto render` and the RStudio buttons start a new R process each
  time, so every render starts fresh. If you render repeatedly from one
  R console, call `ruby_restart(NULL)` between renders.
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
  runs the `ruby` chunks.
