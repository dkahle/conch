-- The startup file of the M2 that a vhs chunk records: make it a copy of a
-- session, and clear the screen. M2 can't save what it has in memory, so this
-- runs the session's code again, from what m2_replay() (in vhs-macaulay2.R)
-- wrote down. What came out differently goes in a file for conch to warn
-- about.
--
-- Everything here is local, so `clearAll` and `listUserSymbols` don't see it.

prompts := apply({"InputPrompt", "InputContinuationPrompt"}, name ->
    first select(keys ZZ, k ->
	instance(k, List) and #k == 2 and toString k#0 == "Standard" and toString k#1 == name));

replay := (file, problemFile) -> (
    -- the random seed, the seconds to wait, and for each run its file, whether
    -- it ran to its end, and the line to call it by
    (seed, seconds, runs) := value get file;
    -- (`restart` starts M2 over with this file, but then there's no copying)
    removeFile file;
    problems := {};
    problem := s -> problems = append(problems, s);

    -- The code reads as if typed at the prompt, as in the session, so `o3` is
    -- what it is there. The results needn't show.
    mode := topLevelMode;
    width := printWidth;
    shown := apply(prompts, k -> ZZ#k);
    quiet := local quiet;
    Nothing#{quiet, Print} = identity;
    Thing#{quiet, Print} = x -> null;
    for k in prompts do ZZ#{quiet, k#1} = ZZ#k = lineno -> "";

    -- The message of the error that `input` stopped at; null if it didn't.
    -- (An M2 without `except` can't say what went wrong.)
    run := try value "f -> try (input f; null) except err do toString err"
	else f -> try (input f; null) else "";
    -- how a seed of its own makes the same random numbers
    if seed =!= null then setRandomSeed seed;
    deadline := currentTime() + seconds;
    late := false;
    alarm seconds;
    for i from 0 to #runs - 1 do (
	(code, ok, name) := runs#i;
	topLevelMode = quiet;
	message := run code;
	-- number the next run's statements on from this one's, as the session
	-- does (M2 prompts once more at the end of a file)
	if message === null then lineNumber = lineNumber - 1;
	if message =!= null and currentTime() >= deadline then (
	    late = true;
	    problem concatenate("the session's code took more than ", toString seconds,
		" seconds to run again, so what it does from this line on is missing: ", name);
	    break);
	if ok and message =!= null then problem concatenate(
	    "running the session's code again stopped at an error that wasn't there before",
	    if message == "" then "" else concatenate(", \"", message, "\","), " in the code that starts: ", name);
	if not ok and message === null then problem concatenate(
	    "running the session's code again didn't stop at the error that was there before, ",
	    "in the code that starts: ", name);
	);
    if not late then alarm 0;

    topLevelMode = mode;
    printWidth = width;
    scan(#prompts, i -> ZZ#(prompts#i) = shown#i);
    if #problems > 0 then (
	f := openOutAppend problemFile;
	scan(problems, s -> f << s << endl);
	close f);
    );

file := getenv "CONCH_STATE";
copying := file != "" and fileExists file;
if copying then replay(file, getenv "CONCH_PROBLEMS");

if match("^[0-9]+$", getenv "CONCH_WIDTH") then printWidth = value getenv "CONCH_WIDTH";

-- A prompt like those of VHS's shells. (\001 and \002 tell readline that
-- what's between them takes no room.) M2 starts each one on a new line, which
-- a clear screen doesn't need.
color := getenv "CONCH_PROMPT";
fresh := copying;
prompt := ZZ#(prompts#0);
ZZ#(prompts#0) = lineno -> (
    p := prompt lineno;
    space := if match("^\n", p) then "\n" else "";
    p = substring(#space, p);
    if fresh then space = "";
    fresh = false;
    if color == "" then concatenate(space, p)
    else concatenate(space, "\001", color, "\002", p, "\001\033[0m\002"));

if copying then stdio << "\033[H\033[2J\033[3J" << flush;
