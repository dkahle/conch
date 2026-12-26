function conch_run(file, tok, figdir, dev, w, h, dpi)
%CONCH_RUN  Run the code in FILE for conch, one statement at a time.
%   conch sends Octave one line per run, which calls this function. It splits
%   the code into top-level statements with Octave's own parser, and runs each
%   one in the base workspace, as if it were typed at the prompt. It writes
%   the same records and markers as the one in inst/matlab, each on a line of
%   its own:
%
%     <tok>:starts:1,4,9   first: the line where each statement's code
%                          starts, the comments above it included
%     <tok>:fig:<file>     the current figure, after each statement
%     <tok>:<k>:0          after statement k
%     <tok>:end:<status>   last, always
%
%   Status 1 is an error, which stops the run; the statement it happened in
%   gets no marker of its own. Status 2 is a syntax error, and then nothing
%   runs. Status 5 means conch's own code failed.
%
%   With FIGDIR (a knitr chunk), every figure that is open at the end is
%   saved there as DEV ('png', 'svg', 'pdf' or 'jpeg'), W by H inches at DPI,
%   and closed. conch keeps each figure's last record, so the figure shows
%   after the last statement that ran while it was the current figure.

try
  more off
  figs = struct('dir', figdir, 'ext', strrep(dev, 'jpeg', 'jpg'), 'count', 0);
  % (the code may have reset the path)
  classes = getenv('CONCH_FUNCTIONS');
  if ~any(strcmp(classes, regexp(path(), pathsep(), 'split')))
    addpath(classes);
  end
  [units, problem] = read_code(file);
  if ~isempty(problem) || isempty(units)
    printf('\n%s:starts:1\n%s', tok, problem);
    status = 2 * ~isempty(problem);
  else
    [status, figs] = run_statements(units, tok, figs);
  end
  if ~isempty(figdir)
    save_figures(tok, figs, w, h, dpi);
  end
catch err
  printf('\nconch''s Octave code failed:\n%s\n', error_text(err));
  status = 5;
end
printf('\n%s:end:%d\n', tok, status);
end

% Run each statement in turn, and after each one, name the current figure.
function [status, figs] = run_statements(units, tok, figs)
status = 0;
printf('\n%s:starts:%s\n', tok, sprintf(',%d', [units.show])(2:end));
% The code can call a function above its definition, as in MATLAB. (If it's
% defined twice, that's the first one.)
for k = numel(units):-1:1
  if units(k).defines
    run_unit(units(k));
  end
end
for k = 1:numel(units)
  returned = false;
  try
    returned = ~run_unit(units(k));
  catch err
    printf('%s\n', error_text(err));
    status = 1;
  end
  f = get(0, 'currentfigure');
  if ~isempty(units(k).code) && ~isempty(figs.dir) && ~isempty(f)
    [file, figs] = figure_file(f, figs);
    printf('\n%s:fig:%s\n', tok, file);
  end
  if status ~= 0
    return
  end
  printf('\n%s:%d:0\n', tok, k);
  % (`return` ends the code there, as in a script)
  if returned
    return
  end
end
end

% Run a unit in the base workspace. FINISHED stays false if it runs `return`,
% which ends this function too.
function finished = run_unit(unit)
finished = false;
no_input();
if unit.is_function
  file = sprintf('%s.m', tempname('', 'conch'));
  write_file(file, unit.code);
  cleanup = onCleanup(@() unlink(file));
  evalin('base', sprintf('source(''%s'')', strrep(file, '''', '''''')));
else
  evalin('base', unit.code);
end
finished = true;
end

% Octave reads what conch sends it from stdin, so code that asks the reader for
% something would wait forever. Make that an error, again after a `clear all`.
function no_input()
if exist('input') ~= 103
  for name = {'input', 'keyboard', 'pause'}
    eval(strrep(['function varargout = NAME(varargin), ' ...
      'if strcmp("NAME", "pause") && nargin, builtin("pause", varargin{:}); return, end, ' ...
      'error("NAME: the code of a chunk can''t read input\n"); end'], 'NAME', name{1}));
  end
end
end

% The code in a file, as units to run, or what's wrong with its syntax. There
% are no units if it's a class. While conch looks at the code, the parser's
% warnings stay quiet (they come when it runs), and LASTERR and LASTWARN stay
% as they were.
function [units, problem] = read_code(file)
was = {warning(), {}, {}};
[was{2}{1:2}] = lasterr();
[was{3}{1:2}] = lastwarn();
cleanup = onCleanup(@() unhush(was{:}));
warning('off', 'all');
lines = read_lines(file);
units = [];
class = class_name(lines);
if ~isempty(class)
  problem = define_class(class, lines);
else
  problem = script_problem(lines);
  if isempty(problem)
    units = statement_units(lines);
  end
end
end

function unhush(warnings, last_error, last_warning)
warning(warnings);
lasterr(last_error{:});
lastwarn(last_warning{:});
end

% The code's top-level statements, as units to run: what to run (code, empty
% for comments with no statement below them), the line it shows from (show,
% which takes in the blank lines and comments above it), whether it starts
% with a function, and whether it holds nothing else (defines). Statements
% that share a line are one unit.
function units = statement_units(lines)
units = struct('code', {}, 'show', {}, 'is_function', {}, 'defines', {});
n = numel(lines);
show = 1;
first = 1;
while first <= n
  last = first;
  while last < n && ~is_complete(lines(first:last))
    last = last + 1;
  end
  if ~is_comment(lines{first})
    unit = lines(first:last);
    is_function = ~isempty(regexp(lines{first}, '^\s*function\>', 'once'));
    units(end + 1) = struct('code', numbered(unit, first, is_function), 'show', show, ...
      'is_function', is_function, 'defines', is_function && only_functions(unit));
    show = last + 1;
  end
  first = last + 1;
end
if show <= n
  units(end + 1) = struct('code', '', 'show', show, 'is_function', false, 'defines', false);
end
end

% A unit's code, so that Octave counts its lines from the top of the chunk.
% Blank lines above it do that inside a statement, but not above a statement of
% its own. A function's lines always count from its own first one, unless it
% comes from a file, which run_unit makes.
function code = numbered(lines, first, is_function)
code = strjoin(lines, "\n");
above = repmat("\n", 1, first - 1);
if is_function
  code = sprintf("%s%s\n", above, code);
elseif first > 1
  code = sprintf("if 1%s%s\nendif", above, code);
end
end

% Can a new statement start below these lines? Octave parses them as the body
% of an `if` that doesn't run, with another statement below. In the middle of
% a statement, a block, a function or a block comment, that's an error.
function yes = is_complete(lines)
try
  evalin('base', sprintf("if 0\n%s\nif 1, endif\nendif", strjoin(lines, "\n")));
  yes = true;
catch
  yes = false;
end
end

% Is this line blank, or, where a statement could start, a comment?
function yes = is_comment(line)
line = strtrim(line);
yes = isempty(line) || any(line(1) == '%#');
end

% Do these lines hold functions, and no other code? A class's methods can't.
function yes = only_functions(lines)
file = [tempname('', 'conch') '.m'];
[~, name] = fileparts(file);
write_file(file, strjoin([{['classdef ' name ', methods']} lines {'end, end', ''}], "\n"));
yes = isempty(syntax_error(file));
unlink(file);
end

% What's wrong with the code's syntax, as an error message, or '' if nothing is.
function s = script_problem(lines)
file = [tempname('', 'conch') '.m'];
% (1; makes it a script, even if it starts with a function)
write_file(file, strjoin([{'1;'} lines {''}], "\n"));
s = in_code(syntax_error(file), lines, 1);
unlink(file);
end

% Octave takes a class only from a file of its own. To replace one, it has to
% forget either every variable or every function, so that's an error.
function problem = define_class(name, lines)
file = fullfile(getenv('CONCH_FUNCTIONS'), [name '.m']);
code = strjoin([lines {''}], "\n");
problem = '';
if ~exist(file, 'file')
  write_file(file, code);
  problem = in_code(syntax_error(file), lines, 0);
  if ~isempty(problem)
    unlink(file);
  end
  rehash
elseif ~strcmp(fileread(file), code)
  problem = sprintf(['error: this session has a class %s already, which Octave can''t ' ...
    'replace;\noctave_restart(), in R, starts a new session\n'], name);
end
end

% The name of the class that the code defines, if it's a class file.
function name = class_name(lines)
name = '';
code = lines(~cellfun(@is_comment, lines));
if ~isempty(code)
  found = regexp(code{1}, '^\s*classdef\s*(?:\([^)]*\))?\s*([A-Za-z]\w*)', 'tokens', 'once');
  if ~isempty(found)
    name = found{1};
  end
end
end

% What Octave's parser says about a file, or '' if it's fine.
function s = syntax_error(file)
s = '';
try
  __parse_file__(file);
catch err
  s = err.message;
end
end

% A syntax error in terms of the code, which had ABOVE lines above it in the
% file: "syntax error near line 3, column 8 in file ...", with the line, as at
% the prompt.
function s = in_code(s, lines, above)
if isempty(s)
  return
end
at = regexp(s, ' near line (\d+), column (\d+) in file .*$', 'tokens', 'once');
if ~isempty(at)
  what = regexprep(s, ' near line \d+, column \d+ in file .*$', '');
  row = str2double(at{1}) - above;
  col = str2double(at{2});
  if row > numel(lines)
    s = [what ' at the end of the code: something above it isn''t closed'];
  else
    s = sprintf("%s near line %d, column %d\n\n>>> %s\n%s^", ...
      what, row, col, lines{row}, blanks(col + 3));
  end
end
s = ['error: ' s "\n"];
end

% An error's message, as Octave would show it.
function s = error_text(err)
s = ['error: ' err.message];
if ~isempty(strfind(s, 'no graphics toolkits are available'))
  s = [s "\n(Octave can't draw here: it needs a display, or gnuplot, which works without one.)"];
end
% (the stack ends in conch's own functions, and may start in one of no_input's)
stack = err.stack;
ours = cumsum(strcmp({stack.file}, [mfilename('fullpath') '.m'])) > 0;
for name = {'input', 'keyboard', 'pause'}
  ours = ours | strcmp({stack.name}, name{1});
end
stack = stack(~ours);
if ~isempty(stack)
  s = [s "\nerror: called from"];
  for k = 1:numel(stack)
    s = sprintf("%s\n    %s", s, stack(k).name);
    if stack(k).line > 0
      s = sprintf('%s at line %d column %d', s, stack(k).line, stack(k).column);
    end
  end
end
end

% The file a figure is saved to, chosen the first time this run names it
% (new is true then).
function [file, figs, new] = figure_file(f, figs)
named = getappdata(f, 'conch_figure');
new = ~(isstruct(named) && strcmp(named.dir, figs.dir));
if new
  figs.count = figs.count + 1;
  file = sprintf('%s/figure-%d.%s', figs.dir, figs.count, figs.ext);
  setappdata(f, 'conch_figure', struct('dir', figs.dir, 'file', file));
else
  file = named.file;
end
end

% Save every open figure, then close them all. A figure no statement left
% current (one made and set aside within a statement) is named here first.
function save_figures(tok, figs, w, h, dpi)
% (findobj lists the newest first)
for f = flip(reshape(findobj(0, 'type', 'figure'), 1, []))
  [file, figs, new] = figure_file(f, figs);
  if new
    printf('\n%s:fig:%s\n', tok, file);
  end
  try
    % (Octave can't print a figure that has nothing in it)
    if ~isempty(findall(f, 'type', 'axes'))
      save_figure(f, file, w, h, dpi);
    end
  catch err
    printf('warning: conch couldn''t save a figure: %s\n', err.message);
  end
  delete(f);
end
end

% Save a figure at the size knitr asks for, not its size on the screen.
function save_figure(f, file, w, h, dpi)
[~, ~, ext] = fileparts(file);
% On a Mac's Retina screen a figure's scale is 2, but its title was drawn at 1.
% print() draws the title again only if it changes the scale, so at 144 dpi
% (2 * 72) the title would come out half as large, and at 72 dpi, where print()
% leaves the scale alone, the rest twice as large.
try
  set(f, '__device_pixel_ratio__', 1);
catch
end
set(f, 'paperunits', 'inches', 'papersize', [w h], 'paperposition', [0 0 w h]);
print(f, file, ['-d' ext(2:end)], sprintf('-r%d', round(dpi)));
end

function lines = read_lines(file)
fid = fopen(file, 'r');
text = fread(fid, [1 inf], '*char');
fclose(fid);
% (strsplit would leave out blank lines)
lines = regexp(strrep(text, "\r", ''), "\n", 'split');
if numel(lines) > 1 && isempty(lines{end})
  lines(end) = [];
end
end

function write_file(file, text)
fid = fopen(file, 'w');
fputs(fid, text);
fclose(fid);
end
