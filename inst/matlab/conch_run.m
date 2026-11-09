function conch_run(file, tok, figdir, dev, w, h, dpi)
%CONCH_RUN  Run the code in FILE for conch, one statement at a time.
%   conch sends MATLAB one line per run, which calls this function. It splits
%   the code into top-level statements with MATLAB's own parser (mtree) and
%   runs each one in the base workspace, as if it were typed at the prompt.
%   It writes conch's records and markers to stdout, each on a line of its
%   own:
%
%     <tok>:starts:1,4,9   first: the line where each statement's code
%                          starts, the comments above it included
%     <tok>:fig:<file>     the current figure, after each statement
%     <tok>:<k>:0          after statement k
%     <tok>:end:<status>   last, always
%
%   Status 1 is an error, which stops the run; the statement it happened in
%   gets no marker of its own. Status 2 is a syntax error, which mtree finds
%   before anything runs, so nothing does. Status 5 means conch's own code
%   failed.
%
%   The functions and classes the code defines go to files in the session's
%   folder, CONCH_FUNCTIONS, which is on the path, so the code anywhere in
%   the chunk, and the code of later runs, can call them.
%
%   With FIGDIR (a knitr chunk), every figure that is open at the end is
%   saved there as DEV ('png', 'svg', 'pdf' or 'jpeg'), W by H inches at DPI,
%   and closed. conch keeps each figure's last record, so the figure shows
%   after the last statement that ran while it was the current figure.

try
    more off
    % (the code may have reset the path)
    fundir = getenv('CONCH_FUNCTIONS');
    if ~any(strcmp(fundir, strsplit(path, pathsep)))
        addpath(fundir);
    end
    lines = read_lines(file);
    t = mtree(strjoin(lines, newline));
    figs = struct('dir', figdir, 'ext', extension(dev), 'count', 0);
    if count(t) == 1 && iskind(t, 'ERR')
        fprintf('\n%s:starts:1\n', tok);
        fprintf('%s\n', syntax_error(string(t)));
        status = 2;
    else
        units = statement_units(t, lines);
        % (with an mtree object about, the code's `clear classes` would warn)
        clear t
        [status, figs] = run_statements(units, lines, tok, fundir, figs);
    end
    if ~isempty(figdir)
        save_figures(tok, figs, w, h, dpi);
    end
catch err
    fprintf('\nconch''s MATLAB code failed:\n%s\n', getReport(err, 'extended', 'hyperlinks', 'off'));
    status = 5;
end
fprintf('\n%s:end:%d\n', tok, status);
end

% Run each statement in turn, and after each one, name the current figure.
function [status, figs] = run_statements(units, lines, tok, fundir, figs)
status = 0;
if isempty(units)
    fprintf('\n%s:starts:1\n', tok);
    return
end
starts = arrayfun(@num2str, [units.show], 'UniformOutput', false);
fprintf('\n%s:starts:%s\n', tok, strjoin(starts, ','));
define(units, lines, fundir);
for k = 1:numel(units)
    if isempty(units(k).name)
        try
            evalin('base', strjoin(lines(units(k).first:units(k).last), newline));
        catch err
            fprintf('%s\n', error_text(err));
            status = 1;
        end
    end
    if ~isempty(figs.dir) && ~isempty(get(groot, 'CurrentFigure'))
        [file, figs] = figure_file(get(groot, 'CurrentFigure'), figs);
        fprintf('\n%s:fig:%s\n', tok, file);
    end
    if status ~= 0
        return
    end
    fprintf('\n%s:%d:0\n', tok, k);
end
end

% The code's top-level statements, as units to run: the lines a statement
% spans (first to last), the line its code shows from (show, which takes in
% the blank lines and comments above it), and the name of the function or
% class it defines, if it defines one. Statements that share a line are one
% unit.
function units = statement_units(t, lines)
units = struct('first', {}, 'last', {}, 'show', {}, 'name', {});
% (a tree with no statements still has a root)
if count(t) == 0
    return
end
n = root(t);
while ~isnull(n)
    first = pos2lc(t, lefttreepos(n));
    last = pos2lc(t, righttreepos(n));
    try
        last = max(last, lastone(n));
    catch
    end
    name = '';
    if iskind(n, 'FUNCTION')
        name = string(Fname(n));
    elseif iskind(n, 'CLASSDEF')
        name = class_name(lines(first:last));
    end
    if ~isempty(units) && first <= units(end).last && isempty(name) && isempty(units(end).name)
        units(end).last = max(units(end).last, last);
    else
        units(end + 1) = struct('first', first, 'last', last, 'show', 1, 'name', name); %#ok<AGROW>
    end
    n = Next(n);
end
% (only blank lines and comments come between one statement and the next)
for k = 2:numel(units)
    units(k).show = units(k - 1).last + 1;
end
end

function name = class_name(lines)
m = regexp(strjoin(lines, newline), '^\s*classdef\s*(\([^)]*\))?\s*(?<name>[A-Za-z]\w*)', 'names', 'once');
name = '';
if ~isempty(m)
    name = m.name;
end
end

% Write the functions and classes the code defines to files in the session's
% folder, each after as many blank lines as come before it in the code, so
% the line numbers in MATLAB's messages count from the top of the code.
function define(units, lines, fundir)
defined = false;
for k = 1:numel(units)
    if ~isempty(units(k).name)
        text = [repmat({''}, 1, units(k).first - 1), lines(units(k).first:units(k).last)];
        write_lines(fullfile(fundir, [units(k).name '.m']), text);
        forget(units(k).name);
        defined = true;
    end
end
if defined
    rehash
end
end

% Make MATLAB drop a function or class it has loaded, so the new file takes
% its place. (A function of its own, so the name can't be one of define's
% variables.)
function forget(conch_name)
clear(conch_name);
end

% An error's report, as MATLAB would show it at the prompt.
function s = error_text(err)
s = getReport(err, 'extended', 'hyperlinks', 'off');
% The statement ran from here, by evalin, so the stack ends in conch's
% own frames.
k = regexp(s, '\n\s*Error in conch_run', 'once');
if ~isempty(k)
    s = s(1:k - 1);
end
% An error in the statement itself names evalin or conch_run as the place it
% happened, where the prompt would name nothing.
s = strtrim(regexprep(s, '^Error using (evalin|conch_run\S*)( \(line \d+\))?\n', ''));
if ~startsWith(s, 'Error')
    s = ['Error: ' s];
end
end

% mtree's message, "L 2 (C 5): EOLPAR: <text>", in the words MATLAB uses
% for a syntax error in a file.
function s = syntax_error(msg)
m = regexp(msg, '^L (\d+) \(C (\d+)[^)]*\): \w+: (.*)$', 'tokens', 'once');
if isempty(m)
    s = ['Error: ' msg];
else
    s = sprintf('Error: Line: %s Column: %s\n%s', m{1}, m{2}, m{3});
end
end

% The file a figure is saved to, chosen the first time this run names it
% (new is true then). The figure keeps the folder it was named for as
% conch passed it, since fullfile would write it differently (one slash for
% two, as in R's temporary folders on a Mac).
function [file, figs, new] = figure_file(f, figs)
named = getappdata(f, 'conch_figure');
new = ~(isstruct(named) && strcmp(named.dir, figs.dir));
if new
    figs.count = figs.count + 1;
    file = fullfile(figs.dir, sprintf('figure-%d.%s', figs.count, figs.ext));
    setappdata(f, 'conch_figure', struct('dir', figs.dir, 'file', file));
else
    file = named.file;
end
end

% Save every open figure, then close them all. A figure no statement left
% current (one made and set aside within a statement) is named here first.
function save_figures(tok, figs, w, h, dpi)
shown = findobj(groot, 'Type', 'figure');
if isempty(shown)
    return
end
% (findobj lists the newest first)
for f = flip(reshape(shown, 1, []))
    [file, figs, new] = figure_file(f, figs);
    if new
        fprintf('\n%s:fig:%s\n', tok, file);
    end
    try
        save_figure(f, file, figs.ext, w, h, dpi);
    catch err
        fprintf('Warning: conch couldn''t save a figure: %s\n', err.message);
    end
end
delete(shown);
end

% Save a figure at the size knitr asks for, not its size on the screen,
% which -nodisplay makes up.
function save_figure(f, file, ext, w, h, dpi)
set(f, 'PaperUnits', 'inches', 'PaperSize', [w h], ...
    'PaperPositionMode', 'manual', 'PaperPosition', [0 0 w h]);
switch ext
    case 'png'
        print(f, file, '-dpng', sprintf('-r%d', round(dpi)));
    case 'jpg'
        print(f, file, '-djpeg', sprintf('-r%d', round(dpi)));
    case 'svg'
        print(f, file, '-dsvg');
    case 'pdf'
        print(f, file, '-dpdf');
end
end

function ext = extension(dev)
ext = dev;
if strcmp(dev, 'jpeg')
    ext = 'jpg';
end
end

function lines = read_lines(file)
fid = fopen(file, 'r', 'n', 'UTF-8');
text = fread(fid, [1 inf], '*char');
fclose(fid);
lines = regexp(strrep(text, char(13), ''), '\n', 'split');
if ~isempty(lines) && isempty(lines{end})
    lines(end) = [];
end
end

function write_lines(file, lines)
fid = fopen(file, 'w', 'n', 'UTF-8');
fprintf(fid, '%s\n', lines{:});
fclose(fid);
end
