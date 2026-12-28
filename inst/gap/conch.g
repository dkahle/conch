# conch's driver for GAP: R/driver.R says how the two talk. It's one function call, so that it
# leaves no variables behind. GAP itself reads the code, one statement at a time, as if it came
# from the prompt, so nothing of conch's shows in a traceback. The lines that conch sends come
# on file descriptor 3, and stdin is empty, so code that reads stdin gets its end (see
# gap_command() in R/gap.R).
(function()
  local say, assign, words, split, text_at, parse, place, check, run, serve, input, line, going,
    width;

  if not CompareVersionNumbers(GAPInfo.Version, "4.12") then
    Print("conch needs GAP 4.12 or later; this is GAP ", GAPInfo.Version, "\n");
    return;
  fi;

  # This writes to the file descriptor, whatever the code did with GAP's streams (or, with the
  # IO package, with stdout itself). The \c has GAP write out its own output first.
  say := function(text)
    Print("\c");
    if WRITE_STRING_FILE_NC(1, text) = fail then WRITE_STRING_FILE_NC(3, text); fi;
  end;

  assign := function(name, value)
    MakeReadWriteGlobal(name);
    ASS_GVAR(name, value);
    MakeReadOnlyGlobal(name);
  end;

  # The code's statements. Ones that share a line are one unit, which starts on the line after
  # the last unit, so a comment goes with the code below it.
  words := "0123456789@ABCDEFGHIJKLMNOPQRSTUVWXYZ\\_abcdefghijklmnopqrstuvwxyz";
  split := function(code)
    local units, newlines, row_of, position, add, n, i, next, from, to, first, depth, done,
      ended, word;
    units := [];
    newlines := Positions(code, '\n');
    row_of := i -> PositionSorted(newlines, i);
    n := Length(code);
    position := function(what, after)
      after := PositionSublist(code, what, after);
      if after = fail then return n + 1; fi;
      return after;
    end;
    from := 0;    # where the statement starts, or 0 between statements
    done := 0;    # the last row of the last unit
    add := function()
      if IsEmpty(units) or row_of(from) > done then
        Add(units, rec(row := done + 1, statements := []));
      fi;
      Add(units[Length(units)].statements,
        rec(text := code{[from .. to]}, row := row_of(from),
          quits := ended and first in ["quit", "QUIT"]));
      done := row_of(to);
      from := 0;
    end;

    i := 1;
    while i <= n do
      next := i + 1;
      if code[i] = '#' then
        next := position("\n", i);
      elif not code[i] in " \t\r\n" then
        if from = 0 then
          from := i;
          first := "";
          depth := 0;
          ended := false;
        fi;
        if code[i] = '?' and from = i then
          # (a request for help is the rest of its line)
          next := position("\n", i);
          ended := true;
        elif code[i] = ';' and depth = 0 then
          if next <= n and code[next] = ';' then next := next + 1; fi;
          ended := true;
        elif code[i] = '"' and position("\"\"\"", i - 1) = i then
          next := position("\"\"\"", i + 2) + 3;
        elif code[i] = '"' then
          while next <= n and not code[next] in "\"\n" do
            if code[next] = '\\' then next := next + 1; fi;
            next := next + 1;
          od;
          next := next + 1;
        elif code[i] = '\'' then
          if next <= n and code[next] = '\\' then next := next + 1; fi;
          next := position("'", next) + 1;
        elif code[i] in words then
          next := i;
          while next <= n and code[next] in words do
            if code[next] = '\\' then next := next + 1; fi;
            next := next + 1;
          od;
          word := code{[i .. Minimum(next - 1, n)]};
          if i = from then first := word; fi;
          if word in ["function", "if", "do", "repeat"] then
            depth := depth + 1;
          elif word in ["end", "fi", "od", "until"] then
            depth := Maximum(depth - 1, 0);
          fi;
        fi;
        to := Minimum(next - 1, n);
        if ended then add(); fi;
      fi;
      i := next;
    od;
    if from > 0 then add(); fi;
    # (what's left is comments and empty lines)
    if IsEmpty(units) or done < Length(newlines) then
      Add(units, rec(row := done + 1, statements := []));
    fi;
    return units;
  end;

  # Code as GAP reads it, with its lines numbered from `row`.
  text_at := {text, row} -> InputTextString(
    Concatenation(ListWithIdenticalEntries(row - 1, '\n'), text, "\n"));

  # What GAP says about the syntax of some code, without running it: "" if it's fine.
  parse := function(text, row)
    local said, to, usual, fine;
    said := "";
    to := OutputTextString(said, true);
    SetPrintFormattingStatus(to, false);
    GAPInfo.WarnOnUnboundGlobals := false;
    usual := ERROR_OUTPUT;
    assign("ERROR_OUTPUT", to);
    fine := ReadAsFunction(text_at(text, row)) <> fail;
    assign("ERROR_OUTPUT", usual);
    Unbind(GAPInfo.WarnOnUnboundGlobals);
    CloseStream(to);
    if fine then return ""; fi;
    # (it shows the end of the input as this byte)
    return ReplacedString(said, "\377\n", "");
  end;

  # Where the error in such a message is: the line, and the place in it.
  place := function(said)
    local lines;
    lines := SplitString(said, "\n");
    Append(lines, ["", ""]);
    return [Int(lines[1]{[PositionSublist(lines[1], "stream:") + 7 .. Length(lines[1])]}),
      Position(Concatenation(lines[3], "^"), '^')];
  end;

  # GAP parses the statement as part of a function, where a plain expression isn't one, so try
  # it as a value to return, too. If both fail, the one that got further is what was meant.
  # (The `;` keeps `local` from being fine. Both add a line, which comes off the line numbers.)
  check := function(statement)
    local said, other, last, at, n;
    if statement.quits or statement.text[1] = '?' then return ""; fi;
    said := parse(Concatenation(";\n", statement.text), statement.row);
    if said = "" then return ""; fi;
    other := parse(Concatenation("return\n", statement.text), statement.row);
    if other = "" then return ""; fi;
    if place(other) > place(said)
        # (but not "'break' statement not enclosed in a loop" and the like)
        or place(other) = place(said) and not StartsWith(said, "Syntax error: '") then
      said := other;
    fi;
    # (what's missing at the end is missing from the last line)
    last := statement.row + Number(statement.text, x -> x = '\n');
    at := PositionSublist(said, " in stream:");
    while at <> fail do
      n := Position(said, '\n', at);
      said := Concatenation(said{[1 .. at + 10]},
        String(Minimum(Int(said{[at + 11 .. n - 1]}) - 1, last)), said{[n .. Length(said)]});
      at := PositionSublist(said, " in stream:", at);
    od;
    return said;
  end;

  # Run a statement: true if it worked. A value shows as at GAP's prompt.
  run := function(text, row)
    local start, memory, result;
    # (in a break loop, the end of stdin would end the session)
    BreakOnError := false;
    start := Runtime();
    memory := TotalMemoryAllocated();
    result := READ_ALL_COMMANDS(text_at(text, row), false, false, ReturnTrue);
    # (so that what a program prints comes after it)
    Print("\c");
    if not ForAll(result, x -> x[1]) then return false; fi;
    UPDATE_STAT("time", Runtime() - start);
    UPDATE_STAT("memory_allocated", TotalMemoryAllocated() - memory);
    if IsEmpty(result) or not IsBound(result[1][2]) then return true; fi;
    UPDATE_STAT("last3", last2);
    UPDATE_STAT("last2", last);
    UPDATE_STAT("last", result[1][2]);
    if result[1][3] then return true; fi;
    # (not from here, or an error in it would name this function)
    result := READ_ALL_COMMANDS(text_at("ViewObj(last);", row), false, false, ReturnTrue);
    if result[1][1] then Print("\n"); fi;
    return result[1][1];
  end;

  # One run of a chunk. False if the session is to end.
  serve := function(tok, file, columns)
    local mark, units, i, statement, said, errors;
    mark := function(what, status)
      say(Concatenation("\n", tok, ":", what, ":", status, "\n"));
    end;
    # (unless the code has set its own width)
    if SizeScreen()[1] = width then
      width := SizeScreen([columns])[1];
    fi;
    file := InputTextFile(file);
    units := split(ReadAll(file));
    CloseStream(file);
    mark("starts", JoinStringsWithSeparator(List(units, x -> x.row), ","));

    for i in [1 .. Length(units)] do
      for statement in units[i].statements do
        said := check(statement);
        if said <> "" then
          # (so that it shows below that statement)
          for i in [1 .. i - 1] do mark(String(i), "0"); od;
          say(said);
          mark("end", "2");
          return true;
        fi;
      od;
    od;

    for i in [1 .. Length(units)] do
      for statement in units[i].statements do
        if statement.quits then return false; fi;
        errors := ErrorCount();
        if not run(statement.text, statement.row) then
          # (nothing said why, so it was QuitGap())
          if ErrorCount() = errors then return false; fi;
          if not IsEmpty(OptionsStack) then ResetOptionsStack(); fi;
          mark(String(i), "1");
          mark("end", "1");
          return true;
        fi;
      od;
      mark(String(i), "0");
    od;
    mark("end", "0");
    return true;
  end;

  # GAP was started with -r, which skips the user's gaprc and gap.ini, but also their packages.
  if IsDirectoryPath(Concatenation(GAPInfo.UserGapRoot, "/pkg")) then
    # (GAP 4.12 wants the slash)
    ExtendRootDirectories([Concatenation(GAPInfo.UserGapRoot, "/")]);
  fi;
  # The lines after an error that say where it was, as at the prompt.
  AlwaysPrintTracebackOnError := true;
  # (it goes by LANG, which an R started from the Dock doesn't have)
  GAPInfo.TermEncoding := "UTF-8";
  # A pager would wait for keys.
  SetUserPreference("Pager", "builtin");
  assign("PAGER_BUILTIN", function(text)
    if IsRecord(text) then text := text.lines; fi;
    if not IsString(text) then text := JoinStringsWithSeparator(text, "\n"); fi;
    say(Concatenation(Chomp(text), "\n"));
  end);

  width := SizeScreen()[1];
  input := InputTextFile("/dev/fd/3");
  # What GAP printed until here isn't the code's; run_gap() takes it out.
  say("\n\001ready\n");
  repeat
    line := ReadLine(input);
    if line = fail then return; fi;
    line := SplitString(line, "\t", "\n");
    going := [true, true];
    if Length(line) = 3 then
      going := CALL_WITH_CATCH(serve, [line[1], line[2], Int(line[3])]);
      if not going[1] then say(Concatenation("\n", line[1], ":end:4\n")); fi;
    fi;
  until going[1] and not going[2];
end)();
