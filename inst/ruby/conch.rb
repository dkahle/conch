# conch's side of a Ruby session. The first comment in R/driver.R says what conch sends, and
# what this writes back. A line of conch's has one more field: 1 if the values of expressions
# print, as they do in irb, or 0.
#
# The code runs in the binding of the top level, one statement at a time, with "-e" for its file,
# which is what Ruby calls code that isn't in one. This file's own top level is the same one, so
# it has no variables or constants, and its classes have no names.

require "ripper"

Class.new do
  def initialize
    # The code gets these two only as copies: what it reads is empty, and what it does with
    # stdout doesn't change where the markers go. (Programs that it starts get no more.)
    @in = STDIN.dup
    @out = STDOUT.dup
    @out.sync = true
    STDIN.reopen(File::NULL)
    # (or what goes to stderr, or comes from another program, would overtake it)
    STDOUT.sync = true
    $0 = "-e"
    @pid = Process.pid
    @parser = splitter
    mend_highlights if defined?(ErrorHighlight)
  end

  def wait
    # (the "\n"s, here and below, because the code can change what gets and chomp go by)
    while (line = @in.gets("\n"))
      @token, file, values = line.chomp("\n").split("\t")
      next if @token.nil?
      status = begin
        run(File.read(file), values == "1")
      rescue ScriptError, StandardError, SystemStackError => e
        write(e.full_message(highlight: false, order: :top))
        4
      end
      mark("end:#{status}")
      # (a copy of this process, which the code made with fork and didn't end)
      exit if Process.pid != @pid
    end
  end

  private

  # To point at what failed, Ruby 3.1 to 3.3 read the code again. For a file called "-e", they
  # expect the code that came with that option. Here there's none, and the error that this gives
  # would take the place of the message, so have them say what they do for other code from eval.
  def mend_highlights
    RubyVM::AbstractSyntaxTree.singleton_class.prepend(Module.new do
      def of(body, **options)
        super
      rescue TypeError => e
        raise ArgumentError, e.message
      end
    end)
  end

  def mark(text)
    write("\n#{@token}:#{text}\n") if Process.pid == @pid
  end

  # Write to conch, after what the code has written.
  def write(text)
    # (either of them may be closed, or something else by now)
    [$stdout, STDOUT].each { |io| io.flush rescue nil }
    @out.write(text)
  end

  def run(code, values)
    problem = syntax_error(code)
    if problem
      mark("starts:1")
      write(problem.chomp("\n") + "\n")
      return 2
    end
    # (this comment is about all of the code, which Ruby gets in pieces)
    frozen = code =~ /\A(?:\s*#.*\n)*?\s*#.*\bfrozen[-_]string[-_]literal: *true/i
    pieces = split(code)
    mark("starts:#{pieces.map(&:first).join(",")}")
    pieces.each_with_index do |(row, text, quiet), i|
      outcome = if frozen
        evaluate("# frozen_string_literal: true\n#{text}", row - 1, values && !quiet)
      else
        evaluate(text, row, values && !quiet)
      end
      mark("#{i + 1}:#{outcome == :failed ? 1 : 0}")
      return 1 if outcome == :failed
      return 0 if outcome == :returned
    end
    0
  end

  # What's wrong with the code, as Ruby says it, or nil. A variable from an earlier run can
  # make the difference: `x /2` can start a regular expression if Ruby doesn't know x.
  def syntax_error(code)
    old, $VERBOSE = $VERBOSE, nil # (the code's warnings come when it runs)
    RubyVM::InstructionSequence.compile(code, "-e", nil, 1)
    nil
  rescue SyntaxError => e
    begin
      RubyVM::InstructionSequence.compile(variables + code, "-e", nil, 0)
      nil
    rescue SyntaxError
      e.respond_to?(:detailed_message) ? e.detailed_message(highlight: false) : e.message
    end
  ensure
    $VERBOSE = old
  end

  # A line that makes the session's variables known, and does nothing. (Without the semicolon,
  # a line after it that starts with a dot would go on with it.)
  def variables
    TOPLEVEL_BINDING.local_variables.map { |name| "#{name} = " }.join + "nil;\n"
  end

  # Run a statement, and show its value or its error.
  def evaluate(code, row, show)
    outcome = :returned
    value = TOPLEVEL_BINDING.eval(code, "-e", row)
    write("#{inspect_value(value)}\n") if show && !nil.equal?(value)
    outcome = :done
  rescue SystemExit, SignalException
    outcome = :ended
    raise
  rescue Exception => e
    # (what older Rubies make of a `return` outside of a method, which ends a script)
    returned = LocalJumpError === e && e.reason == :return && e.backtrace[0] =~ /in [`']<main>'\z/
    unless returned
      outcome = :failed
      # (conch takes out the lines about this file)
      write(message_of(e).chomp("\n") + "\n")
    end
  ensure
    # (in newer ones, that `return` would leave this whole program)
    return outcome unless outcome == :ended
  end

  # What Ruby says about an error, or, as it does, only the kind if the error can't say what it is.
  def message_of(error)
    error.full_message(highlight: false, order: :top)
  rescue StandardError, ScriptError, SystemStackError
    place, *others = error.backtrace || ["-e"]
    ["#{place}: #{error.class}", *others.map { |line| "\tfrom #{line}" }].join("\n")
  end

  def inspect_value(value)
    value.inspect
  rescue NoMethodError => e
    raise if e.name != :inspect
    "(Object doesn't support #inspect)" # (a BasicObject; this is what irb says)
  end

  # The code's statements: the line each starts on, its text, and whether it's one whose value
  # doesn't show. Comments and empty lines go with the statement after them, and statements that
  # share a line stay together, as in irb.
  def split(code)
    lines = code.lines("\n")
    parser = @parser.new(variables + code, "-e", 0)
    found = parser.parse
    return [[1, code, false]] if parser.error? || !found
    pieces = []
    seen = last = 0
    found.each do |upto, value|
      rows = parser.rows[seen...upto]
      seen = upto
      next if rows.empty? || rows.max == 0
      if pieces.any? && rows.first <= last
        pieces.last[2] = parser.quiet?(value)
      else
        pieces << [last + 1, nil, parser.quiet?(value)]
      end
      last = [last, rows.max].max
      pieces.last[1] = lines[pieces.last[0] - 1..last - 1].join
    end
    rest = lines[last..-1] || []
    pieces << [last + 1, "", true] if pieces.empty? || rest.any? { |line| line =~ /\S/ }
    pieces
  end

  # A parser that gives the statements at the top level, each as the number of tokens up to its
  # end, and what kind it is: :quiet if its value doesn't show, or the name of what it calls.
  def splitter
    Class.new(Ripper) do
      # Commands whose value isn't the point, or that have printed it.
      def commands
        %w[require require_relative load gem include extend using private public srand sleep
          system at_exit p pp]
      end

      # Loops give back what they went through. (A name after a receiver has its dot here.)
      def loops
        /\A\.(each(_(?!with_object)\w+)?|reverse_each|times|upto|downto|step)\z/
      end

      def quiet?(value)
        value = value.last && value.last[1] || :quiet if Array === value
        value == :quiet || commands.include?(value)
      end

      # The lines of the tokens so far.
      def rows
        @rows ||= []
      end

      Ripper::PARSER_EVENTS.each { |event| define_method("on_#{event}") { |*| :value } }
      Ripper::SCANNER_EVENTS.each do |event|
        define_method("on_#{event}") do |text|
          rows << lineno
          text
        end
      end
      %w[sp comment nl ignored_nl semicolon embdoc_beg embdoc embdoc_end __end__].each do |event|
        define_method("on_#{event}") { |text| text }
      end

      def on_stmts_new; []; end
      def on_stmts_add(list, value) list << [rows.size, value]; end
      def on_program(list) list; end

      %w[assign opassign massign def defs class sclass module for].each do |event|
        define_method("on_#{event}") { |*| :quiet }
      end

      def on_vcall(name) name; end
      def on_fcall(name) name; end
      def on_command(name, *) name; end
      def on_call(_, _, name) ".#{name}"; end
      def on_command_call(_, _, name, *) ".#{name}"; end
      # (a loop's block can be an argument too, as in `each(&:save)`)
      def on_args_add_block(_, block) block ? :block : :value; end
      def on_arg_paren(args) args; end
      def on_method_add_arg(name, args) args == :block && name =~ loops ? :quiet : name; end
      def on_method_add_block(name, _) name =~ loops ? :quiet : name; end

      # What these give is what one of their parts does.
      %w[if_mod unless_mod while_mod until_mod].each do |event|
        define_method("on_#{event}") { |_, value| value }
      end
      %w[rescue_mod begin bodystmt else].each do |event|
        define_method("on_#{event}") { |value, *| value }
      end
      %w[if elsif unless case when in].each do |event|
        define_method("on_#{event}") do |_, *parts|
          parts = parts.compact
          parts.any? && parts.all? { |part| quiet?(part) } ? :quiet : :value
        end
      end
    end
  end
end.new.wait
