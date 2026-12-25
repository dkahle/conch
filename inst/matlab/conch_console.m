function conch_console()
%CONCH_CONSOLE  Make the MATLAB that VHS records a copy of a session.
%   conch starts MATLAB in VHS's terminal, for a vhs chunk that records
%   MATLAB, with these environment variables:
%
%     CONCH_MATLAB   this folder
%     CONCH_STATE    the folder with what conch_save wrote in the session, if
%                    there's a session to copy
%     CONCH_WD       the folder to work in otherwise: R's working directory
%
%   Once everything is in place, this clears the screen, with MATLAB's greeting
%   and anything printed here, so that the recording starts at the prompt.
%   What couldn't be copied goes in the file problems in CONCH_STATE, for
%   conch to warn about.

state = getenv('CONCH_STATE');
try
    % as in the session, whatever the locale
    feature('DefaultCharacterSet', 'UTF-8');
catch
end
attempt(state, 'the folder', @() cd(getenv('CONCH_WD')));
if exist(fullfile(state, 'setup.mat'), 'file')
    try
        copy_session(state);
    catch err
        problem(state, ['the session: ' err.message]);
    end
end
rmpath(fileparts(mfilename('fullpath')));
for name = {'CONCH_MATLAB', 'CONCH_STATE', 'CONCH_WD'}
    setenv(name{1}, '');
end
% (the first code lets the whole screen scroll again; see matlab_start() in
% vhs-matlab.R)
fprintf('%s', char([27 '[r' 27 '[H' 27 '[2J' 27 '[3J']));
end

function copy_session(state)
load(fullfile(state, 'setup.mat'), 'setup');
% (so that MATLAB says what it can't load)
warning('on', 'all');
warning('off', 'backtrace');
% The path comes first, as the variables may need its functions and classes.
ours = fileparts(mfilename('fullpath'));
attempt(state, 'the path', @() path([setup.path pathsep ours]));
attempt(state, 'the folder', @() cd(setup.folder));

% (what a startup.m left; the session has its own)
evalin('base', 'clear');
vars = load_vars(state, 'vars.mat');
big = load_vars(state, 'big.mat');
for name = fieldnames(big)'
    vars.(name{1}) = big.(name{1});
end
for k = 1:numel(setup.names)
    name = setup.names{k};
    if ~isfield(vars, name)
        problem(state, sprintf('the variable %s, of class %s', name, setup.classes{k}));
        continue
    end
    assignin('base', name, vars.(name));
    if ~strcmp(class(vars.(name)), setup.classes{k})
        problem(state, sprintf('the variable %s, of class %s, came out as %s', ...
            name, setup.classes{k}, class(vars.(name))));
    end
end
globals = load_vars(state, 'globals.mat');
for name = reshape(setup.globals, 1, [])
    if isfield(globals, name{1})
        set_global(name{1}, globals.(name{1}));
    else
        problem(state, sprintf('the global variable %s', name{1}));
    end
end
for name = setup.global
    evalin('base', ['global ' name{1}]);
end

if exist(fullfile(state, 'symbolic.mat'), 'file')
    attempt(state, 'the symbolic toolbox''s settings', @() set_symbolic(state));
end
attempt(state, 'the format', @() set_format(setup.format));
attempt(state, 'the random state', @() rng(setup.rng));
warning(setup.warnings);
warning(setup.backtrace.state, 'backtrace');
lastwarn('');
lasterr(''); %#ok<LERR>
end

% Do something that may fail, or print a warning, which says what's wrong.
function attempt(state, what, fun) %#ok<INUSD>
try
    said = evalc('fun();');
catch err
    said = err.message;
end
said = tidy(said);
if ~isempty(said)
    problem(state, [what ': ' said]);
end
end

function vars = load_vars(state, name)
vars = struct();
file = fullfile(state, name);
if exist(file, 'file')
    try
        said = tidy(evalc('vars = load(file);'));
    catch err
        said = err.message;
    end
    if ~isempty(said)
        problem(state, ['loading the variables: ' said]);
    end
end
end

function set_format(f)
if iscell(f)
    % (R2024a can get these from the root object, but not set them there)
    format(f{1});
    format(f{2});
else
    format(f);
end
end

function set_symbolic(state)
load(fullfile(state, 'symbolic.mat'), 'symbolic');
digits(symbolic.digits);
if ~isempty(symbolic.assumptions)
    assume(symbolic.assumptions);
end
end

% (a function of its own, so the name can't be one of copy_session's variables)
function set_global(conch_name, conch_value) %#ok<INUSD>
eval(['global ' conch_name]);
eval([conch_name ' = conch_value;']);
end

function s = tidy(s)
% MATLAB puts a warning between "[\b" and "]\b", for its desktop
s = strtrim(regexprep(s, '[\[{]\x08|[\]}]\x08 ?', ''));
end

function problem(state, text)
fid = fopen(fullfile(state, 'problems'), 'a', 'n', 'UTF-8');
fprintf(fid, '%s\n', text);
fclose(fid);
end
