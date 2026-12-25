# The startup file of the Python that a vhs chunk records: make it a copy of
# the document's Python, if that has one running, from what save() in state.py
# wrote down, and clear the screen. What couldn't be copied goes in a file for
# conch to warn about. (This runs in __main__, hence the function.)


def _conch_start():
    import os
    import sys
    import traceback
    import types

    del sys.modules["__main__"].__dict__["_conch_start"]
    here = os.path.dirname(os.environ.pop("PYTHONSTARTUP"))
    state = os.environ.pop("CONCH_STATE")
    width = os.environ.pop("CONCH_WIDTH", "")
    color = os.environ.pop("CONCH_PROMPT", "")
    if os.environ.get("CONCH_STARTUP"):
        os.environ["PYTHONSTARTUP"] = os.environ["CONCH_STARTUP"]
    os.environ.pop("CONCH_STARTUP", None)

    try:
        import readline
    except ImportError:
        readline = None
    if sys.version_info < (3, 13) and readline:
        # Prompts like those of VHS's shells. (\001 and \002 tell readline that
        # what's between them takes no room. libedit, which some Pythons have in
        # its place, loses the colors at best. Newer versions of Python have a
        # line editor and colors of their own.)
        if color and "libedit" not in (readline.__doc__ or ""):
            sys.ps1, sys.ps2 = ["\001" + color + "\002" + p + "\001\033[0m\002" for p in (">>> ", "... ")]
        # Python would now read the user's history, and add the recording's to
        # it, unless there's some already. (Newer ones have PYTHON_HISTORY.)
        setup = getattr(sys, "__interactivehook__", None)

        def hook():
            sys.__interactivehook__ = setup
            readline.add_history("x")
            setup()
            readline.clear_history()

        if setup:
            sys.__interactivehook__ = hook

    problems = []
    if os.path.exists(state):
        conch = types.ModuleType("_conch_state")
        sys.modules["_conch_state"] = conch
        try:
            path = os.path.join(here, "state.py")
            with open(path, encoding="utf-8") as f:
                exec(compile(f.read(), path, "exec"), conch.__dict__)
            problems = conch.load(state, int(width) if width.isdigit() and int(width) >= 10 else None)
        except Exception:
            problems = ["couldn't copy the document's Python: " + traceback.format_exc().strip().splitlines()[-1]]
        del sys.modules["_conch_state"]
    if problems:
        with open(os.path.join(os.path.dirname(state), "problems"), "w", encoding="utf-8") as f:
            f.write("\n".join(problems) + "\n")
    sys.stderr.flush()
    sys.stdout.write("\033[H\033[2J\033[3J")
    sys.stdout.flush()


_conch_start()
