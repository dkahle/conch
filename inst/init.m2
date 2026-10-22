-- conch's side of a Macaulay2 session.
--
-- conch starts M2 as `M2 -q --no-readline --silent --no-debug`, loads this
-- file, and then sends two lines per run:
--
--   (conch'start("<tok>", "<form>", <width>); input "<file>"; conch'done());
--   (try conch'end "<tok>" else <print the end marker with status 4>);
--
-- `input` reads the file as if it were typed at the prompt: M2's own parser
-- finds each statement, and each result prints as M2 prints it, `o5 = ...`
-- and `o5 : Type`, numbered on from the last run. The prompts mark what M2
-- reads, so conch can take its echo of the code out:
--
--   \n<tok>:at:<row>\n   the input prompt, before the statement at <row>
--   <tok>:c:             the continuation prompt, before each other line
--
-- An error stops `input`, and the rest of that statement with it, so the
-- end marker comes from a line of its own. (At the prompt, statements that
-- `;` separates run one by one, unless they're in parentheses.) It's
-- \n<tok>:end:<status>\n: 0, or 1 after an error, 3 when the code ran `exit`
-- or `restart`, and 4 if this file didn't load. With form "tex", results
-- come out as \n<tok>:tex:<one line>\n. (`input` is called from conch's
-- line, not from a function here, so that an error's backtrace names only
-- the code and stdio.)
--
-- conch's functions live in a dictionary of their own, so `clearAll` and
-- `listUserSymbols` don't see them.

conch := new Dictionary;
dictionaryPath = append(dictionaryPath, conch);

state := new MutableHashTable from {"next" => 1, "ok" => true, "tok" => ""};

-- Is M2 reading conch's file for this run (not stdio, or a file the code
-- itself reads with `input`)?
inRun := () -> state#"tok" =!= "" and match(state#"tok", currentFileName);

-- How results print. "standard" is M2's own way, its top level mode
-- Standard. The other forms show only the value, in 2D ("net"), on one line
-- ("string") or as TeX ("tex"). They print in a mode of conch's own, which
-- has no methods for the `o5 : Type` lines, where Standard has them for
-- many classes. Each result starts with a blank line, as M2's do.
values := getGlobalSymbol(conch, "conch'values");
Nothing#{values, Print} = identity;

valueNet := x -> (
    z := net x;
    w := lookup(global Wrap, class x);
    if w =!= null then z = w z;
    z);

-- (toString shows a big object such as a resolution as Complex{...5...})
valueString := x -> (
    s := toString x;
    if match("\\{\\.\\.\\.[0-9]+\\.\\.\\.\\}", s) then valueNet x else s);

valueTeX := x -> (
    t := try texMath x else null;
    if instance(t, String) then (
	stdio << endl << "\n" << state#"tok" << ":tex:" << replace("\n", " ", t) << "\n")
    else stdio << endl << valueNet x << endl);

setForm := form -> (
    topLevelMode = if form == "standard" then Standard else values;
    Thing#{values, Print} = (
	if form == "net" then x -> (stdio << endl << valueNet x << endl;)
	else if form == "string" then x -> (stdio << endl << valueString x << endl;)
	else x -> (valueTeX x;));
    );

-- The prompts. The interpreter's are keyed by a `Standard` of its own, not
-- the one in Core, so find those by name; conch's mode gets the same ones.
-- Prompts on stdio, where conch's own lines come in, are empty. Inside
-- `input` M2 numbers lines oo5, as a level deeper than the prompt; the
-- run's file reads as the top level.
inputPrompt := old -> lineno -> (
    if inRun() then (
	interpreterDepth = 1;
	concatenate("\n", state#"tok", ":at:", toString currentRowNumber(), "\n"))
    else if currentFileName == "stdio" then ""
    else old lineno);
continuationPrompt := old -> lineno -> (
    if inRun() then concatenate(state#"tok", ":c:")
    else if currentFileName == "stdio" then ""
    else old lineno);
scan({("InputPrompt", inputPrompt), ("InputContinuationPrompt", continuationPrompt)}, (name, prompt) -> (
	keys' := select(keys ZZ, k ->
	    instance(k, List) and #k == 2 and toString k#0 == "Standard" and toString k#1 == name);
	scan(keys', k -> ZZ#{values, k#1} = ZZ#k = prompt ZZ#k)));

getGlobalSymbol(conch, "conch'start") <- (tok, form, width) -> (
    state#"ok" = false;
    state#"tok" = tok;
    printWidth = width;
    setForm form;
    -- number the code's statements on from the last run, not counting
    -- conch's own lines
    lineNumber = state#"next" - 1;
    );

getGlobalSymbol(conch, "conch'done") <- () -> (
    state#"next" = lineNumber;
    state#"ok" = true;
    );

-- `exit` and `restart` run M2's end functions first. Say the session is
-- ending, with status 3, so conch doesn't wait for an end marker that won't
-- come. (`restart` starts M2 over in the same process, without this file.)
addEndFunction(() -> if state#"tok" =!= "" then (
	stdio << "\n" << state#"tok" << ":end:3\n" << flush));

getGlobalSymbol(conch, "conch'end") <- tok -> (
    -- (after an error, the statement that failed keeps its number, as at the
    -- prompt)
    if not state#"ok" then state#"next" = lineNumber;
    setForm "standard";
    state#"tok" = "";
    stdio << "\n" << tok << ":end:" << (if state#"ok" then 0 else 1) << "\n" << flush;
    );
