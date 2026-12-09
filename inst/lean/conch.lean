/-
conch's side of a Lean session.

conch starts `lean --run conch.lean` (in a Lake project, `lake env lean --run
conch.lean`, so the project's packages, such as Mathlib, can be imported),
with two environment variables:

  CONCH_TOKEN   this prints \n<tok>:ready\n when it's ready for code
  CONCH_WD      the folder to work in, the document's

Then conch sends one line per run, with tabs between the fields:

  <tok>  <width>  <goals>  <file>

The run elaborates the file's commands one at a time, as `lean` would, in
the environment and scopes the session's earlier runs left: definitions,
notation, namespaces, sections, `open`, `variable` and `set_option` carry
over. Every command runs, whatever errors came before it, as in a .lean
file. Before each command this prints

  \n<tok>:at:<row>\n

where <row> is the line after the end of the command before (so the blank
lines and comments above a command go with it), and then the command's
messages: information as it is (what `#eval` and `#check` show), warnings
and errors as `<stdin>:<line>:<col>: error: ...`, with lines counted from
the top of the file, as `lean --stdin` counts them. Messages print at
<width> columns, unless the code sets `format.width`. The run ends with

  \n<tok>:end:<status>\n

where status is 0, 1 if any message was an error, or 4 if this driver
failed. Imports come in the session's first run, which loads them; a later
run can't change them, since the environment is built on them.

With <goals> 1, this also prints the proof goals after each line where a
tactic ends, and after each line that ends with `by`: what an editor's
infoview shows with the cursor at the end of that line, or "no goals". Each
such line but a command's last gets a marker of its own after it, so the
code splits there, and a command's messages print with the line they're on.
-/
import Lean

open Lean Elab

namespace Conch

/-- Print `s` now, so conch sees output that comes before a hang. -/
def out (s : String) : IO Unit := do
  let o ← IO.getStdout
  o.putStr s
  o.flush

/-- The fields of conch's line, which are separated by tabs. -/
def fields (line : String) : List String := Id.run do
  let mut done : Array String := #[]
  let mut cur := ""
  for c in line.toList do
    if c == '\t' then
      done := done.push cur
      cur := ""
    else if c != '\n' && c != '\r' then
      cur := cur.push c
  return (done.push cur).toList

/-- A message as `lean` prints it (bare, if it's information), but at
`width` columns rather than Lean's default 120. -/
def render (width : Nat) (m : Message) : BaseIO String := do
  let data := (← m.data.format).pretty width
  let sm : SerialMessage := { m with kind := m.kind, data }
  return sm.toString

/-- The line after the one `stx` ends on, or `dflt` if it has no position. -/
def lineAfter (fm : FileMap) (stx : Syntax) (dflt : Nat) : Nat :=
  match stx.getTailPos? with
  | some p => (fm.toPosition p).line + 1
  | none => dflt

/-- Print messages, at the width the code's options ask for. Says whether
any was an error. -/
def report (opts : Options) (width : Nat) (msgs : List Message) : IO Bool := do
  let width := opts.get `format.width width
  let mut failed := false
  for m in msgs do
    if m.severity matches .error then failed := true
    out (← render width m)
  return failed

/-- Lean's type for a place in a file, `String.Pos.Raw` (since 4.25). -/
abbrev Pos := type_of% ({} : Parser.ModuleParserState).pos

/-- The lines to show goals after, in order, each with the place on it to ask
about: the end of the last tactic that ends on that line, or else the end of
the `by` the line ends with (for the goals the tactics below it start
from). -/
def tacticEnds (fm : FileMap) (trees : Array InfoTree) : Array (Nat × Pos) := Id.run do
  let mut ends : Array (Nat × Pos) := #[]
  for t in trees do
    ends := t.foldInfo (init := ends) fun _ i ends => Id.run do
      let .ofTacticInfo ti := i | return ends
      let stx := ti.stx
      -- (a `by` block's syntax is `by` and its tactics, or `by` alone)
      let byTok? :=
        if stx.isToken "by" then some stx
        else if stx.getNumArgs == 2 && stx[0].isToken "by" then some stx[0]
        else none
      let mut ends := ends
      for s? in [some stx, byTok?] do
        if let some s := s? then
          if let some p := s.getTailPos? (canonicalOnly := true) then
            ends := ends.push ((fm.toPosition p).line, p)
      return ends
  let sorted := ends.qsort fun a b => a.1 < b.1 || (a.1 == b.1 && a.2 < b.2)
  let mut lines : Array (Nat × Pos) := #[]
  for e in sorted do
    if let some last := lines.back? then
      if last.1 == e.1 then lines := lines.pop
    lines := lines.push e
  return lines

/-- The goals an editor's infoview shows for what `goalsAt?` found, each as
`ppGoal` prints it, at `width` columns; or "no goals". -/
def renderGoals (rs : List GoalsAtResult) (width : Nat) : IO String := do
  let mut shown : Array String := #[]
  for r in rs do
    let ti := r.tacticInfo
    let ci := { r.ctxInfo with mctx := if r.useAfter then ti.mctxAfter else ti.mctxBefore }
    for g in (if r.useAfter then ti.goalsAfter else ti.goalsBefore) do
      shown := shown.push ((← ci.runMetaM {} (Meta.ppGoal g)).pretty width)
  return if shown.isEmpty then "no goals\n" else "\n\n".intercalate shown.toList ++ "\n"

/-- An error message at the start of the file. -/
def errorAtStart (fileName text : String) : Message :=
  { fileName, pos := ⟨1, 0⟩, severity := .error, data := text }

/-- One run: elaborate the commands in `file`. `st?` is the session's state,
`none` until a run has loaded the imports. Returns the new state and
whether any message was an error. -/
def run (st? : Option Command.State) (tok : String) (width : Nat) (goals : Bool)
    (file : String) : IO (Option Command.State × Bool) := do
  let fileName := "<stdin>"
  let input ← IO.FS.readFile file
  let inputCtx := Parser.mkInputContext input fileName
  let fm := inputCtx.fileMap
  let (header, mps, hmsgs) ← Parser.parseHeader inputCtx
  let header : HeaderSyntax := header
  let mut failed := false
  -- the header's messages, from parsing it and loading its imports
  out s!"\n{tok}:at:1\n"
  -- (bound first, then copied, as Lean 4.30 loses a `let mut` bound to a
  -- `match`)
  let st₀ ← match st? with
    | some s => pure s
    | none => do
      -- (the default, but say so, since `lean` and the language server turn
      -- it on: messages from proofs would then come later, in snapshots)
      let opts := Options.empty.setBool `Elab.async false
      -- (so that the modules can register attributes and extensions, as
      -- Mathlib's do; importing turns this off again, so a run that tries
      -- again after imports that failed needs it too)
      unsafe enableInitializersExecution
      let (env, msgs) ← processHeader header opts {} inputCtx (trustLevel := 1024)
      pure (Command.mkState env msgs opts)
  let mut st := st₀
  let importFailed := st?.isNone && st.messages.hasErrors
  let mut msgs := hmsgs.toList ++ st.messages.toList
  st := { st with messages := {} }
  if st?.isSome && !(header.imports (includeInit := false)).isEmpty then
    msgs := msgs ++ [errorAtStart fileName
      "imports belong in the session's first lean chunk; to change them, restart the session"]
  if (← report st.scopes.head!.opts width msgs) then failed := true
  -- An environment whose imports failed has nothing in it, not even `Nat`;
  -- don't keep it, or run the code in it. The next run tries again.
  if importFailed then
    if (← IO.getEnv "LAKE").isSome then
      out ("In a Lake project, a module has to be built before it can be imported: " ++
        "run `lake build` in the project's folder (for Mathlib, " ++
        "`lake exe cache get` downloads it built).\n")
    return (none, true)
  let mut mps := mps
  let mut row := lineAfter fm header.raw 1
  repeat
    let scope := st.scopes.head!
    let pmctx : Parser.ParserModuleContext :=
      { env := st.env, options := scope.opts,
        currNamespace := scope.currNamespace, openDecls := scope.openDecls }
    let cmdPos := mps.pos
    let (cmd, mps', pmsgs) := Parser.parseCommand inputCtx pmctx mps {}
    mps := mps'
    if cmd.isOfKind ``Parser.Command.eoi then
      -- (a comment left open at the end of the file)
      if (← report scope.opts width pmsgs.toList) then failed := true
      break
    -- (two commands on one line go together)
    let first := (fm.toPosition (cmd.getPos?.getD cmdPos)).line
    out s!"\n{tok}:at:{min row first}\n"
    let ctx : Command.Context :=
      { fileName, fileMap := fm, cmdPos, snap? := none, cancelTk? := none }
    -- Code that reads stdin gets nothing, rather than conch's next line, and
    -- what it writes to stdout or stderr comes back here. (`#eval` turns what
    -- it prints into a message itself.) `step` rather than
    -- `elabCommandTopLevel cmd ctx`, since 4.33 takes another argument,
    -- optional, before the context.
    let step : Command.CommandElabM Unit := Command.elabCommandTopLevel cmd
    let (stray, res) ← IO.FS.withIsolatedStreams do
      (step ctx).run { st with messages := {} } |>.toIO'
    let mut cmdMsgs := pmsgs.toList
    match res with
    | .ok ((), st') =>
      st := st'
      -- (with `set_option Elab.async true`, messages from proofs come in
      -- snapshot tasks)
      let tree := Language.SnapshotTree.mk { diagnostics := .empty } st.snapshotTasks
      let later := tree.getAll.map (·.diagnostics.msgLog) |>.foldl (· ++ ·) {}
      cmdMsgs := cmdMsgs ++ st.messages.toList ++ later.toList
      st := { st with messages := {}, snapshotTasks := #[] }
    | .error e =>
      cmdMsgs := cmdMsgs ++ [{ (errorAtStart fileName
        s!"conch's Lean driver: {← e.toMessageData.toString}") with
        pos := fm.toPosition cmdPos }]
    unless stray.isEmpty do
      out (if stray.endsWith "\n" then stray else stray ++ "\n")
    let opts := st.scopes.head!.opts
    if goals then
      let trees := st.infoState.substituteLazy.get.trees.toArray
      let last := (fm.toPosition (cmd.getTailPos?.getD cmdPos)).line
      for (line, pos) in tacticEnds fm trees do
        let (now, later) := cmdMsgs.partition (·.pos.line ≤ line)
        if (← report opts width now) then failed := true
        cmdMsgs := later
        let mut rs := []
        for t in trees do
          rs := rs ++ t.goalsAt? fm pos
        -- (a blank line between the line's messages and its goals, since an
        -- error can end with goals of its own)
        unless now.isEmpty do out "\n"
        out (← renderGoals rs (opts.get `format.width width))
        if line < last then out s!"\n{tok}:at:{line + 1}\n"
    if (← report opts width cmdMsgs) then failed := true
    row := lineAfter fm cmd (first + 1)
    -- (`#exit`, or an `import` after the first command, ends the file)
    if Parser.isTerminalCommand cmd then break
  return (some st, failed)

end Conch

def main : IO Unit := do
  initSearchPath (← getBuildDir)
  if let some wd ← IO.getEnv "CONCH_WD" then
    try IO.Process.setCurrentDir wd catch _ => pure ()
  let tok := (← IO.getEnv "CONCH_TOKEN").getD ""
  Conch.out s!"\n{tok}:ready\n"
  let stdin ← IO.getStdin
  let mut st? : Option Elab.Command.State := none
  repeat
    let line ← stdin.getLine
    -- (conch closed the pipe)
    if line.isEmpty then break
    match Conch.fields line with
    | [tok, width, goals, file] =>
      try
        let (st', failed) ← Conch.run st? tok (width.toNat?.getD 80) (goals == "1") file
        st? := st'
        Conch.out s!"\n{tok}:end:{if failed then 1 else 0}\n"
      catch e =>
        Conch.out s!"conch's Lean driver failed: {e}\n\n{tok}:end:4\n"
    | _ => pure ()
