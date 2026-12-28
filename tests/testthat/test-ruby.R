local_ruby <- function(env = parent.frame()) local_fresh_sessions("ruby", env)

test_that("variables, methods, classes and libraries carry over between calls", {
  local_ruby()
  ruby_run(c("x = 5", "def double(n)", "  n * 2", "end", "class Shell", "  attr_accessor :name", "end"))
  ruby_run(c("require 'json'", "Whelk = Shell.new", "Whelk.name = 'whelk'", "$count = 3"))
  expect_equal(ruby_run("double(x) + $count", intern = TRUE), "13")
  expect_equal(ruby_run("Whelk.name", intern = TRUE), "\"whelk\"")
  expect_equal(ruby_run("puts JSON.generate([x, nil])", intern = TRUE), "[5,null]")
  # a class can be opened again, and nothing of conch's is among the variables
  ruby_run(c("class Shell", "  def shout; name.upcase; end", "end"))
  expect_equal(ruby_run(c("Whelk.shout", "local_variables"), intern = TRUE), c("\"WHELK\"", "[:x]"))
})

test_that("each statement's output comes back with its lines", {
  local_ruby()
  res <- run_ruby(c(
    "x = 1", "", "# a comment", "x + 1", "words = %w[a b].map do |w|", "  w * 2", "end", "puts words; 3",
    "text = <<~A + <<~B", "  one", "A", "  two", "B", "text", "if x == 1", "  :yes", "else", "  :no", "end",
    "[3, 1, 2]", "  .sort", "  .first(2)", "=begin", "x", "=end", "4 # four", "# the end"
  ))
  expect_equal(res$status, 0)
  expect_equal(res$starts, c(1L, 2L, 5L, 8L, 9L, 14L, 15L, 20L, 23L, 27L))
  expect_equal(res$units, c(
    "", "2\n", "", "aa\nbb\n3\n", "", "\"one\\ntwo\\n\"\n", ":yes\n", "[1, 2]\n", "4\n", ""
  ))
})

test_that("values show as irb writes them, except where they'd be in the way", {
  local_ruby()
  quiet <- c(
    "a = 1", "a += 1", "b, c = 1, 2", "h = {}", "h[:k] = 1", "nil", "def f; end", "class A; end",
    "module B; end", "private def g; end", "require 'set'", "include Comparable", "a = 2 if a", "p", "public",
    "if a then b = 2 else c = 3 end", "3.times { }", "[1].each { |i| i }", "[1].each do |i| i end", "[1].each(&:to_s)",
    "for i in [1] do end", "while false do end", "srand 1", "begin; a = 3; end", "alias f2 f"
  )
  expect_equal(run_ruby(quiet)$units, rep("", length(quiet)))
  shown <- c(
    "(a = 5)" = "5", "a" = "5", "a == 5" = "true", "[1, nil]" = "[1, nil]", "\"q\\n\"" = "\"q\\n\"", ":s" = ":s",
    "f.nil?" = "true", "1.0 / 3" = "0.3333333333333333", "[2, 1].sort!" = "[1, 2]", "false" = "false",
    "a > 1 ? :big : :small" = ":big", "h.each_pair.to_a" = "[[:k, 1]]", "p(1)" = "1", "1; 2" = "2",
    "self" = "main", "if a then 1 end" = "1", "3.times.map { |i| i }" = "[0, 1, 2]",
    "[1].map(&:to_s)" = "[\"1\"]"
  )
  expect_equal(run_ruby(names(shown))$units, paste0(shown, "\n"))
  # an object of BasicObject's kind can't say what it is
  out <- ruby_run(c("class Bare < BasicObject; end", "Bare.new"), intern = TRUE)
  expect_equal(out, "(Object doesn't support #inspect)")
  # without them, only what the code prints
  expect_equal(run_ruby(c("a", "puts 1; 2", "p 3"), values = FALSE)$units, c("", "1\n", "3\n"))
  expect_error(run_ruby("a", values = "no"), "must be TRUE or FALSE")
})

test_that("an error stops the code, in Ruby's words, without conch's lines", {
  local_ruby()
  res <- run_ruby(c("x = 1", "x", "def half(n)", "  raise ArgumentError, \"odd\" if n.odd?", "end", "half(3)", "4"))
  expect_equal(res$status, 1)
  expect_equal(res$units[c(1, 2, 3, 5)], c("", "1\n", "", ""))
  expect_match(res$units[4], "^-e:4:in [`'].*half': odd \\(ArgumentError\\)\n\tfrom -e:6:in [`']<main>'\n$")
  # a method reports the lines of the chunk that defines it
  out <- ruby_run("half(5)", intern = TRUE)
  expect_match(out[1], "^-e:4:")
  expect_match(out[2], "from -e:1:in [`']<main>'$")
  expect_length(out, 2)
  # an error with a cause, and one that the code itself writes about
  out <- ruby_run(c("begin; Integer('z'); rescue; raise 'outer'; end"), intern = TRUE)
  expect_match(out[1], "outer (RuntimeError)", fixed = TRUE)
  expect_match(paste(out, collapse = "\n"), "invalid value for Integer(): \"z\" (ArgumentError)", fixed = TRUE)
  expect_no_match(out, "conch")
  code <- "begin; half(3); rescue => e; puts e.backtrace, e.full_message(highlight: false); end"
  out <- ruby_run(code, intern = TRUE)
  expect_length(out, 4)
  expect_no_match(out, "conch")
  # one that isn't a StandardError, and one that never ends
  expect_match(ruby_run("raise NotImplementedError, 'later'", intern = TRUE)[1], "later (NotImplementedError)", fixed = TRUE)
  expect_match(ruby_run(c("def deep; deep; end", "deep"), intern = TRUE)[1], "stack level too deep (SystemStackError)", fixed = TRUE)
  expect_match(ruby_run("throw :ball", intern = TRUE)[1], "uncaught throw :ball", fixed = TRUE)
  # one that the code catches (Ruby 3.1 to 3.3 look up where it was for the message)
  out <- ruby_run("begin; nil + 1; rescue => e; puts e.message; end", intern = TRUE)
  expect_match(out, "^undefined method [`']\\+' for nil")
  expect_null(attr(out, "status"))
  # one that can't say what it is
  out <- ruby_run(c("class Mute < StandardError; def message; raise 'no'; end; end", "raise Mute"), intern = TRUE)
  expect_match(out, "^-e:2:in [`']<main>': Mute$")
  expect_equal(ruby_run("x", intern = TRUE), "1")
})

test_that("after a syntax error, none of the code has run", {
  local_ruby()
  out <- ruby_run(c("y = 1", "puts 'ran'", "foo("), intern = TRUE)
  expect_equal(attr(out, "status"), 2)
  expect_match(out[1], "^-e:3: syntax error")
  expect_equal(ruby_run("defined?(y).inspect", intern = TRUE), "\"nil\"")
  for (code in c("def f", "\"abc", "[1,", "if true", "x = <<A", "class", ".to_s")) {
    expect_equal(attr(ruby_run(code, intern = TRUE, timeout = 20), "status"), 2)
  }
  # `/` divides a variable, even one from an earlier run
  ruby_run("six = 6")
  expect_equal(ruby_run("six /2", intern = TRUE), "3")
})

test_that("code sees what a script would", {
  local_ruby()
  code <- c("[self.to_s, __FILE__, __LINE__, __method__, $0, ARGV]", "__FILE__ == $0", "caller.nil?")
  expect_equal(ruby_run(code, intern = TRUE), c("[\"main\", \"-e\", 1, nil, \"-e\", []]", "true", "false"))
  # methods defined at the top level are private, unless the code says otherwise
  out <- ruby_run(c("def hidden; end", "5.hidden"), intern = TRUE)
  expect_match(out[1], "private method [`']hidden' called")
  expect_equal(ruby_run("DATA_SET = [1]\nDATA_SET.frozen?", intern = TRUE), "false")
  out <- ruby_run(c("# frozen_string_literal: true", "", "s = 'a'", "s << 'b'"), intern = TRUE)
  expect_match(out[1], "^-e:4:.*can't modify frozen String")
  expect_equal(ruby_run(c("s = String.new('a')", "s << 'b'"), intern = TRUE), "\"ab\"")
  # a file of the document's, from its folder
  dir <- withr::local_tempdir()
  withr::local_dir(dir)
  cat("def helper; __FILE__; end\n", file = "helper.rb")
  ruby_restart()
  expect_equal(
    ruby_run(c("require_relative 'helper'", "File.basename(helper)", "Dir.children('.')"), intern = TRUE),
    c("\"helper.rb\"", "[\"helper.rb\"]")
  )
  # `return` ends a script, and __END__ the code
  expect_equal(ruby_run(c("puts 1", "return", "puts 2"), intern = TRUE), "1")
  expect_equal(ruby_run(c("puts 1", "__END__", "puts 2"), intern = TRUE), "1")
  expect_equal(ruby_run(c("BEGIN { puts 0 }", "puts 1"), intern = TRUE), c("0", "1"))
})

test_that("input is empty, and never what conch sends", {
  local_ruby()
  code <- c("gets.nil?", "STDIN.read", "$stdin.each_line.to_a", "[gets, readlines]", "STDIN.eof?")
  out <- ruby_run(code, intern = TRUE, timeout = 20)
  expect_equal(out, c("true", "\"\"", "[]", "[nil, []]", "true"))
  code <- c("system(RbConfig.ruby, '-e', 'p STDIN.read')", "7")
  expect_equal(ruby_run(code, intern = TRUE, timeout = 20), c("\"\"", "7"))
  # (gets and chomp go by $/)
  expect_equal(ruby_run("$/ = nil", timeout = 20), 0)
  expect_equal(ruby_run(c("$/ = \"\\n\"", "\"a\\n\".chomp"), intern = TRUE, timeout = 20), "\"a\"")
})

test_that("output comes in the order it was written, from other programs too", {
  local_ruby()
  code <- c(
    "print 'a'", "$stderr.puts 'b'", "puts 'c'", "system('echo d')", "STDERR.puts 'e'", "`echo f`",
    "warn 'g'", "STDOUT.write(\"h\\n\")"
  )
  res <- run_ruby(code)
  expect_equal(gsub(" ?\r?\n", "\n", res$units), c("a", "b\n", "c\n", "d\n", "e\n", "\"f\\n\"\n", "g\n", "h\n2\n"))
  expect_equal(ruby_run(c("$stdout.sync = false", "print 'x'; 5"), intern = TRUE), "x5")
  expect_equal(ruby_run(c("print 'x'", "$stderr.print 'y'", "print 'z'"), intern = TRUE), "xyz")
})

test_that("code can send its output elsewhere, or close it", {
  local_ruby()
  code <- c(
    "require 'stringio'", "$stdout = StringIO.new", "puts 'caught'", "text = $stdout.string", "$stdout = STDOUT",
    "text"
  )
  expect_equal(ruby_run(code, intern = TRUE, timeout = 20), "\"caught\\n\"")
  expect_equal(ruby_run(c("STDOUT.reopen(File::NULL)", "puts 'gone'", "6"), timeout = 20, intern = TRUE)[-1], "6")
  expect_match(ruby_run(c("STDOUT.close", "puts 1"), intern = TRUE, timeout = 20)[1], "closed stream (IOError)", fixed = TRUE)
  expect_equal(ruby_run("7", intern = TRUE, timeout = 20), "7")
})

test_that("what a thread prints after its run shows in the next one", {
  local_ruby()
  expect_equal(ruby_run(c("t = Thread.new { sleep 0.2; puts 'late' }", "1"), intern = TRUE), "1")
  Sys.sleep(1)
  expect_equal(run_ruby(c("2", "3"))$units, c("late\n2\n", "3\n"))
  out <- ruby_run("Thread.new { raise 'in a thread' }.join", intern = TRUE)
  expect_match(out, "in a thread (RuntimeError)", fixed = TRUE, all = FALSE)
  expect_no_match(out, "conch")
})

test_that("a copy of the process that the code makes doesn't answer for it", {
  skip_on_os("windows")
  local_ruby()
  code <- c("pid = fork", "puts pid.nil? ? 'child' : 'parent' unless pid && Process.wait", "8")
  out <- ruby_run(code, intern = TRUE, timeout = 20)
  expect_equal(sort(out), c("8", "8", "child"))
  expect_equal(ruby_run("9", intern = TRUE, timeout = 20), "9")
})

test_that("text in any language, and a lot of it, arrives whole", {
  local_ruby()
  expect_equal(
    ruby_run(c("# caf\u00e9", "s = 'caf\u00e9 \u8c9d \U1F41A'", "s", "puts s", "s.length"), intern = TRUE),
    c("\"caf\u00e9 \u8c9d \U1F41A\"", "caf\u00e9 \u8c9d \U1F41A", "8")
  )
  out <- run_ruby("puts 'conch ' * 500_000; 'end'")$units
  expect_equal(nchar(out), 3e6 + 7)
  expect_match(substring(out, 3e6 - 5), "^conch \n\"end\"\n$")
})

test_that("exiting, and code that takes too long, end the session", {
  local_ruby()
  ruby_run("x = 1")
  expect_error(
    ruby_run(c("at_exit { puts 'bye' }", "x", "exit 3", "puts 'no'"), intern = TRUE),
    "session ended with exit status 3 \\(`exit`, or a crash\\).*:\n1\nbye"
  )
  expect_equal(ruby_run("defined?(x).inspect", intern = TRUE), "\"nil\"")
  expect_error(ruby_run("abort 'enough'"), "exit status 1 .*\nenough")
  expect_error(ruby_run(c("puts 3", "loop { }"), timeout = 1), "within 1 seconds.*:\n3")
  expect_equal(ruby_run("4", intern = TRUE), "4")
})

test_that("ruby chunks take the options shell chunks do", {
  local_ruby()
  md <- knit_text(c(
    "```{ruby}", "x = 5", "x", "puts x + 1", "```", "",
    "```{ruby, comment = ''}", "x", "```", "",
    "```{ruby, values = FALSE}", "x", "puts 'only this'", "```", "",
    "```{ruby, results = 'hold'}", "x", "2", "```", "",
    "```{ruby, session = 'other'}", "defined?(x).inspect", "```", "",
    "```{ruby, error = TRUE}", "1", "raise 'no'", "3", "```"
  ))
  expect_match(md, "x = 5\nx\n```\n\n```\n## 5\n```\n\n``` ruby\nputs x + 1\n```\n\n```\n## 6\n```", fixed = TRUE)
  expect_match(md, "\n```\n5\n```", fixed = TRUE)
  expect_match(md, "x\nputs 'only this'\n```\n\n```\n## only this\n```", fixed = TRUE)
  expect_match(md, "x\n2\n```\n\n```\n## 5\n## 2\n```", fixed = TRUE)
  expect_match(md, "## \"nil\"\n```", fixed = TRUE)
  expect_match(md, "no \\(RuntimeError\\)\n```\n\n``` ruby\n3\n```")
  expect_error(
    knit_text(c("```{ruby, error = FALSE}", "1", "raise 'no'", "```")),
    "ruby stopped at an error:\n1\n-e:2:.*no \\(RuntimeError\\)"
  )
  expect_error(
    knit_text(c("```{ruby, error = FALSE}", "1", "x = (", "```")),
    "ruby found a syntax error, so none of the code ran:\n-e:2: syntax error"
  )
  expect_error(knit_text(c("```{ruby, error = FALSE, timeout = 1}", "loop { }", "```")), "within 1 seconds")
})

test_that("a cached ruby chunk still has its effects", {
  local_ruby()
  dir <- withr::local_tempdir()
  text <- c("```{ruby a, cache = TRUE}", "i = 5", "```", "", "```{ruby b}", "i", "```")
  expect_match(knit_text(text, dir), "## 5")
  ruby_restart()
  expect_match(knit_text(text, dir), "## 5")
})

test_that("a ruby chunk runs by itself in RStudio", {
  local_ruby()
  withr::local_options(rstudio.notebook.executing = TRUE)
  run <- function(...) eng_ruby(list(engine = "ruby", code = c(...), eval = TRUE))
  expect_equal(run("i = 2", "i", "i + 1"), list("2\n3\n"))
  out <- run("i", "raise 'no'")
  expect_match(out[[1]], "^2\n-e:2:.*no")
  expect_equal(conditionMessage(out[[2]]), "Error: ruby stopped at an error\n")
})

test_that("conch finds Ruby by its path or its folder, and Apple's last", {
  dir <- withr::local_tempdir()
  dir.create(file.path(dir, "bin"))
  ruby <- file.path(dir, "bin", exe("ruby"))
  file.create(ruby)
  withr::local_options(conch.ruby = dir)
  expect_equal(shell_path("ruby"), ruby)
  expect_equal(shell_path("ruby", "/no/such"), "/no/such")
  expect_equal(ruby_path("", c("/no/such", dir)), ruby)
  expect_error(ruby_path("", character()), "can't find Ruby; set")
  skip_if_not(Sys.info()[["sysname"]] == "Darwin" && file.exists("/usr/bin/ruby"))
  expect_equal(ruby_path("/usr/bin/ruby", dir), ruby)
  expect_equal(ruby_path("/usr/bin/ruby", character()), "/usr/bin/ruby")
})

test_that("a vhs chunk can't record Ruby yet, and says so", {
  expect_error(shell_start("ruby", "default", tempdir()), "can't record Ruby sessions yet")
})
