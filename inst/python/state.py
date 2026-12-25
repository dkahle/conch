# Copies what a document's Python has set up into the one that a vhs chunk
# records. python_state() (in vhs-python.R) runs save() in the document's
# Python, and start.py runs load() in the other, which is the same program.
#
# pickle does most of it, but it only writes down the name of a function or a
# class, for whoever reads it to import. Those that the document defined can't
# be imported, so here they go in whole: a function as its code and what it
# comes with, a class as its attributes. A function gets the new __main__ as
# its globals, so it sees what the tape changes.

import functools
import importlib.util
import marshal
import mmap
import os
import pickle
import sys
import types
import warnings
import weakref

# Protocol 3 numbers the objects that others refer to, where later ones count
# them, so that one that can't be read doesn't shift the rest.
PROTOCOL = 3

# what every __main__ has of its own
OWN = {
    "__annotations__", "__builtins__", "__cached__", "__conditional_annotations__", "__annotate__",
    "__doc__", "__file__", "__loader__", "__name__", "__package__", "__spec__", "__warningregistry__",
}


# ---- in the document ----

def save(file, skip_paths=()):
    """Write to `file` what __main__ holds, and to `file`-setup the rest."""
    if sys.version_info < (3, 8):
        raise RuntimeError("copying the document's Python takes Python 3.8 or later")
    main = sys.modules["__main__"].__dict__
    names = [n for n in main if n not in OWN and not is_reticulate(n, main[n])]
    problems, places = [], {}
    memo = None
    with open(file, "wb") as f:
        for name in names:
            # Every variable has a pickle of its own, but they share a memo, so
            # what two variables have in common is still one object. After one
            # that fails, go on from the last that didn't.
            start = f.tell()
            pickler = Pickler(f, PROTOCOL)
            if memo is not None:
                pickler.memo = memo
            try:
                with warnings.catch_warnings():
                    warnings.simplefilter("ignore")
                    pickler.dump(main[name])
            except Exception as e:
                f.seek(start)
                f.truncate()
                problems.append(problem(name, e))
            else:
                places[name] = start
                memo = pickler.memo
    # a package's submodules that the document imported come along with it
    packages = {x.__name__.partition(".")[0] for x in main.values() if isinstance(x, types.ModuleType)}
    setup = {
        "version": sys.version.split()[0],
        "bytecode": importlib.util.MAGIC_NUMBER,
        "path": [p for p in sys.path if p not in skip_paths],
        "places": places,
        "problems": problems,
        "modules": [m for m in sys.modules if "." in m and m.partition(".")[0] in packages],
        "random": sys.modules["random"].getstate() if "random" in sys.modules else None,
    }
    setup.update(display_options())
    with open(file + "-setup", "wb") as f:
        pickle.dump(setup, f, PROTOCOL)


def is_reticulate(name, x):
    # the `r` that gives Python code the document's R
    return name == "r" and type(x).__name__ == "R" and type(x).__module__ == "__main__"


def problem(name, e):
    said = (str(e).strip().splitlines() or [""])[0] or type(e).__name__
    return "couldn't copy {}: {}".format(name, said)


# How numpy and pandas print, and numpy's random state.
def display_options():
    out = {}
    numpy, pandas = sys.modules.get("numpy"), sys.modules.get("pandas")
    try:
        if numpy is not None:
            out["numpy"] = pickle.dumps((numpy.random.get_state(), numpy.get_printoptions()), PROTOCOL)
    except Exception:
        pass
    try:
        if pandas is not None:
            keys = ("max_rows", "min_rows", "max_columns", "max_colwidth", "precision", "float_format")
            keys = ["display." + k for k in keys]
            out["pandas"] = pickle.dumps({k: pandas.get_option(k) for k in keys}, PROTOCOL)
    except Exception:
        pass
    return out


class Pickler(pickle.Pickler):
    # pickle asks this about everything but plain numbers, strings and
    # containers. The answer says how to make the object again: a function,
    # its arguments, and for something that may refer to itself, a state for a
    # second function to put in once it exists.
    def reducer_override(self, x):
        t = type(x)
        if t is types.FunctionType:
            return NotImplemented if importable(x) else reduce_function(x)
        if isinstance(x, type):
            return reduce_class(x) if is_local(x) and not importable(x) else NotImplemented
        if t is types.ModuleType:
            if sys.modules.get(x.__name__) is not x:
                raise pickle.PicklingError("{} isn't a module that can be imported".format(x.__name__))
            return importlib.import_module, (x.__name__,)
        if t is types.CodeType:
            return marshal.loads, (marshal.dumps(x),)
        if t is types.CellType:
            try:
                return make_cell, (), (x.cell_contents,), None, None, set_cell
            except ValueError:
                return make_cell, ()  # an empty one
        if t in (staticmethod, classmethod):
            return t, (x.__func__,)
        if t is property:
            return property, (x.fget, x.fset, x.fdel, x.__doc__)
        if t is functools.cached_property:
            return t, (x.func,), {"attrname": x.attrname, "__doc__": x.__doc__}
        if t is LRU_CACHE and not importable(x):
            info = x.cache_info()
            typed = x.cache_parameters()["typed"] if hasattr(x, "cache_parameters") else False
            return make_cached, (info.maxsize, typed, x.__wrapped__)
        if t is types.MappingProxyType:
            return make_proxy, (dict(x),)
        if t is weakref.WeakKeyDictionary:
            return t, (dict(x),)
        if t.__module__ == "dataclasses":
            # the markers that it compares with `is`
            for name, value in vars(sys.modules["dataclasses"]).items():
                if value is x:
                    return getattr, (sys.modules["dataclasses"], name)
        if t.__module__ == "typing" and t.__name__ == "TypeVar" and not importable(x):
            kinds = x.__bound__, x.__covariant__, x.__contravariant__
            return make_typevar, (x.__name__, x.__constraints__) + kinds
        for name in ("stdin", "stdout", "stderr"):
            if x is getattr(sys, name, None):
                return getattr, (sys, name)
        return NotImplemented


LRU_CACHE = type(functools.lru_cache()(len))


# Whether pickle can find it by its name in the other Python, which has none
# of the document's own.
def importable(x):
    module = getattr(x, "__module__", None)
    if module is None or module == "__main__":
        return False
    found = sys.modules.get(module)
    for part in getattr(x, "__qualname__", x.__name__).split("."):
        found = getattr(found, part, None)
    return found is x


def is_local(cls):
    return cls.__module__ == "__main__" or "<locals>" in cls.__qualname__


def reduce_function(x):
    # (functools.wraps gives a function another's __module__, so go by its
    # globals)
    module = x.__globals__.get("__name__")
    if getattr(sys.modules.get(module), "__dict__", None) is not x.__globals__:
        raise pickle.PicklingError("the function {} has globals of its own".format(x.__qualname__))
    state = {k: getattr(x, k) for k in (
        "__defaults__", "__kwdefaults__", "__qualname__", "__module__", "__doc__", "__type_params__"
    ) if hasattr(x, k)}
    state["__annotations__"] = annotations_of(x)
    args = x.__code__, module, x.__name__, x.__closure__
    return make_function, args, (state, x.__dict__), None, None, set_function


# Since 3.14, annotations wait until someone asks for them, and then may name
# what isn't there yet.
def annotations_of(x):
    try:
        return dict(x.__annotations__)
    except Exception:
        lib = importlib.import_module("annotationlib")
        return lib.get_annotations(x, format=lib.Format.STRING)


# attributes that the class statement makes, and what can't be set later
MADE = {"_abc_impl", "__annotate_func__", "__annotations_cache__", "__classdictcell__"}
MADE_TYPES = types.MemberDescriptorType, types.GetSetDescriptorType  # slots, __dict__
FIRST = {"__module__", "__qualname__", "__slots__", "__orig_bases__"}


def reduce_class(x):
    enum = sys.modules.get("enum")
    if enum is not None and isinstance(x, enum.EnumMeta):
        return reduce_enum(x)
    d = {k: v for k, v in vars(x).items() if k not in MADE and not isinstance(v, MADE_TYPES)}
    if tuple in x.__bases__ and hasattr(x, "_field_defaults"):
        made = vars(make_namedtuple(x.__name__, x._fields, x._field_defaults, x.__module__))
        main = sys.modules["__main__"].__dict__
        d = {k: v for k, v in d.items() if k not in made or getattr(v, "__globals__", None) is main}
        args = x.__name__, x._fields, x._field_defaults, x.__module__
        return make_namedtuple, args, d, None, None, set_class
    if "__annotate_func__" in vars(x):
        d["__annotations__"] = annotations_of(x)
    first = {k: d.pop(k) for k in FIRST if k in d}
    return make_class, (type(x), x.__name__, x.__bases__, first), d, None, None, set_class


# An enum's members are made along with it. They get their values here, and then,
# instead of a call to an __init__ of its own, what that had set.
def reduce_enum(x):
    main = sys.modules["__main__"].__dict__
    d = {}
    for k, v in vars(x).items():
        if k in x.__members__ or k in MADE or k in FIRST or isinstance(v, MADE_TYPES):
            continue
        # Of what enum adds to the class, leave out all but what the document
        # defined.
        own = getattr(getattr(v, "__func__", v), "__globals__", None) is main
        if own or not (k.startswith("_") and k.endswith("_")) or k in ("__doc__", "__annotations__", "_boundary_"):
            d[k] = v
    values = {k: m._value_ for k, m in x.__members__.items()}
    set_by_init = {
        k: {n: v for n, v in vars(m).items() if not (n.startswith("_") and n.endswith("_"))}
        for k, m in x.__members__.items()
    }
    args = type(x), x.__name__, x.__bases__, x.__module__, x.__qualname__, values
    return make_enum, args, (d, set_by_init), None, None, set_enum


# ---- in the recording's Python ----

def make_function(code, module, name, closure):
    return types.FunctionType(code, importlib.import_module(module).__dict__, name, None, closure)


def set_function(f, state):
    attributes, own = state
    for k, v in attributes.items():
        setattr(f, k, v)
    f.__dict__.update(own)


def make_cell():
    return types.CellType()


def set_cell(cell, state):
    cell.cell_contents = state[0]


def make_proxy(d):
    return types.MappingProxyType(d)


def make_cached(maxsize, typed, f):
    return functools.lru_cache(maxsize, typed)(f)


def make_typevar(name, constraints, bound, covariant, contravariant):
    import typing
    return typing.TypeVar(name, *constraints, bound=bound, covariant=covariant, contravariant=contravariant)


# Without what the document's own code does when someone defines a class, since
# that has been done: no __new__ or __init__ of its metaclass, and no
# __init_subclass__.
def make_class(meta, name, bases, first):
    hooks = [(c, vars(c)["__init_subclass__"]) for b in bases for c in b.__mro__
             if is_local(c) and "__init_subclass__" in vars(c)]
    for c, _ in hooks:
        type.__setattr__(c, "__init_subclass__", classmethod(lambda cls, **kwargs: None))
    try:
        theirs = next(m for m in meta.__mro__ if not is_local(m))
        return theirs.__new__(meta, name, bases, dict(first))
    finally:
        for c, hook in hooks:
            type.__setattr__(c, "__init_subclass__", hook)


def make_namedtuple(name, fields, defaults, module):
    import collections
    # (defaults are for the last fields)
    return collections.namedtuple(name, fields, defaults=tuple(defaults.values()), module=module)


def make_enum(meta, name, bases, module, qualname, values):
    d = meta.__prepare__(name, bases)
    d["__module__"], d["__qualname__"] = module, qualname
    for k, v in values.items():
        d[k] = v
    return meta(name, bases, d)


def set_enum(cls, state):
    attributes, set_by_init = state
    set_class(cls, attributes)
    for k, d in set_by_init.items():
        cls.__members__[k].__dict__.update(d)


# (past what a metaclass may have to say about setting attributes)
def set_class(cls, state):
    for k, v in state.items():
        type.__setattr__(cls, k, v)


def load(file, width=None):
    """Fill __main__ from what save() wrote; return what went wrong."""
    main = sys.modules["__main__"].__dict__
    with open(file + "-setup", "rb") as f:
        setup = pickle.load(f)
    if setup["bytecode"] != importlib.util.MAGIC_NUMBER:
        raise RuntimeError("it's {}, and the recording's is {}".format(setup["version"], sys.version.split()[0]))
    problems = setup["problems"]
    sys.path[:] = setup["path"] + [p for p in sys.path if p not in setup["path"]]
    # (pickle reads ahead in a file, which would garble what comes after one
    # that fails; it can't in an mmap)
    if setup["places"]:
        with open(file, "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as m:
            unpickler = pickle.Unpickler(m)
            for name, start in setup["places"].items():
                m.seek(start)
                try:
                    main[name] = unpickler.load()
                except Exception as e:
                    problems.append(problem(name, e))
    for m in setup["modules"]:
        if m not in sys.modules:
            try:
                importlib.import_module(m)
            except Exception:
                pass  # nothing that the document named itself
    numpy, pandas = sys.modules.get("numpy"), sys.modules.get("pandas")
    if numpy is not None and "numpy" in setup:
        state, options = pickle.loads(setup["numpy"])
        numpy.random.set_state(state)
        if width:
            options["linewidth"] = width
        numpy.set_printoptions(**options)
    if pandas is not None and "pandas" in setup:
        for k, v in pickle.loads(setup["pandas"]).items():
            pandas.set_option(k, v)
        if width:
            pandas.set_option("display.width", width)
    # (last, since something above may have drawn from it)
    if setup["random"] is not None:
        importlib.import_module("random").setstate(setup["random"])
    return problems
