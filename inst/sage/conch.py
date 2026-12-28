# conch's Sage sessions: `sage conch.py` stays in the background and runs the chunks' code as
# Sage's prompt would. R/driver.R says what R sends and what comes back; the fields after the
# file are
#
#   <width> <form> <figure folder> <figure type> <width> <height> <dpi>
#
# with no figure folder for code that isn't a chunk's.

# Some versions of `sage` run a file in the namespace of sage.all itself. Run this one again, in
# a namespace of its own.
if __name__ != "conch":
    __import__("runpy").run_path(__import__("sys").argv[0], run_name="conch")
    raise SystemExit

import ast
import ctypes
import importlib.util
import linecache
import os
import re
import sys
import traceback
import types
import warnings

# R's lines come in through a copy of stdin, and the markers go out through a copy of stdout, so
# that the chunks' code can do what it likes with the usual ones. Its stdin is empty.
commands = os.fdopen(os.dup(0), "rb")
markers = os.dup(1)
os.dup2(os.open(os.devnull, os.O_RDONLY), 0)
for stream in (sys.stdout, sys.stderr):
    stream.reconfigure(encoding="utf-8", line_buffering=True)
libc = ctypes.CDLL(None)
pid = os.getpid()
# (matplotlib looks for a display otherwise)
os.environ["MPLBACKEND"] = "agg"


def flush():
    """Send what Python and C code have printed so far."""
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.flush()
        except Exception:  # (the code can close them, or put something else there)
            pass
    libc.fflush(None)


def write_marker(tok, what):
    flush()
    data = ("\n%s:%s\n" % (tok, what)).encode()
    while data:
        data = data[os.write(markers, data):]


# ---- What a run shows: values, figures, TeX ----

class Settings:
    """What R sent for this run."""
    tok = ""
    width = 80
    form = None  # (Sage's name for it: None is as at the prompt)
    folder = ""
    dev = "png"
    figsize = (7.0, 5.0)
    dpi = 72.0
    figures = 0  # (so far)
    backend = None  # (the form and the figure type that Sage's display is set up for)


run = Settings()


def new_figure(ext):
    run.figures += 1
    return os.path.join(run.folder, "figure-%d.%s" % (run.figures, ext))


def record_figure(file):
    write_marker(run.tok, "fig:" + file)


def as_jpeg(png):
    from PIL import Image
    file = png[:-3] + "jpeg"
    with Image.open(png) as picture:
        picture.convert("RGB").save(file, quality=95)
    return file


def show_figures(manager=None):
    """Put matplotlib's open figures (or a single one) into the document, and close them. With no
    document, they stay open for the next chunk."""
    plt = sys.modules.get("matplotlib.pyplot")
    if plt is None or not run.folder:
        return
    for num in [manager.num] if manager else plt.get_fignums():
        figure = plt.figure(num)
        file = new_figure(run.dev)
        # (tight, as in Jupyter: otherwise the labels of a small figure can be cut off)
        figure.savefig(file, dpi=figure.dpi, bbox_inches="tight")
        record_figure(file)
        plt.close(num)


class Hundreds(float):
    """A size for a 3D plot, which Sage multiplies by 100 and wants as whole pixels."""

    def __mul__(self, n):
        return round(float(self) * n)


class Defaults:
    """The chunk's figure options, as the defaults of matplotlib and Sage's plots. What the code
    has set itself stays."""

    def __init__(self):
        self.last = {}

    def set(self, options, name, value):
        ours = self.last.get(name)
        if ours is None or options[name] == ours:
            options[name] = value
            self.last[name] = options[name]

    def apply(self):
        """Set what has been imported so far (which takes a while, so conch doesn't do it)."""
        w, h = run.figsize
        if "matplotlib" in sys.modules:
            rc = sys.modules["matplotlib"].rcParams
            self.set(rc, "figure.figsize", [w, h])
            self.set(rc, "figure.dpi", run.dpi)
        if "matplotlib.pyplot" in sys.modules:
            sys.modules["matplotlib.pyplot"].show = lambda *args, **kwds: show_figures()
            sys.modules["matplotlib.backend_bases"].FigureManagerBase.show = show_figures
        if "sage.plot.graphics" in sys.modules:
            self.set(sys.modules["sage.plot.graphics"].Graphics.SHOW_OPTIONS, "dpi", run.dpi)
        if "sage.plot.plot3d.base" in sys.modules:
            show = sys.modules["sage.plot.plot3d.base"].SHOW_DEFAULTS
            show["viewer"] = "tachyon"  # (draws a still picture; the others need a browser)
            self.set(show, "figsize", [Hundreds(w * run.dpi / 100), Hundreds(h * run.dpi / 100)])


defaults = Defaults()


class ImportHook:
    """Applies the defaults as soon as something imports a module that has them."""
    waiting = {"matplotlib", "matplotlib.pyplot", "sage.plot.graphics", "sage.plot.plot3d.base"}

    @classmethod
    def find_spec(cls, name, path=None, target=None):
        if name not in cls.waiting:
            return None
        cls.waiting.remove(name)  # (so that the next line asks the others)
        spec = importlib.util.find_spec(name)
        cls.waiting.add(name)
        if spec is not None:
            load = spec.loader.exec_module

            def exec_module(module):
                cls.waiting.discard(name)
                load(module)
                defaults.apply()
            spec.loader.exec_module = exec_module
        return spec


import sage.all_cmdline
import sage.repl.user_globals
from sage.misc.latex import latex
from sage.misc.latex_macros import sage_latex_macros
from sage.repl.preparse import preparse, strip_string_literals
from sage.repl.rich_output import get_display_manager
from sage.repl.rich_output import output_catalog as outputs
from sage.repl.rich_output.backend_base import BackendBase
from sage.repl.rich_output.preferences import DisplayPreferences

display = get_display_manager()
macros = re.findall(r"(?m)^\\newcommand\{\\(\w+)\}(\[1\])?\{(.*)\}$",
                    "\n".join(sage_latex_macros()))


def expand_macros(tex):
    """TeX without the macros of Sage's own, such as \\Bold and \\QQ, which no document has."""
    before = None
    while tex != before:
        before = tex
        for name, arg, body in macros:
            pattern = r"\\%s" % name + (r"\{((?:[^{}]|\{[^{}]*\})*)\}" if arg else r"(?![A-Za-z])")
            tex = re.sub(pattern, lambda m: body.replace("#1", m.group(1)) if arg else body, tex)
    return tex


def tex_of(values):
    """Values as TeX for display math, or None if Sage has only text for them."""
    parts = []
    for value in values:
        if isinstance(value, str):
            # show("The roots are", r)
            if len(values) == 1 or not re.fullmatch(r"[\w\s.,:;!?()'/=+-]*", value):
                return None
            parts.append(r"\text{%s}" % value)
            continue
        try:
            tex = str(latex(value))
        except Exception:
            return None
        if tex.startswith((r"\text{\texttt{", r"\verb")) or "tikz" in tex:
            return None
        parts.append(tex)
    return " ".join(expand_macros(r"\ ".join(parts)).split())


class Backend(BackendBase):
    """Where Sage shows values: in the document."""

    def __init__(self, dev):
        super().__init__()
        # 3D plots only come as PNG, and animations as GIF. (Sage doesn't write JPEG, so
        # displayhook() makes that from PNG.)
        self.figures = {outputs.OutputImagePng, outputs.OutputImageGif} if dev else set()
        if dev in ("svg", "pdf"):
            self.figures.add(getattr(outputs, "OutputImage" + dev.capitalize()))

    def _repr_(self):
        return "conch"

    def max_width(self):
        return run.width

    def supported_output(self):
        return self.figures | {outputs.OutputPlainText, outputs.OutputAsciiArt,
                               outputs.OutputUnicodeArt}

    def default_preferences(self):
        # (a graph is text at the prompt, and a picture with show(); notebooks draw both)
        return DisplayPreferences(supplemental_plot="never")

    def plain_text_formatter(self, obj, **kwds):
        # (show() asks for LaTeX as well; at the console it can only show text)
        if display.preferences.text == "latex" and (run.folder or run.form == "latex"):
            tex = tex_of(list(obj) if kwds.get("concatenate") else [obj])
            if tex:
                out = outputs.OutputPlainText(tex)
                out.is_tex = True
                return out
        return super().plain_text_formatter(obj, **kwds)

    def displayhook(self, plain_text, rich_output):
        if getattr(rich_output, "is_tex", False) and sys.stdout is sys.__stdout__:
            write_marker(run.tok, "tex:" + rich_output.text.get_str())
            return
        for name in ("text", "ascii_art", "unicode_art"):
            if hasattr(rich_output, name):
                print(getattr(rich_output, name).get_str())
                return
        for ext in ("png", "svg", "pdf", "gif"):
            if hasattr(rich_output, ext):
                file = new_figure(ext)
                getattr(rich_output, ext).save_as(file)
                if ext == "png" and run.dev == "jpeg":
                    file = as_jpeg(file)
                record_figure(file)

    display_immediately = displayhook


def settle(fields):
    """Take on the settings that R sent."""
    run.width = int(fields[0])
    run.form = {"standard": None, "tex": "latex"}.get(fields[1], fields[1])
    run.folder, run.dev = fields[2:4]
    run.figsize = float(fields[4]), float(fields[5])
    run.dpi = float(fields[6])
    run.figures = 0
    dev = run.dev if run.folder else None
    if run.backend != (run.form, dev):
        # (Sage asks a new backend only what it can show. What the code has set stays, unless the
        # chunk asks for another form.)
        same = run.backend is not None and run.backend[0] == run.form
        text = display.preferences.text if same else run.form
        display.switch_backend(Backend(dev))
        display.preferences.text = text
        display.preferences.graphics = "vector" if dev in ("svg", "pdf") else "raster"
        run.backend = run.form, dev
    defaults.apply()


# ---- Splitting a chunk into statements ----

def logical_lines(code):
    """The rows of each line of code, with the rows that brackets or strings put into it, and the
    last one. A row that a backslash joins to the one before is only there as the last."""
    text, literals, _ = strip_string_literals(code)
    lines, ends, row, depth = [[1]], [], 1, 0
    for m in re.finditer(r"%%|%\((L\d+)\)s|\\\n|[\n()\[\]]", text):
        found = m.group()
        if m.group(1):
            for _ in range(literals[m.group(1)].count("\n")):
                row += 1
                lines[-1].append(row)
        elif found == "\\\n":
            row += 1
        elif found == "\n":
            row += 1
            if depth:
                lines[-1].append(row)
            else:
                ends.append(row - 1)
                lines.append([row])
        elif found in "([":
            depth += 1
        elif found in ")]":
            depth -= 1
    return list(zip(lines, ends + [row]))


class Chunk:
    """A chunk's code, compiled in units: the statements that start on the same row go together."""

    def __init__(self, tok, code):
        self.name = "<%s>" % tok
        self.rows = code.split("\n")
        self.units = []   # (first row, [(code object, whether to show its value)])
        self.warnings = []   # (row, warning)
        # (what tracebacks, warnings and inspect show)
        linecache.cache[self.name] = len(code), None, [r + "\n" for r in self.rows], self.name
        self.python = ""
        self.parsed = False

    def compile(self):
        with warnings.catch_warnings(record=True) as caught:
            self.compile_units(caught)

    def compile_units(self, caught):
        # Sage's preparser turns the code into Python, which can have fewer rows.
        code = "\n".join(self.rows)
        if code.lstrip().startswith("sage: "):
            # an example from Sage's documentation, whose prompts Sage's own prompt skips too
            code = re.sub(r"(?m)^[ \t]*(sage|\.{4}): ?", "", code)
        self.python = preparse(code, do_time=True)
        self.first, self.last = [1], [1]
        for (theirs, end), (ours, _) in zip(logical_lines(code), logical_lines(self.python)):
            for i in range(len(ours)):
                self.first.append(theirs[min(i, len(theirs) - 1)])
                self.last.append(end)
        tree = ast.parse(self.python, self.name)
        self.warnings = [(self.row(w.lineno), w) for w in caught]
        early = len(caught)
        self.parsed = True
        end = 0
        units = []
        for node in tree.body:
            start, stop = self.row(node.lineno), self.row(node.end_lineno, self.last)
            if units and start <= end:
                units[-1][1].append(node)
            else:
                units.append((end + 1, [node]))
            end = max(end, stop)
        for start, nodes in units:
            self.units.append((start, [self.compile_node(node) for node in nodes]))
        self.warnings += [(w.lineno, w) for w in caught[early:]]
        # (comments at the end don't belong to the last statement)
        if not units or any(r.strip() for r in self.rows[end:]):
            self.units.append((end + 1, []))

    def row(self, n, rows=None):
        rows = rows or self.first
        return rows[min(n, len(rows) - 1)]

    def compile_node(self, node):
        value = isinstance(node, ast.Expr)
        if value:
            rest = self.python.split("\n")[node.end_lineno - 1].encode()[node.end_col_offset:]
            show = not re.match(rb"\s*;\s*(#.*)?$", rest)
        for n in ast.walk(node):
            if hasattr(n, "lineno"):
                n.lineno = n.end_lineno = self.row(n.lineno)
                n.col_offset = n.end_col_offset = 0
        if value:
            return compile(ast.Expression(node.value), self.name, "eval", dont_inherit=True), show
        module = ast.Module([node], [])
        return compile(module, self.name, "exec", dont_inherit=True), None

    def syntax_error(self, error):
        """The error as Python writes it, with the chunk's own row."""
        if isinstance(error, SyntaxError) and error.filename == self.name and error.lineno:
            row = error.lineno if self.parsed else self.row(error.lineno)
            line = self.rows[row - 1] if row <= len(self.rows) else ""
            theirs = self.python.split("\n")
            same = error.lineno <= len(theirs) and theirs[error.lineno - 1] == line
            if re.match(r"\s*[%!]|.*\?\s*$", line):
                error = SyntaxError("IPython's magics (%time, !ls, f?) don't work in chunks")
                same = False
            error.lineno = error.end_lineno = row
            error.filename = self.name
            error.text = line
            if not same:
                error.offset = error.end_offset = None
        return "".join(traceback.format_exception_only(type(error), error))


# ---- Errors ----

chunk_name = re.compile(r"<conch\w+>$")
insides = {os.path.dirname(m.__file__) for m in (sage.all, os)} | {sys.prefix, sys.base_prefix}
insides = tuple(os.path.join(d, "") for d in insides | {os.path.realpath(d) for d in insides})


def is_theirs(file):
    """Whether a frame's file is the user's: a chunk, or a file that their code loads."""
    if chunk_name.match(file):
        return True
    return os.path.isabs(file) and file != __file__ and not file.startswith(insides)


def describe(error):
    """An error's traceback without Sage's own frames and conch's."""
    shown = traceback.TracebackException(type(error), error, error.__traceback__,
                                         lookup_lines=False)
    todo = [(shown, error)]
    while todo:
        summary, error = todo.pop()
        frames = [(f.f_code.co_filename, row, f.f_code.co_name)
                  for f, row in traceback.walk_tb(error.__traceback__)]
        raised_here = bool(frames) and is_theirs(frames[-1][0])
        frames = [f for f in frames if is_theirs(f[0])]
        summary.stack = traceback.StackSummary.from_list(
            traceback.FrameSummary(*f, lookup_line=False) for f in frames)
        # An error that led to this one matters if the user's code raised this one from it, and
        # not if Sage did.
        for name in ("__cause__", "__context__"):
            before = getattr(summary, name)
            if before is not None and raised_here:
                todo.append((before, getattr(error, name)))
            else:
                setattr(summary, name, None)
    return "".join(shown.format() if shown.stack else shown.format_exception_only())


def write_error(text):
    flush()
    try:
        sys.stderr.write(text)
        sys.stderr.flush()
    except Exception:
        os.write(markers, text.encode())


def format_warning(message, category, filename, lineno, line=None):
    """A warning as Python writes it, without the place if that's inside Sage."""
    if is_theirs(filename):
        line = line or linecache.getline(filename, lineno)
        place = "%s:%d: " % (filename, lineno)
        line = "  %s\n" % line.strip() if line.strip() else ""
    else:
        place = line = ""
    return "%s%s: %s\n%s" % (place, category.__name__, message, line)


warnings.formatwarning = format_warning


# ---- Running ----

def run_unit(steps, names):
    """Run the statements of a unit, and return whether that went well."""
    try:
        for code, show in steps:
            value = eval(code, names)
            if type(value).__name__ == "Quitter":  # (`quit` without parentheses)
                value()
            if show:
                display.displayhook(value)
        return True
    except SystemExit as error:
        # (3 is one of Sage's integers, which Python doesn't take as a status)
        raise SystemExit(int(error.code) if hasattr(error.code, "__index__") else error.code)
    except BaseException as error:
        # (without the frame of this function)
        write_error(describe(error))
        return False
    finally:
        # (a copy of the session that the code made with os.fork() is done here)
        if os.getpid() != pid:
            flush()
            os._exit(0)


def run_chunk(tok, file, fields, names):
    run.tok = tok
    settle(fields)
    with open(file, encoding="utf-8") as f:
        code = f.read().rstrip("\n")
    chunk = Chunk(tok, code)
    try:
        chunk.compile()
    except Exception as error:
        write_marker(tok, "starts:1")
        write_error(chunk.syntax_error(error))
        return 2
    write_marker(tok, "starts:" + ",".join(str(start) for start, _ in chunk.units))
    for j, (start, steps) in enumerate(chunk.units, 1):
        last = j == len(chunk.units)
        for row, w in chunk.warnings:
            if row >= start and (last or row < chunk.units[j][0]):
                write_error(format_warning(w.message, w.category, chunk.name, row))
        ok = run_unit(steps, names)
        if last or not ok:
            try:
                show_figures()
            except Exception as error:
                write_error(describe(error))
                ok = False
        write_marker(tok, "%d:%d" % (j, not ok))
        if not ok:
            return 1
    return 0


def new_namespace():
    """The names that Sage's prompt starts with, in the module __main__."""
    main = types.ModuleType("__main__")
    sys.modules["__main__"] = main
    sage.repl.user_globals.initialize_globals(sage.all_cmdline, vars(main))
    sys.argv = [""]
    # (the document's folder comes first, instead of conch's)
    here = os.path.dirname(os.path.abspath(__file__))
    sys.path[:] = [""] + [p for p in sys.path if p and os.path.abspath(p) != here]
    return vars(main)


def main():
    sys.meta_path.insert(0, ImportHook)
    names = new_namespace()
    write_marker(os.environ.pop("CONCH_TOKEN", "conch"), "ready")
    while True:
        try:
            line = commands.readline()
        except KeyboardInterrupt:  # (Sage's alarm() can go off here)
            continue
        if not line:
            return
        tok, _, rest = line.decode().rstrip("\n").partition("\t")
        if not rest:
            continue
        file, *fields = rest.split("\t")
        try:
            status = run_chunk(tok, file, fields, names)
        except Exception as error:
            write_error("".join(traceback.format_exception(type(error), error,
                                                           error.__traceback__)))
            status = 4
        write_marker(tok, "end:%d" % status)


main()
