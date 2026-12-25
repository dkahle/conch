function conch_save(folder)
%CONCH_SAVE  Write down what a session has set up, for a recording of it.
%   A vhs chunk that records MATLAB starts as a copy of a session. conch runs
%   this in the session, and conch_console in the MATLAB that VHS records.
%   FOLDER gets
%
%     setup.mat      the path, folder, format, random state and so on
%     symbolic.mat   the Symbolic Math Toolbox's digits and assumptions, if
%                    the session has used it
%     vars.mat, big.mat   the variables
%     globals.mat    the global variables
%     functions/     the functions and classes that chunks define
%     problems       a line for each thing that couldn't be copied
%
%   The session stays as it was: this is all done in functions, whose
%   variables aren't the session's.

[warned, warned_id] = lastwarn;
[failed, failed_id] = lasterr; %#ok<LERR>
setup.warnings = warning;
setup.backtrace = warning('query', 'backtrace');
restore = onCleanup(@() put_back(setup, warned, warned_id, failed, failed_id));
% (so that MATLAB says what it can't save)
warning('on', 'all');
warning('off', 'backtrace');

setup.folder = pwd;
try
    setup.format = {get(0, 'Format'), get(0, 'FormatSpacing')}; %#ok<GETFMT,GETFSP>
catch
    setup.format = format; % (what newer releases recommend)
end
setup.rng = rng;

% The functions that chunks define go along, as copies, and conch's own
% folder stays behind.
theirs = getenv('CONCH_FUNCTIONS');
copies = fullfile(folder, 'functions');
mkdir(copies);
files = dir(fullfile(theirs, '*.m'));
for k = 1:numel(files)
    copyfile(fullfile(theirs, files(k).name), copies);
end
entries = strsplit(path, pathsep);
entries(strcmp(entries, theirs)) = {copies};
entries(strcmp(entries, fileparts(mfilename('fullpath')))) = [];
setup.path = strjoin(entries, pathsep);

% The variables, one field each. A global one is with the globals. (What an
% onCleanup object is there to do should happen once, not in a copy too.)
info = in_base('whos');
setup.global = {info([info.global]).name};
info = info(~[info.global]);
for each = {info(strcmp({info.class}, 'onCleanup')).name}
    problem(folder, sprintf('the variable %s, an onCleanup object', each{1}));
end
info = info(~strcmp({info.class}, 'onCleanup'));
setup.names = {info.name};
setup.classes = {info.class};
vars = struct();
for k = 1:numel(info)
    vars.(info(k).name) = evalin('base', info(k).name);
end
globals = struct();
setup.globals = who('global');
for each = reshape(setup.globals, 1, [])
    globals.(each{1}) = global_value(each{1});
end

% Large numbers are quicker to write, and to read, uncompressed.
large = [info.bytes] > 1e7 & ismember({info.class}, {'double', 'single', ...
    'int8', 'uint8', 'int16', 'uint16', 'int32', 'uint32', 'int64', 'uint64', 'logical'});
big = struct();
for each = setup.names(large)
    big.(each{1}) = vars.(each{1});
    vars = rmfield(vars, each{1});
end
big = save_vars(folder, 'vars.mat', vars, big);
save_vars(folder, 'big.mat', big, []);
save_vars(folder, 'globals.mat', globals, []);

% (asking for these would start the toolbox's engine)
if any(ismember(regexprep(inmem, '[/\\.].*', ''), {'sym', 'digits', 'vpa'}))
    try
        symbolic.digits = digits;
        symbolic.assumptions = assumptions;
        save(fullfile(folder, 'symbolic.mat'), 'symbolic');
    catch err
        problem(folder, ['the symbolic toolbox''s settings: ' err.message]);
    end
end
save(fullfile(folder, 'setup.mat'), 'setup');
end

function put_back(setup, warned, warned_id, failed, failed_id)
warning(setup.warnings);
warning(setup.backtrace.state, 'backtrace');
lastwarn(warned, warned_id);
lasterr(failed, failed_id); %#ok<LERR>
end

% Save the fields of VARS as variables. They go in one file, in one go, which
% is how MATLAB knows two variables that are the same handle object. The usual
% format can't hold more than 2 GB in a variable; what doesn't fit moves to
% LATER, for a file in the format that can (which is slow for anything but
% numbers), or, if this is that file, counts as a problem.
function later = save_vars(folder, name, vars, later)
%#ok<*NASGU,*STRNU> (evalc uses them)
if isempty(fieldnames(vars))
    return
end
file = fullfile(folder, name);
last = isempty(later);
how = {'-v7'};
if strcmp(name, 'big.mat')
    how = {'-v7.3', '-nocompression'};
    if verLessThan('matlab', '9.2')
        how = {'-v7.3'};
    end
end
try
    said = evalc('save(file, ''-struct'', ''vars'', how{:})');
catch
    % one of them stops it, so find out which
    for each = fieldnames(vars)'
        one = struct();
        one.(each{1}) = vars.(each{1});
        try
            evalc('save(fullfile(folder, ''try.mat''), ''-struct'', ''one'', how{:})');
        catch err
            problem(folder, sprintf('the variable %s: %s', each{1}, err.message));
            vars = rmfield(vars, each{1});
        end
    end
    if exist(fullfile(folder, 'try.mat'), 'file')
        delete(fullfile(folder, 'try.mat'));
    end
    said = '';
    if ~isempty(fieldnames(vars))
        said = evalc('save(file, ''-struct'', ''vars'', how{:})');
    end
end
missing = fieldnames(vars);
if exist(file, 'file')
    saved = whos('-file', file);
    missing = setdiff(missing, {saved.name});
end
if ~last
    for each = reshape(missing, 1, [])
        later.(each{1}) = vars.(each{1});
    end
end
said = tidy(said);
% (conch_console names what's missing, which is what this would be about)
if ~isempty(said) && isempty(missing)
    problem(folder, ['saving the variables: ' said]);
end
end

% WHOS in the base workspace, also if there's a variable called whos.
function info = in_base(fun)
if evalin('base', sprintf('exist(''%s'', ''var'')', fun))
    fun = sprintf('builtin(''%s'')', fun);
end
info = evalin('base', fun);
end

% (a function of its own, so the name can't be one of conch_save's variables)
function conch_value = global_value(conch_name)
eval(['global ' conch_name]);
conch_value = eval(conch_name);
end

function s = tidy(s)
% MATLAB puts a warning between "[\b" and "]\b", for its desktop
s = strtrim(regexprep(s, '[\[{]\x08|[\]}]\x08 ?', ''));
end

function problem(folder, text)
fid = fopen(fullfile(folder, 'problems'), 'a', 'n', 'UTF-8');
fprintf(fid, '%s\n', text);
fclose(fid);
end
