function conch_start()
%CONCH_START  Set up a MATLAB session for conch, then say it's ready.
%   conch starts MATLAB as
%
%     matlab -nodisplay -nosplash -r "try, addpath(getenv('CONCH_MATLAB')); conch_start; catch ..."
%
%   with these environment variables, so no path has to survive the matlab
%   script's handling of its arguments:
%
%     CONCH_MATLAB     this folder, which holds conch_run
%     CONCH_FUNCTIONS  a folder of the session's own, for the functions and
%                      classes that chunks define
%     CONCH_WD         the folder to work in: R's working directory
%     CONCH_TOKEN      a random token for the ready line, "\n<token>:ready\n"
%
%   conch writes nothing to MATLAB's stdin until that line comes, because
%   MATLAB reads a MathWorks sign-in from stdin when it wants one; after it,
%   conch sends a line that calls conch_run for each run.

addpath(getenv('CONCH_FUNCTIONS'));
% conch_run puts the folder back on the path if the code takes it off. Keep
% it as the path writes it (one slash for two, say), so conch_run can see
% that it's there.
entries = strsplit(path, pathsep);
setenv('CONCH_FUNCTIONS', entries{1});
% (a startup.m may have gone elsewhere)
cd(getenv('CONCH_WD'));
% paging would wait for a key
more off
try
    % write UTF-8 whatever the locale, as conch_run reads it
    feature('DefaultCharacterSet', 'UTF-8');
catch
end
fprintf('\n%s:ready\n', getenv('CONCH_TOKEN'));
end
