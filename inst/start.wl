(* The startup code of the kernel that a vhs chunk records: make it a copy of
   the document's session, from the files that state.wl wrote to the folder
   CONCH_STATE, and clear the screen, which has the kernel's banner on it.
   What couldn't be copied goes in the file `problems`, for conch to warn
   about. Without those files it's a new session.

   Names are looked up on $ContextPath first, and the session's variables will
   be there, so everything is defined before start[] reads the first of
   them. *)

Begin["Conch`Private`"];

start[] := Module[{dir = Environment["CONCH_STATE"], width = Environment["CONCH_WIDTH"]},
  safely[SetEnvironment[{"CONCH_STATE" -> None, "CONCH_WIDTH" -> None, "CONCH_PROMPT" -> None}]];
  (* as in the document's session *)
  $CharacterEncoding = "UTF-8";
  $problems = {};
  If[StringQ[dir] && FileExistsQ[FileNameJoin[{dir, "setup.mx"}]],
    If[safely[restore[dir]] =!= True, problem["couldn't copy all of the session"]]];
  (* the kernel takes a terminal to have 80 columns *)
  If[StringQ[width] && StringMatchQ[width, DigitCharacter ..],
    safely[Scan[SetOptions[#, PageWidth -> Max[20, FromDigits[width] - 1]] &, $Output]]];
  If[$problems =!= {}, writeProblems[FileNameJoin[{dir, "problems"}]]];
  (* home, clear the screen, and forget what scrolled off it *)
  WriteString[First[Streams["stdout"]], StringJoin[(FromCharacterCode[27] <> #) & /@ {"[H", "[2J", "[3J"}]];];

(* Whatever the session brings along, go on to clear the screen: the recording
   waits for it. True if nothing went wrong, not even a message. *)
SetAttributes[safely, HoldAllComplete];
safely[code_] := Quiet[Check[CheckAbort[Catch[Catch[code; True, _, $Failed &]], $Failed], $Failed]];

problem[text_] := AppendTo[$problems, text];

writeProblems[file_] := Module[{out = OpenWrite[file, CharacterEncoding -> "UTF-8"]},
  WriteString[out, #, "\n"] & /@ $problems;
  Close[out]];

restore[dir_] := Module[{new = Contexts[]},
  Get[FileNameJoin[{dir, "setup.mx"}]];
  $problems = setup["problems"];
  If[safely[SetDirectory[setup["directory"]]] =!= True, problem["couldn't go to the folder " <> setup["directory"]]];
  $Path = setup["search"];
  Scan[loadPackage, setup["packages"]];
  (* (a context that a new kernel has too is the system's) *)
  Scan[
    If[First[#] === "Global`" || ! MemberQ[new, First[#]], loadContext[First[#], FileNameJoin[{dir, Last[#]}]]] &,
    setup["contexts"]];
  $ContextPath = setup["path"];
  $Context = setup["context"];

  If[safely[Get[FileNameJoin[{dir, "later.mx"}]]] =!= True || ! AssociationQ[later],
    problem["couldn't copy the session's options and settings"]; Return[Null, Module]];
  Scan[setOptions @@ # &, later["options"]];
  Scan[setSetting @@ # &, later["settings"]];
  (* % is Out[$Line - 1], and the first line of the recording is line 1 *)
  If[later["last"] =!= {},
    Unprotect[Out]; Out[0] = First[later["last"]]; Protect[Out]];
  If[safely[setRandom[later["random"]]] =!= True, problem["couldn't copy the random state"]];];

(* Some generators can't go on in another kernel: then this sets the method,
   but not the state. *)
setRandom[state_] := Which[
  Head[state] =!= RandomGeneratorState, $RandomState = state,
  state["CrossSessionPersistent"] =!= False, SeedRandom[state],
  True,
    Quiet[SeedRandom[state]];
    problem["the random state, which only the document's kernel can go on from (" <> ToString[state["Method"]] <> ")"]];

loadPackage[package_] := (
  safely[Needs[package]];
  If[! MemberQ[$Packages, package], problem["couldn't load the package " <> package]]);

loadContext[context_, file_] := Module[{res = $Failed},
  If[safely[If[FileExistsQ[file], res = Get[file]]] =!= True || res === $Failed, problem["couldn't copy the definitions in " <> context]]];

setOptions[name_, options_] := With[{s = Symbol["System`" <> name]},
  With[{changed = Complement[options, Options[s]]},
    If[changed =!= {} && safely[SetOptions[s, Sequence @@ changed]] =!= True,
      problem["couldn't copy the options of " <> name]]]];

(* ($ContextAliases isn't in every version) *)
setSetting[name_, value_] := If[Names["System`" <> name] =!= {},
  Replace[ToExpression["System`" <> name, InputForm, HoldComplete],
    HoldComplete[s_] :> If[s =!= value,
      If[safely[s = value] =!= True, problem["couldn't copy the setting " <> name]]]]];

End[];
Conch`Private`start[];
Quiet[Remove["Conch`Private`*"]];
