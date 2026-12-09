(* conch's side of a Wolfram Language session.

   conch starts the kernel as `WolframKernel -noinit -noprompt`, loads this
   file with Get, and then sends one line per run:

     Conch`Private`run["<file>", "<tok>", <|options|>];

   run[] reads the code from the file, splits it into top-level expressions by
   the text kernel's own rule (an expression ends at the first line where the
   code so far is complete), and evaluates them one at a time, printing each
   result. It writes conch's records and markers straight to stdout, so code
   that reassigns $Output can't swallow them and hang the render:

     \n<tok>:starts:1,4,9\n   first: the line where each expression starts
     \n<tok>:fig:<file>\n     a result exported as a figure
     \n<tok>:tex:<tex>\n      a result as TeX, with form "tex"
     \n<tok>:<k>:0\n          after expression k
     \n<tok>:end:<status>\n   last, always

   Status 1 is a syntax error and 2 an abort. Either one stops the run, and
   the expression it happened in gets no marker of its own.

   Everything here lives in Conch`Private`, which never goes on $ContextPath,
   so none of it can shadow the session's own symbols. *)

Begin["Conch`Private`"];

$CharacterEncoding = "UTF-8";
stdout = First[Streams["stdout"]];
(* the $Line after the last run, before the main loop spent one on conch's
   own command line *)
nextLine = None;

run[file_String, tok_String, opts_Association] := Module[{status},
  status = CheckAbort[runCode[file, tok, opts], 2];
  WriteString[stdout, "\n", tok, ":end:", ToString[If[IntegerQ[status], status, 3]], "\n"];];

runCode[file_, tok_, opts_] := Module[{lines, starts, ends, k = 0, status = 0},
  lines = readLines[file];
  starts = splitStarts[lines];
  ends = If[starts === {}, {}, Append[Rest[starts] - 1, Length[lines]]];
  WriteString[stdout, "\n", tok, ":starts:", StringRiffle[ToString /@ starts, ","], "\n"];
  reclaimLine[];
  Block[{$tok = tok, $opts = opts, $form = Lookup[opts, "form", "input"],
      $width = Lookup[opts, "width", 80], $figures = 0},
    withPrint[
      While[status === 0 && k < Length[starts],
        k++;
        status = evaluateText[StringRiffle[lines[[starts[[k]] ;; ends[[k]]]], "\n"]];
        If[status === 0, WriteString[stdout, "\n", tok, ":", ToString[k], ":0\n"]]]]];
  nextLine = $Line;
  status];

(* The file's lines, read as UTF-8 (ReadList would use the system's
   encoding). *)
readLines[file_] := Module[{bytes = ReadByteArray[file], lines},
  If[!ByteArrayQ[bytes], Return[{}, Module]];
  lines = StringSplit[StringDelete[ByteArrayToString[bytes, "UTF-8"], "\r"], "\n", All];
  If[lines =!= {} && Last[lines] === "", Most[lines], lines]];

(* Where each top-level expression starts. An expression ends at the first
   line where the code so far is complete, or has a syntax error; an
   unterminated string or comment has SyntaxLength equal to its length, so it
   counts as incomplete. Blank and comment-only lines come out as
   expressions of their own, which print nothing.

   Checking the syntax creates the symbols the code names, and a symbol made
   in Global` now would capture the name from a Begin["Foo`"] in the code
   later. So check in a scratch context, and throw its symbols away. *)
splitStarts[lines_List] := Module[{starts},
  starts = Block[{$Context = "Conch`Scratch`", $ContextPath = {"System`"}}, splitAt[lines]];
  Quiet[Remove["Conch`Scratch`*"]];
  starts];

splitAt[lines_List] := Module[{acc = "", start = 1, starts = {}},
  Do[
    If[acc === "", start = i];
    acc = acc <> lines[[i]] <> "\n";
    If[SyntaxQ[acc] || SyntaxLength[acc] < StringLength[acc],
      AppendTo[starts, start]; acc = ""],
    {i, Length[lines]}];
  If[acc =!= "", AppendTo[starts, start]];
  starts];

(* The main loop gives each input line its own $Line, conch's command line
   included, and stores Out[$Line] when the line is done. Number the
   expressions straight on from the last run instead, so % and Out[n] refer
   to the code's own results. *)
reclaimLine[] := If[IntegerQ[nextLine],
  Unprotect[In, Out];
  Quiet[In[$Line] =.; Out[nextLine] =.];
  Protect[In, Out];
  $Line = nextLine];

(* Parse an expression only once the previous one has run, as Get does, so
   that Begin["Foo`"] decides where the next expression's symbols live. A
   syntax error (or code that ends unfinished) gives $Failed, after
   ToExpression's own message. *)
evaluateText[text_String] := Module[{held = ToExpression[text, InputForm, HoldComplete], status = 0},
  Which[
    held === $Failed, 1,
    held === HoldComplete[Null], 0,
    True,
      Scan[If[status === 0, status = evaluateOne[#]] &, List @@ (HoldComplete /@ held)];
      status]];

evaluateOne[held_HoldComplete] := Module[
  {line = $Line, expr = held, quiet = False, value = Null, outcome},
  (* A trailing ; prints nothing, but % still gets the value before it, as
     in the main loop. *)
  expr = Replace[held, HoldComplete[CompoundExpression[a___, b_, Null]] :>
    (quiet = True; HoldComplete[CompoundExpression[a, b]])];
  Unprotect[In];
  With[{n = line}, Replace[held, HoldComplete[x_] :> SetDelayed[In[n], x]]];
  Protect[In];
  If[ValueQ[$Pre], expr = Replace[expr, HoldComplete[x_] :> HoldComplete[$Pre[x]]]];
  (* The one-pass Do stops a top-level Return, Break or Continue from leaving
     conch's loop; the Catches stop a Throw. *)
  outcome = CheckAbort[
    Catch[Catch[Do[value = ReleaseHold[expr], 1]; $normal, _,
      Function[{v, t}, $thrown[HoldComplete[Throw[v, t]]]]]],
    $aborted];
  Which[
    outcome === $aborted, value = $Aborted; quiet = False,
    outcome =!= $normal,
      value = Replace[
        If[MatchQ[outcome, $thrown[_]], First[outcome], With[{v = outcome}, HoldComplete[Throw[v]]]],
        HoldComplete[x_] :> Hold[x]];
      Message[Throw::nocatch, HoldForm @@ value]];
  If[ValueQ[$Post], value = $Post[value]];
  Unprotect[Out];
  (* Out[n] gets what's inside a form wrapper (m // MatrixForm stores m), as
     in a notebook. *)
  Out[line] = If[formQ[value] && Length[value] > 0, First[value], value];
  Protect[Out];
  $Line = line + 1;
  If[!quiet && value =!= Null, emit[If[ValueQ[$PrePrint], $PrePrint[value], value]]];
  If[outcome === $aborted, 2, 0]];

graphicsPattern = _Graphics | _Graphics3D | _GeoGraphics | _Image | _Image3D | _Legended | _Graph |
  _Manipulate | _Animate;
graphicsQ[v_] := MatchQ[v, graphicsPattern];

(* How graphics read as text, as OutputForm writes them: -Graphics-, -Image-,
   ... A legend doesn't change that. *)
graphicText[v_Legended] := graphicText[First[v]];
graphicText[v_] := "-" <> ToString[Head[v]] <> "-";

formQ[v_] := MemberQ[$OutputForms, Head[v]];

(* A result that says how to show it prints the way OutputForm shows it,
   whatever the run's form: one in a form wrapper (MatrixForm, TableForm,
   Short, InputForm, ...) or a layout (Grid, Column, Row). So do graphics,
   as -Graphics-: their InputForm is pages of coordinates. *)
shownQ[v_] := graphicsQ[v] || formQ[v] || MatchQ[v, _Grid | _Column | _Row];

textOf[v_] := Which[
  graphicsQ[v], graphicText[v],
  $form === "output" || shownQ[v], ToString[v, OutputForm, PageWidth -> $width],
  True, inputText[v]];

(* Objects that a notebook shows as a summary box. Their InputForm is all of
   their data (an InterpolatingFunction from NDSolve runs to pages), so in
   InputForm they print as a summary instead: the way OutputForm shows them,
   InterpolatingFunction[{{0., 1.}}, <>], when that fits on one line and has
   OutputForm's <>, <n> or <<...>> in it, or else Head[<>] if the InputForm
   wouldn't fit on one line. A fitted model shows its fitted function, and a
   Dataset its data. An expression with one of these heads that isn't really
   such an object (TimeSeries[x], unevaluated) has an ordinary OutputForm,
   and is usually short, so it prints as it is. Graphics inside a result
   print as -Graphics- and the like. *)
summaryHeads = {InterpolatingFunction, SparseArray, StructuredArray, SymmetrizedArray,
  CompiledFunction, LibraryFunction, Dataset, FittedModel, NearestFunction,
  ClassifierFunction, PredictorFunction, TimeSeries, TemporalData, EventSeries,
  BSplineFunction, BezierFunction, DataDistribution, ParametricFunction,
  NumericArray, ByteArray, Audio, Video, MeshRegion, BoundaryMeshRegion,
  Graphics, Graphics3D, Image, Image3D, Legended, Graph, Manipulate, Animate};
summaryPattern = Alternatives @@ (Blank /@ summaryHeads);

summaryText[x_?graphicsQ] := graphicText[x];
summaryText[x : (_FittedModel | _Dataset)] := With[{n = Normal[x]},
  If[Head[n] =!= Head[x], ToString[Head[x]] <> "[" <> inputText[n] <> "]", summaryOf[x]]];
summaryText[x_] := summaryOf[x];

summaryOf[x_] := Module[{full = ToString[x, InputForm], t},
  t = ToString[x, OutputForm, PageWidth -> Infinity];
  Which[
    StringFreeQ[t, "\n"] && StringLength[t] < StringLength[full] &&
      StringContainsQ[t, RegularExpression["<>|<\\d+>|<<[^<>]*>>"]], t,
    StringLength[full] > $width, ToString[Head[x]] <> "[<>]",
    True, None]];

(* InputForm, with each summary object swapped for a string that marks its
   place, and the quoted string then swapped for the summary. The swap
   uses rules with the strings already made, since a replacement inside an
   Association isn't evaluated. *)
inputText[v_] := Module[{objects, texts, marks},
  (* A Dataset overloads FreeQ, ReplaceAll and the like to act on its data,
     so a result that is one of these objects is handled first, by its
     head. *)
  If[MemberQ[summaryHeads, Head[v]],
    With[{t = Quiet[summaryText[v]]}, If[StringQ[t], Return[t, Module]]]];
  If[FreeQ[v, summaryPattern], Return[ToString[v, InputForm, PageWidth -> $width], Module]];
  objects = DeleteDuplicates[Cases[v, summaryPattern, {0, Infinity}]];
  texts = Quiet[summaryText /@ objects];
  objects = Pick[objects, StringQ /@ texts];
  texts = Select[texts, StringQ];
  marks = Table["conch:" <> ToString[$tok] <> ":" <> ToString[i], {i, Length[objects]}];
  StringReplace[
    ToString[v /. MapThread[Verbatim[#1] -> #2 &, {objects, marks}], InputForm, PageWidth -> $width],
    MapThread["\"" <> #1 <> "\"" -> #2 &, {marks, texts}]]];

(* With a figure directory (in a knitr chunk), a graphic becomes a figure, a
   list of graphics one figure each, and any other result that holds graphics
   (a Grid of plots, a Manipulate) one figure of the whole thing. *)
emit[v_] := Which[
  StringQ[$opts["figures"]] && figureListQ[v], Scan[exportFigure, v],
  StringQ[$opts["figures"]] && (graphicsQ[v] || holdsGraphicsQ[v]), exportFigure[v],
  $form === "tex" && !shownQ[v] && !holdsGraphicsQ[v],
    WriteString[stdout, "\n", $tok, ":tex:", StringReplace[ToString[TeXForm[v]], "\n" -> " "], "\n"],
  True, WriteString[stdout, textOf[v], "\n"]];

figureListQ[v_] := ListQ[v] && 0 < Length[v] <= 20 && AllTrue[v, graphicsQ];
holdsGraphicsQ[v_] := !FreeQ[v, graphicsPattern];

(* Graphics go to a file in the run's figure directory, laid out fig.width
   inches wide and rendered at dpi. The front end exports PDF at
   magnification 0.72 (ImageSize -> 360 makes a 260 pt page), so vector
   formats ask for magnification 1. If the export fails (no front end), the
   result prints as text instead, after Export's message. *)
exportFigure[v_] := Module[{ext = Lookup[$opts, "dev", "png"],
    size = Round[72 Lookup[$opts, "fig.width", 7]], dpi = Lookup[$opts, "dpi", 72], file, shown, res},
  lightMode[];
  file = FileNameJoin[{$opts["figures"], "figure-" <> ToString[++$figures] <> "." <> ext}];
  shown = If[ImageQ[v], v, sized[v, size]];
  res = Which[
    ImageQ[v], Export[file, v],
    MemberQ[{"png", "jpeg"}, ext], Export[file, Rasterize[shown, ImageResolution -> dpi]],
    Head[shown] === Style, Export[file, shown],
    True, Export[file, Style[shown, Magnification -> 1]]];
  If[StringQ[res] && FileExistsQ[res],
    WriteString[stdout, "\n", $tok, ":fig:", res, "\n"],
    WriteString[stdout, textOf[v], "\n"]]];

(* A Mathematica with dark mode draws what a notebook would show, such as a
   Grid of plots, in dark colors when the computer is in dark mode (a lone
   graphic stays light). Figures are light, as R draws them, so the front end
   the kernel uses, which is conch's own, goes to light mode before each one:
   each, since a front end that restarts starts dark again. *)
lightMode[] := If[Names["System`LightDark"] =!= {},
  Quiet[UsingFrontEnd[SetOptions[$FrontEndSession, Symbol["System`LightDark"] -> "Light"]]]];

(* A graphic laid out `size` points wide. The size goes on the graphic, since
   Export's ImageSize doesn't reach one inside Style. Anything Show can't
   size (a Grid of plots, a Manipulate) is magnified to that width instead,
   from its width as drawn. *)
sized[v_, size_] := Module[{s, image},
  s = If[MatchQ[v, _Graphics | _Graphics3D | _Legended | _Graph], Quiet[Show[v, ImageSize -> size]], None];
  If[MatchQ[s, _Graphics | _Graphics3D | _Legended | _Graph], Return[s, Module]];
  image = Quiet[Rasterize[v, ImageResolution -> 72]];
  Style[v, Magnification -> If[ImageQ[image], N[size / First[ImageDimensions[image]]], 1]]];

(* While conch runs code, Print shows strings as they are and everything
   else as a result would print (or as one 2D block, with form "output"), and
   message arguments print in InputForm on one line unless the form is
   "output" or the code has set $MessagePrePrint itself. *)
SetAttributes[withPrint, HoldAll];
withPrint[body_] := Internal`InheritedBlock[{Print},
  Unprotect[Print];
  Print[args___] := (Scan[WriteString[#, printText[{args}], "\n"] &, $Output];);
  Protect[Print];
  Block[{$MessagePrePrint = If[$form =!= "output" && $MessagePrePrint === Automatic,
      messageArg, $MessagePrePrint]},
    body]];

(* A 2D argument, such as a MatrixForm, needs the others laid out around it,
   so then the whole line goes through OutputForm, with the rest of the
   arguments in InputForm. *)
printText[args_List] := Which[
  $form === "output",
    ToString[SequenceForm @@ args, OutputForm, PageWidth -> $width],
  AnyTrue[args, shownQ[#] && !graphicsQ[#] &],
    ToString[SequenceForm @@ Replace[args, x : Except[_String | _?shownQ] :> textOf[x], {1}],
      OutputForm, PageWidth -> $width],
  True,
    StringJoin[If[StringQ[#], #, textOf[#]] & /@ args]];

SetAttributes[heldText, HoldAll];
heldText[s_String] := s;
(* (not inputText: a summary would evaluate the held code, which can issue
   the same message again) *)
heldText[x_] := ToString[Unevaluated[x], InputForm];
messageArg[(HoldForm | HoldCompleteForm)[x_]] := heldText[x];
messageArg[x_] := heldText[x];

End[];
Null
