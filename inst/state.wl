(* Writes down what a Wolfram Language session has set up, for a vhs chunk to
   start its recording from: start.wl reads it there.

   conch reads this file in the session with only System` on $ContextPath,
   which is where names are looked up first, so that a variable of the
   session's can't stand in for one here. Everything lives in Conch`Private`,
   next to what init.wl defines, and uses its reclaimLine[] and stdout. Then
   conch sends the line

     Conch`Private`save["<dir>", "<tok>"];

   which writes these files, and leaves the session as it was:

     kernel        the path of the session's kernel
     setup.mx      strings: the folder, contexts, packages, and what couldn't
                   be copied
     later.mx      values that may need the definitions: options, settings,
                   the random state and the last result
     context1.mx   the definitions, a file for each of the session's own
     ...           contexts

   and ends with the marker \n<tok>:end:<status>\n, with status 0 if it went
   well. *)

save[dir_String, tok_String] := Module[{status},
  (* give back the line number that this command took, as run[] does *)
  reclaimLine[];
  status = CheckAbort[
    Catch[Catch[Quiet[BlockRandom[saveState[dir]]]; 0, _, 3 &]],
    2];
  WriteString[stdout, "\n", tok, ":end:", ToString[If[IntegerQ[status], status, 3]], "\n"];];

saveState[dir_] := Module[{random = randomState[], typed, loaded, own, files, last},
  writeLine[FileNameJoin[{dir, "kernel"}], First[$CommandLine]];
  typed = symbolsIn[DownValues[In]];
  (* A package that Needs can find again is loaded again, since a package can
     hold more than definitions, such as a library. *)
  loaded = DeleteDuplicates[DeleteCases[Join[Reverse[$ContextPath], First /@ typed], "System`" | "Global`"]];
  loaded = Select[loaded, MemberQ[$Packages, #] && fileQ[#] &];
  (* Any other context that's on the path, or that the code named, is the
     session's own. (The kernel's internal ones have protected symbols. The
     ones that this misses are also in a new kernel, and start.wl checks.) *)
  own = Join[{"Global`"}, $ContextPath, {$Context}, First /@ Select[typed, ! Last[#] &]];
  own = DeleteCases[DeleteDuplicates[own], "System`"];
  own = DeleteDuplicates[rootOf /@ Select[own, rootOf[#] === "Global`" || ! fileQ[#] && ! fileQ[rootOf[#]] &]];
  own = DeleteCases[own, "Conch`"];
  files = MapIndexed[dump[FileNameJoin[{dir, "context" <> ToString[First[#2]] <> ".mx"}], #1] &, own];

  setup = <|
    "directory" -> Directory[],
    "search" -> $Path,
    "packages" -> loaded,
    "contexts" -> files,
    "context" -> $Context,
    "path" -> $ContextPath,
    "problems" -> Join[openThings[own], changedSystem[]]|>;
  last = If[IntegerQ[nextLine] && nextLine > 1, Out[nextLine - 1], Out[0]];
  later = <|
    "settings" -> List @@ (named /@ settings),
    "options" -> changedOptions[],
    "random" -> random,
    "last" -> If[Head[last] === Out, {}, {last}]|>;
  DumpSave[Evaluate[FileNameJoin[{dir, "setup.mx"}]], setup];
  DumpSave[Evaluate[FileNameJoin[{dir, "later.mx"}]], later];
  Clear[setup, later];];

(* (Newer versions still have $RandomState, but setting it does nothing for
   RandomReal and the like.) *)
randomState[] := If[$VersionNumber >= 12.2, $RandomGeneratorState, $RandomState];

writeLine[file_, text_] := Module[{out = OpenWrite[file, CharacterEncoding -> "UTF-8"]},
  WriteString[out, text, "\n"];
  Close[out]];

(* The symbols in some held code, each as its context, its name, and whether
   it's protected. (A symbol that has been removed has no context.) *)
symbolsIn[code_] := Select[
  DeleteDuplicates[Cases[code, s_Symbol :> describe[s], {0, Infinity}, Heads -> True]],
  StringQ[First[#]] &];
SetAttributes[describe, HoldAllComplete];
describe[s_] := {Context[s], SymbolName[Unevaluated[s]], MemberQ[Attributes[s], Protected]};

fileQ[context_] := StringQ[FindFile[context]];
rootOf[context_] := First[StringSplit[context, "`"]] <> "`";

(* DumpSave holds what to save, so With puts the names in. *)
dump[file_, root_] := With[{contexts = Union[{root}, Contexts[root <> "*"]]},
  DumpSave[file, contexts];
  {root, FileNameTake[file]}];

(* The variables that change results, or how they print. ($ModuleNumber keeps
   the copied x$123 of a Module apart from the ones to come.) *)
settings = Hold[$Assumptions, $MaxExtraPrecision, $MinPrecision, $MaxPrecision, $RecursionLimit,
  $IterationLimit, $HistoryLength, $NumberMarks, $TimeZone, $ContextAliases, $ModuleNumber,
  $MessagePrePrint, $PreRead, $Pre, $Post, $PrePrint];
SetAttributes[named, HoldAllComplete];
named[s_] := {SymbolName[Unevaluated[s]], s};

(* The options of the system's functions, for those named next to a
   SetOptions. (Asking about every name in the code would evaluate things like
   Here, which looks up where the computer is.) *)
changedOptions[] := Module[{names},
  names = symbolsIn[Select[DownValues[In], ! FreeQ[#, SetOptions] &]];
  names = Cases[names, {"System`", name_, _} /; StringTake[name, 1] =!= "$" :> name];
  Select[{#, Options[Symbol["System`" <> #]]} & /@ names, MatchQ[Last[#], {__}] &]];

(* Variables that hold what only works in the kernel that opened it. (Those
   are small, so skip the large ones, which take long to search.) *)
openThings[roots_] := Module[{names},
  names = Join @@ (Names[# <> "*"] & /@ Join @@ (Contexts[# <> "*"] & /@ roots));
  names = Select[names, openQ[ToExpression[#, InputForm, OwnValues]] &];
  Function[name, "the variable " <> name <> " holds an open file, link or process, which only works in the document's kernel"] /@ names];

openQ[values_] := ByteCount[values] < 10^6 &&
  ! FreeQ[values, _InputStream | _OutputStream | _LinkObject | _ProcessObject | _SocketObject];

(* Definitions that the code may have added to the system's own symbols. *)
changedSystem[] := Module[{names},
  names = Join @@ (symbolsIn /@ Cases[DownValues[In], u : HoldPattern[Unprotect[___]] :> HoldComplete[u], {0, Infinity}]);
  names = DeleteCases[DeleteDuplicates[Cases[names, {"System`", name_, _} :> name]], "HoldComplete" | "Unprotect" | "List" | "Evaluate"];
  Function[name, "changes to the built-in " <> name <> " aren't copied"] /@ names];
Null
